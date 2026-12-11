// OLRootListController.h
// PreferenceBundle root controller.
//
// Deliberately thin: the entire UI is declarative (Resources/Root.plist) and
// the only code is the button actions. That keeps the private API surface to
// PSListController itself, which is stable across iOS versions.

#import <UIKit/UIKit.h>

// Minimal forward declaration: the iOS SDK ships Preferences.framework only as
// a stub, no headers. Only the members actually used here are declared.
@interface PSListController : UIViewController
- (void)reloadSpecifiers;
- (void)reload;
@end

@interface OLRootListController : PSListController
@end
