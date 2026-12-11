// OLMaskEditorViewController.h
// Brush editor for the effect mask (spec §12).

#import <UIKit/UIKit.h>

@class OLMaskEngine;

NS_ASSUME_NONNULL_BEGIN

@interface OLMaskEditorViewController : UIViewController

- (instancetype)initWithMaskEngine:(OLMaskEngine *)maskEngine
                      wallpaperPath:(nullable NSString *)wallpaperPath;

// Called with YES when the user pressed Done.
@property (nonatomic, copy, nullable) void (^onFinish)(BOOL saved);

@end

NS_ASSUME_NONNULL_END
