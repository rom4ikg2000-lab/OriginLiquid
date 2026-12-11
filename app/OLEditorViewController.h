// OLEditorViewController.h

#import <UIKit/UIKit.h>

@class OLProject;

NS_ASSUME_NONNULL_BEGIN

@interface OLEditorViewController : UIViewController

// isNew: the project was just created and has no wallpaper yet.
- (instancetype)initWithProject:(OLProject *)project isNew:(BOOL)isNew;

// applied == YES when the user pressed Done (theme saved and applied).
@property (nonatomic, copy, nullable) void (^onFinish)(BOOL applied, OLProject *project);

@end

NS_ASSUME_NONNULL_END
