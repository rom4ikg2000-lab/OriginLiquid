// OLRenderScheduler.mm

#import "OLRenderScheduler.h"
#import <QuartzCore/QuartzCore.h>

@implementation OLRenderScheduler {
    CADisplayLink *_link;
    __weak id _target;
    SEL _selector;
    NSInteger _preferredFPS;
}

- (instancetype)initWithTarget:(id)target selector:(SEL)selector {
    self = [super init];
    if (self) {
        _target = target;
        _selector = selector;
        _preferredFPS = 30;
    }
    return self;
}

- (BOOL)running { return _link != nil; }
- (NSTimeInterval)lastTimestamp { return _link ? _link.timestamp : 0.0; }
- (NSInteger)preferredFPS { return _preferredFPS; }

- (void)setPreferredFPS:(NSInteger)fps {
    if (fps < 1) fps = 1;
    if (fps > 120) fps = 120;
    if (_preferredFPS == fps) return;
    _preferredFPS = fps;
    if (_link) {
        // Changing the rate does not restart the link, so no frame is lost.
        _link.preferredFramesPerSecond = fps;
    }
}

- (void)start {
    if (_link) return;
    if (!_target) return;
    _link = [CADisplayLink displayLinkWithTarget:_target selector:_selector];
    _link.preferredFramesPerSecond = _preferredFPS;
    // Common modes keeps the animation alive during scroll tracking.
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stop {
    if (!_link) return;
    [_link invalidate];
    _link = nil;
}

- (void)dealloc {
    [_link invalidate];
}

@end
