// OLController.mm

#import "OLController.h"
#import "OLConfiguration.h"
#import "OLCompatibility.h"
#import "OLLifecycle.h"
#import "OLSafeMode.h"
#import "OLConstants.h"
#import "OLNotifications.h"
#import "OLProject.h"
#import "OLProjectStore.h"
#import "OLWallpaperAdapter.h"
#import "OLMetalView.h"
#import "OLLogger.h"

#import <UIKit/UIKit.h>
#import <notify.h>

@implementation OLController {
    OLMetalView *_metalView;
    OLLifecycle *_lifecycle;
    OLProject *_project;
    BOOL _started;
    BOOL _attached;
    NSUInteger _attachGeneration;
    int _configToken;
    int _themeToken;
    NSString *_status;
}

+ (instancetype)sharedController {
    static OLController *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [OLController new]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _status = @"not started";
        _configToken = 0;
        _themeToken = 0;
    }
    return self;
}

#pragma mark - Entry

- (void)start {
    if (_started) return;
    _started = YES;

    [[OLSafeMode shared] markInitializationBegin];

    OLConfiguration *config = [OLConfiguration sharedConfiguration];
    OLLogSetEnabled(config.debugLogging);

    if ([[OLSafeMode shared] isSafeModeActive]) {
        _status = @"safe mode (previous init failed)";
        OLLogError(@"OriginLiquid disabled by safe mode");
        [[OLSafeMode shared] markInitializationOK];
        return;
    }

    if (![OLCompatibility isSupportedOS]) {
        _status = @"unsupported iOS version";
        OLLogWarn(@"%@ — engine stays off", _status);
        [[OLSafeMode shared] markInitializationOK];
        return;
    }

    [self installDarwinObservers];

    _lifecycle = [OLLifecycle new];
    __weak __typeof__(self) weakSelf = self;
    _lifecycle.onLockStateChange = ^(BOOL locked) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        [self evaluateAttachmentWithReason:locked ? @"locked" : @"unlocked"];
    };
    _lifecycle.onBlankStateChange = ^(BOOL blanked) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        if (blanked) {
            // Screen off: detach immediately, stop every sensor.
            [self detachLayerWithReason:@"screen off"];
        } else {
            [self evaluateAttachmentWithReason:@"screen on"];
        }
    };
    [_lifecycle start];

    _status = config.experimentalLockScreenIntegration
        ? @"waiting for lock screen"
        : @"lock screen integration disabled in settings";

    OLLogInfo(@"controller started (%@)", _status);
    // Probes the GPU without attaching anything. If this also reports no
    // device, the problem is the driver or the jailbreak, not the app.
    [OLCompatibility logGPUProbeOnce:@"springboard"];
    [[OLSafeMode shared] markInitializationOK];

    // If SpringBoard injected while the device was already locked.
    [self evaluateAttachmentWithReason:@"initial"];
}

- (void)installDarwinObservers {
    __weak __typeof__(self) weakSelf = self;
    dispatch_queue_t q = dispatch_get_main_queue();

    notify_register_dispatch(OLConfigChangedDarwinNotification.UTF8String, &_configToken, q, ^(int t) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        (void)t;
        [self reloadConfiguration];
    });

    notify_register_dispatch(OLThemeAppliedDarwinNotification.UTF8String, &_themeToken, q, ^(int t) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        (void)t;
        [self reloadThemeAndReapply];
    });
}

- (void)dealloc {
    if (_configToken) notify_cancel(_configToken);
    if (_themeToken) notify_cancel(_themeToken);
}

#pragma mark - Configuration

- (void)reloadConfiguration {
    OLConfiguration *config = [OLConfiguration sharedConfiguration];
    [config reload];
    OLLogSetEnabled(config.debugLogging);
    OLLogInfo(@"configuration reloaded (enabled=%d experimental=%d)",
              config.enabled, config.experimentalLockScreenIntegration);

    if (!config.enabled || !config.experimentalLockScreenIntegration) {
        [self detachLayerWithReason:@"configuration"];
        _status = config.enabled ? @"lock screen integration disabled" : @"disabled";
        return;
    }

    if (_metalView && _project) {
        [_metalView applyLiveParameters:_project config:config];
    }
    [self evaluateAttachmentWithReason:@"configuration"];
}

- (void)reloadThemeAndReapply {
    _project = [[OLProjectStore sharedStore] activeProject];
    if (!_project) {
        _status = @"no active theme";
        [self detachLayerWithReason:@"no theme"];
        return;
    }
    if (_metalView) {
        [_metalView applyProject:_project config:[OLConfiguration sharedConfiguration]];
        OLLogInfo(@"theme re-applied: %@", _project.name);
    }
}

#pragma mark - Attach / detach

- (void)evaluateAttachmentWithReason:(NSString *)reason {
    // Settings.app writes the same CFPreferences domain this process reads, so
    // re-reading here makes every toggle take effect on the next lock without a
    // respring and without relying on a cross-process notification.
    [[OLConfiguration sharedConfiguration] reload];

    OLConfiguration *config = [OLConfiguration sharedConfiguration];
    BOOL shouldAttach = config.enabled &&
                        config.lockScreenEnabled &&
                        config.experimentalLockScreenIntegration &&
                        _lifecycle.isLocked &&
                        !_lifecycle.isBlanked;

    OLLogInfo(@"evaluate attach (%@): locked=%d blanked=%d shouldAttach=%d",
              reason, _lifecycle.isLocked, _lifecycle.isBlanked, shouldAttach);

    if (!shouldAttach) {
        [self detachLayerWithReason:reason];
        return;
    }
    [self scheduleAttach];
}

- (void)scheduleAttach {
    // The lock screen hierarchy is not final the instant the notification
    // fires; wait for the transition to settle before probing.
    _attachGeneration++;
    NSUInteger generation = _attachGeneration;

    __weak __typeof__(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        if (generation != self->_attachGeneration) return;   // superseded
        if (self->_lifecycle.isBlanked) return;
        [self attachLayer];
    });
}

- (void)attachLayer {
    if (_attached) return;

    UIView *container = [OLWallpaperAdapter findLockScreenWallpaperContainer];
    if (!container) {
        _status = @"wallpaper container not found — effect inactive";
        OLLogWarn(@"%@", _status);
        return;
    }

    _project = [[OLProjectStore sharedStore] activeProject];
    if (!_project) {
        _status = @"no active theme — effect inactive";
        return;
    }

    if (!_metalView) {
        _metalView = [[OLMetalView alloc] initWithFrame:container.bounds];
        _metalView.interactive = NO;
        _metalView.motionEnabled = YES;
        _metalView.userInteractionEnabled = NO;
        __weak __typeof__(self) weakSelf = self;
        _metalView.onEngineStateChange = ^(NSString *state) {
            __strong __typeof__(weakSelf) self = weakSelf;
            if (self) self->_status = [NSString stringWithFormat:@"attached (%@)", state];
        };
    }

    NSError *error = nil;
    if (![_metalView setupIfNeeded:&error]) {
        _status = [NSString stringWithFormat:@"engine setup failed: %@", error.localizedDescription];
        OLLogError(@"%@", _status);
        return;
    }

    [_metalView applyProject:_project config:[OLConfiguration sharedConfiguration]];

    // Fail safe. Our layer is opaque (the fragment shader always writes
    // alpha=1) and a missing wallpaper would make it draw a dark 18/18/20
    // placeholder over the real lock screen. Leaving the effect off is much
    // better than blacking out the user's wallpaper.
    if (![_metalView hasRenderableContent]) {
        _status = @"wallpaper undecodable — effect inactive, lock screen untouched";
        OLLogError(@"%@", _status);
        return;
    }

    if (![OLWallpaperAdapter insertLayer:_metalView intoContainer:container]) {
        _status = @"failed to insert layer";
        OLLogError(@"%@", _status);
        return;
    }

    [_metalView setEngineVisible:YES];
    _attached = YES;
    _status = @"attached";
    OLLogInfo(@"layer attached to %@", NSStringFromClass([container class]));
}

- (void)detachLayerWithReason:(NSString *)reason {
    _attachGeneration++;
    if (!_attached) return;
    [_metalView setEngineVisible:NO];
    [_metalView removeFromSuperview];
    _attached = NO;
    _status = [NSString stringWithFormat:@"detached (%@)", reason ?: @"?"];
    OLLogInfo(@"%@", _status);
}

- (void)teardown {
    [self detachLayerWithReason:@"teardown"];
    [_lifecycle stop];
    [_metalView shutdownEngine];
    _metalView = nil;
    _started = NO;
}

#pragma mark - Diagnostics

- (BOOL)layerAttached { return _attached; }
- (NSString *)statusLine { return _status ?: @"unknown"; }

@end
