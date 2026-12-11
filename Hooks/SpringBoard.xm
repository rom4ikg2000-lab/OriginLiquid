//
//  SpringBoard.xm
//  OriginLiquid — SpringBoard entry point.
//
//  Deliberately hook-free: the engine is started from a constructor after a
//  short delay, and everything else (lock state, screen state, configuration)
//  is driven by public Darwin notifications. No SpringBoard class is swizzled,
//  so an unexpected iOS build can at worst do nothing — it cannot break the
//  lock screen.
//

#import <UIKit/UIKit.h>
#import "OLController.h"
#import "OLLogger.h"
#import "OLConstants.h"

%ctor {
    @autoreleasepool {
        OLLogInfo(@"OriginLiquid %@ injected into SpringBoard", OL_VERSION_STRING);

        // Wait for SpringBoard to finish its own startup before touching the
        // view hierarchy or the GPU.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @autoreleasepool {
                [[OLController sharedController] start];
            }
        });
    }
}
