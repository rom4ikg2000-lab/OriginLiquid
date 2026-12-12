// OLLifecycle.mm

#import "OLLifecycle.h"
#import "OLLogger.h"
#import <notify.h>

@implementation OLLifecycle {
    int _lockToken;
    int _blankToken;
    int _lockCompleteToken;
    BOOL _started;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lockToken = 0;
        _blankToken = 0;
        _lockCompleteToken = 0;
    }
    return self;
}

- (void)start {
    if (_started) return;
    _started = YES;

    __weak __typeof__(self) weakSelf = self;
    dispatch_queue_t q = dispatch_get_main_queue();

    // com.apple.springboard.lockstate : 0 = unlocked, 1 = locked
    notify_register_dispatch("com.apple.springboard.lockstate", &_lockToken, q, ^(int token) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        uint64_t state = 0;
        notify_get_state(token, &state);
        self->_isLocked = (state != 0);
        OLLogInfo(@"lockstate -> %d", (int)self->_isLocked);
        if (self.onLockStateChange) self.onLockStateChange(self->_isLocked);
    });

    // com.apple.springboard.hasBlankedScreen : 1 = display off
    notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &_blankToken, q, ^(int token) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        uint64_t state = 0;
        notify_get_state(token, &state);
        self->_isBlanked = (state != 0);
        OLLogInfo(@"blanked -> %d", (int)self->_isBlanked);
        if (self.onBlankStateChange) self.onBlankStateChange(self->_isBlanked);
    });

    // com.apple.springboard.lockcomplete : fires after the lock animation.
    notify_register_dispatch("com.apple.springboard.lockcomplete", &_lockCompleteToken, q, ^(int token) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        (void)token;
        self->_isLocked = YES;
        if (self.onLockStateChange) self.onLockStateChange(YES);
    });

    // Darwin notifications deliver only FUTURE changes. Without reading the
    // current state here, a respring performed while the device is already
    // locked leaves _isLocked == NO until the next lock/unlock, so the effect
    // silently never attaches after a respring on the lock screen.
    uint64_t initialLock = 0;
    if (notify_get_state(_lockToken, &initialLock) == NOTIFY_STATUS_OK) {
        self->_isLocked = (initialLock != 0);
    }
    uint64_t initialBlank = 0;
    if (notify_get_state(_blankToken, &initialBlank) == NOTIFY_STATUS_OK) {
        self->_isBlanked = (initialBlank != 0);
    }
    OLLogInfo(@"lifecycle observers installed (locked=%d blanked=%d)",
              (int)self->_isLocked, (int)self->_isBlanked);
}

- (void)stop {
    if (!_started) return;
    if (_lockToken) { notify_cancel(_lockToken); _lockToken = 0; }
    if (_blankToken) { notify_cancel(_blankToken); _blankToken = 0; }
    if (_lockCompleteToken) { notify_cancel(_lockCompleteToken); _lockCompleteToken = 0; }
    _started = NO;
}

- (void)dealloc {
    [self stop];
}

@end
