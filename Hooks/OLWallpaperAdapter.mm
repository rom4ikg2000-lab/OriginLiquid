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
    layer.frame = container.bounds;
    layer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    layer.userInteractionEnabled = NO;   // system gestures must pass through
    [container addSubview:layer];
    return (layer.superview == container);
}

@end
