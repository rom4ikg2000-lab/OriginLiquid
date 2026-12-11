// OLWallpaperAdapter.h
// Runtime discovery of the lock screen wallpaper container.
//
// No private class names are hardcoded as *requirements*: the adapter walks
// the live view hierarchy of SpringBoard's windows and scores candidates by
// class name, geometry and structure. If nothing matches, the adapter reports
// failure and OriginLiquid simply stays off — the stock wallpaper keeps
// working. See Docs/PRIVATE_API.md for the provenance of the names used for
// scoring.

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface OLWallpaperAdapter : NSObject

// Returns the most plausible wallpaper host view, or nil.
+ (nullable UIView *)findLockScreenWallpaperContainer;

// Inserts `layer` into `container` so that it sits directly above the
// wallpaper image and below everything CoverSheet draws on top of it.
+ (BOOL)insertLayer:(UIView *)layer intoContainer:(UIView *)container;

// Diagnostics: all candidates with their scores, for the report screen.
+ (NSArray<NSDictionary *> *)candidateReport;

@end

NS_ASSUME_NONNULL_END
