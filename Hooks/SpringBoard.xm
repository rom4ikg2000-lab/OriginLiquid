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
#import "OLCompatibility.h"
#import "OLLogger.h"
#import "OLConstants.h"

%ctor {
    @autoreleasepool {
        NSString *process = [NSProcessInfo processInfo].processName ?: @"?";
        OLLogInfo(@"OriginLiquid %@ injected into %@", OL_VERSION_STRING, process);

        // Probe-only processes. The filter also matches a couple of stock apps
        // purely so the GPU can be measured there: SpringBoard gets a Metal
        // device and the companion app does not, and the only way to tell "our
        // bundle is abnormal" from "nothing on this device can have Metal" is a
        // third data point from a normal app. Nothing is installed, hooked or
        // attached in these processes.
        if (!OLIsSpringBoardProcess()) {
            [OLCompatibility logGPUProbeOnce:process];
            return;
        }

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
