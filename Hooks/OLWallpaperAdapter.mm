// OLWallpaperAdapter.mm
//
// Discovery strategy (deliberately conservative):
//   1. Walk every window of SpringBoard breadth-first.
//   2. Keep views whose class name contains "wallpaper" (case-insensitive),
//      that cover at least 90% of the window, are visible and have a shallow
//      subview tree (a deep tree means it is a container with the clock,
//      notifications and controls inside — never a safe host).
//   3. Score: known class names first, then depth (deeper = closer to the
//      actual image), then larger area.
//
// This never modifies system files and never replaces SpringBoard's wallpaper
// machinery: it only adds one subview.

#import "OLWallpaperAdapter.h"
#import "OLLogger.h"

// Names observed in iOS 16 SpringBoard / CoverSheet / PaperBoard dumps.
// Used only for *scoring* — a missing name does not break discovery.
static NSArray<NSString *> *OLKnownWallpaperClasses(void) {
    static NSArray *names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"CSWallpaperView",
                  @"PBUIWallpaperView",
                  @"SBWallpaperEffectView",
                  @"PLWallpaperView",
                  @"SBWallpaperViewController",
                  @"CSWallpaperViewController"];
    });
    return names;
}

@implementation OLWallpaperAdapter

+ (NSArray<UIWindow *> *)candidateWindows {
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isHidden || w.alpha < 0.01) continue;
        if (w.bounds.size.width < 100 || w.bounds.size.height < 100) continue;
        [windows addObject:w];
    }
    // Largest window first: the lock screen lives in the full-size one.
    [windows sortUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
        CGFloat aa = a.bounds.size.width * a.bounds.size.height;
        CGFloat bb = b.bounds.size.width * b.bounds.size.height;
        if (aa > bb) return NSOrderedAscending;
        if (aa < bb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    return windows;
}

+ (BOOL)isPlausibleContainer:(UIView *)view windowSize:(CGSize)windowSize {
    if (!view || view.isHidden || view.alpha < 0.01) return NO;

    NSString *cls = NSStringFromClass([view class]);
    NSString *lower = cls.lowercaseString;
    BOOL nameMatches = [lower containsString:@"wallpaper"];
    BOOL isImage = [view isKindOfClass:[UIImageView class]];
    if (!nameMatches && !isImage) return NO;

    CGRect frame = [view convertRect:view.bounds toView:nil];
    CGFloat area = frame.size.width * frame.size.height;
    CGFloat windowArea = windowSize.width * windowSize.height;
    if (windowArea <= 0) return NO;
    if (area < windowArea * 0.9) return NO;

    // A container with many children almost certainly owns the clock, the
    // widgets or the controls. Never host the effect there.
    if (view.subviews.count > 8) return NO;

    // Reject views that clearly contain text (clock labels).
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:[UILabel class]]) return NO;
        if ([sub isKindOfClass:[UITextView class]]) return NO;
    }
    return YES;
}

+ (NSInteger)scoreForView:(UIView *)view depth:(NSInteger)depth {
    NSInteger score = 0;
    NSString *cls = NSStringFromClass([view class]);
    NSInteger idx = [OLKnownWallpaperClasses() indexOfObject:cls];
    if (idx != NSNotFound) {
        score += 100 - idx * 5;
    }
    if ([view isKindOfClass:[UIImageView class]]) score += 25;
    score += MIN(depth, 20);
    return score;
}

+ (NSArray<NSDictionary *> *)candidateReport {
    NSMutableArray<NSDictionary *> *report = [NSMutableArray array];
    for (UIWindow *window in [self candidateWindows]) {
        CGSize ws = window.bounds.size;
        NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
        NSMutableDictionary<NSNumber *, NSNumber *> *depths = [NSMutableDictionary dictionary];
        depths[@((uintptr_t)window)] = @0;
        NSUInteger guard = 0;

        while (queue.count > 0 && guard++ < 4000) {
            UIView *v = queue.firstObject;
            [queue removeObjectAtIndex:0];
            NSInteger depth = [depths[@((uintptr_t)v)] integerValue];

            if ([self isPlausibleContainer:v windowSize:ws]) {
                CGRect f = [v convertRect:v.bounds toView:nil];
                [report addObject:@{
                    @"class": NSStringFromClass([v class]),
                    @"depth": @(depth),
                    @"frame": NSStringFromCGRect(f),
                    @"subviews": @(v.subviews.count),
                    @"score": @([self scoreForView:v depth:depth]),
                }];
            }
            for (UIView *sub in v.subviews) {
                depths[@((uintptr_t)sub)] = @(depth + 1);
                [queue addObject:sub];
            }
        }
    }
    return report;
}

+ (nullable UIView *)findLockScreenWallpaperContainer {
    UIView *best = nil;
    NSInteger bestScore = -1;
    NSMutableArray<NSDictionary *> *accepted = [NSMutableArray array];

    for (UIWindow *window in [self candidateWindows]) {
        CGSize ws = window.bounds.size;
        NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:window];
        NSMutableDictionary<NSNumber *, NSNumber *> *depths = [NSMutableDictionary dictionary];
        depths[@((uintptr_t)window)] = @0;
        NSUInteger guard = 0;

        while (queue.count > 0 && guard++ < 4000) {
            UIView *v = queue.firstObject;
            [queue removeObjectAtIndex:0];
            NSInteger depth = [depths[@((uintptr_t)v)] integerValue];

            if ([self isPlausibleContainer:v windowSize:ws]) {
                NSInteger score = [self scoreForView:v depth:depth];
                [accepted addObject:@{
                    @"class": NSStringFromClass([v class]),
                    @"depth": @(depth),
                    @"score": @(score),
                    @"frame": NSStringFromCGRect([v convertRect:v.bounds toView:nil]),
                    @"view": v,
                }];
                if (score > bestScore) {
                    bestScore = score;
                    best = v;
                }
            }
            for (UIView *sub in v.subviews) {
                depths[@((uintptr_t)sub)] = @(depth + 1);
                [queue addObject:sub];
            }
        }
    }

    // Dump the real hierarchy once per attach. On the test device (no
    // passcode) the winner was a plain UIImageView at score 34 while an
    // earlier run found PBUIWallpaperView at 108; without this report there
    // is no way to tell which view is actually above the wallpaper.
    if (accepted.count) {
        NSArray<NSDictionary *> *sorted = [accepted sortedArrayUsingComparator:
            ^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [b[@"score"] compare:a[@"score"]];
            }];
        NSMutableString *report = [NSMutableString stringWithFormat:
            @"wallpaper candidates (%lu):", (unsigned long)sorted.count];
        NSUInteger limit = MIN(sorted.count, (NSUInteger)8);
        for (NSUInteger i = 0; i < limit; i++) {
            NSDictionary *c = sorted[i];
            [report appendFormat:@"\n  %2lu. %-28s depth=%2ld score=%3ld frame=%@",
             (unsigned long)(i + 1), [c[@"class"] UTF8String],
             (long)[c[@"depth"] integerValue], (long)[c[@"score"] integerValue],
             c[@"frame"]];
        }
        OLLogInfo(@"%@", report);
    }

    if (best) {
        OLLogInfo(@"wallpaper container found: %@ (score %ld)",
                  NSStringFromClass([best class]), (long)bestScore);
    } else {
        OLLogWarn(@"no wallpaper container found; effect stays inactive");
    }
    return best;
}

+ (BOOL)insertLayer:(UIView *)layer intoContainer:(UIView *)container {
    if (!layer || !container) return NO;
    if (layer.superview == container) {
        // Already attached: never add the same layer twice (spec §27).
        return YES;
    }
    [layer removeFromSuperview];
    layer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    layer.userInteractionEnabled = NO;   // system gestures must pass through

    // Adding as a subview of the matched view is not enough: on the no-passcode
    // device the match was a UIImageView whose own image is drawn by a sibling
    // above it, so the effect was completely invisible even though the log
    // said "attached". Put the layer directly ABOVE the matched view in its
    // superview instead. That keeps it above the wallpaper and below whatever
    // the system adds later (clock, widgets, controls).
    UIView *parent = container.superview;
    if (parent) {
        layer.frame = [container convertRect:container.bounds toView:parent];
        [parent insertSubview:layer aboveSubview:container];
        OLLogInfo(@"layer inserted above %@ into %@",
                  NSStringFromClass([container class]), NSStringFromClass([parent class]));
        return (layer.superview == parent);
    }

    layer.frame = container.bounds;
    [container addSubview:layer];
    OLLogInfo(@"layer inserted into %@ (no superview)", NSStringFromClass([container class]));
    return (layer.superview == container);
}

@end
