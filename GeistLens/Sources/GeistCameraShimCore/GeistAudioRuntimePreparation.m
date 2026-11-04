#import "GeistAudioRuntimePreparation.h"

typedef struct {
    OSStatus status;
    BOOL complete;
} PreparationResult;

@implementation GeistAudioRuntimePreparation {
    NSCondition *_condition;
    BOOL _preparing;
    BOOL _complete;
    NSUInteger _waiters;
    OSStatus _result;
}

- (instancetype)init {
    self = [super init];
    if (self) _condition = [NSCondition new];
    return self;
}

- (OSStatus)prepareWithOutputPermitted:(BOOL)permitted
                        createOutput:(id<GeistAudioPreparationOutput> (^)(void))createOutput {
    [_condition lock];
    if (_preparing) return [self waitForPreparation];
    if (_complete || _waiters > 0) return [self unlockResult];
    if (!permitted) {
        [_condition unlock];
        return noErr;
    }
    _preparing = YES;
    [_condition unlock];
    return [self publishResult:[self prepareOutput:createOutput()]];
}

- (OSStatus)waitForPreparation {
    _waiters++;
    while (_preparing) [_condition wait];
    _waiters--;
    return [self unlockResult];
}

- (OSStatus)unlockResult {
    OSStatus result = _result;
    [_condition unlock];
    return result;
}

- (OSStatus)publishResult:(PreparationResult)result {
    [_condition lock];
    _result = result.status;
    _complete = result.complete;
    _preparing = NO;
    [_condition broadcast];
    [_condition unlock];
    return result.status;
}

- (PreparationResult)prepareOutput:(id<GeistAudioPreparationOutput>)output {
    if (!output) return (PreparationResult){ kAudio_MemFullError, NO };
    OSStatus status = [output start];
    BOOL ready = status == noErr && [output awaitReadiness];
    if (status == noErr && !ready) status = kAudioUnitErr_CannotDoInCurrentContext;
    OSStatus cleanup = [output close];
    // A retained native unit must not be compounded by another preparation attempt.
    return (PreparationResult){ status != noErr ? status : cleanup, ready || cleanup != noErr };
}

@end
