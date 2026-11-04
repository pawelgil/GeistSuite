#import "AudioRuntimeOutput.h"
#import "Util.h"
#include <stdatomic.h>

typedef struct {
    _Atomic unsigned callbacks;
    dispatch_semaphore_t ready;
} OutputCallbacks;

static OSStatus renderSilence(void *context, AudioUnitRenderActionFlags *flags,
                             const AudioTimeStamp *time, UInt32 bus, UInt32 frames,
                             AudioBufferList *buffers) {
    if (buffers) {
        for (UInt32 i = 0; i < buffers->mNumberBuffers; ++i) {
            AudioBuffer *buffer = &buffers->mBuffers[i];
            if (buffer->mData) memset(buffer->mData, 0, buffer->mDataByteSize);
        }
    }
    if (flags) *flags |= kAudioUnitRenderAction_OutputIsSilence;
    OutputCallbacks *callbacks = context;
    if (atomic_fetch_add(&callbacks->callbacks, 1) == 2) dispatch_semaphore_signal(callbacks->ready);
    return noErr;
}

@implementation GeistAudioRuntimeOutput {
    GeistAudioComponentFactory _factory;
    OutputCallbacks *_callbacks;
    AudioUnit _unit;
    BOOL _initialized;
    BOOL _started;
}

- (instancetype)initWithFactory:(GeistAudioComponentFactory)factory {
    self = [super init];
    if (!self) return nil;
    _callbacks = calloc(1, sizeof(*_callbacks));
    if (!_callbacks) return nil;
    _callbacks->ready = dispatch_semaphore_create(0);
    _factory = factory;
    return self;
}

- (void)dealloc {
    // Failed disposal cannot establish callback quiescence; retain that callback context.
    if (!_unit && _callbacks) {
        _callbacks->ready = nil;
        free(_callbacks);
    }
}

- (OSStatus)start {
    OSStatus status = [self createOutput];
    if (status != noErr) return status;
    status = [self configureOutput];
    if (status != noErr) return status;
    status = AudioUnitInitialize(_unit);
    if (status != noErr) return status;
    _initialized = YES;
    status = AudioOutputUnitStart(_unit);
    _started = status == noErr;
    return status;
}

- (BOOL)awaitReadiness {
    BOOL ready = dispatch_semaphore_wait(_callbacks->ready, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) == 0;
    geistcam_markerf("audio runtime preparation: callbacks=%u ready=%d", atomic_load(&_callbacks->callbacks), ready);
    return ready;
}

- (OSStatus)close {
    if (!_unit) return noErr;
    OSStatus stopped = _started ? AudioOutputUnitStop(_unit) : noErr;
    OSStatus uninitialized = _initialized ? AudioUnitUninitialize(_unit) : noErr;
    OSStatus disposed = AudioComponentInstanceDispose(_unit);
    if (disposed == noErr) _unit = NULL;
    geistcam_markerf("audio runtime preparation: stop=%d uninitialize=%d dispose=%d", (int)stopped, (int)uninitialized, (int)disposed);
    if (stopped != noErr) return stopped;
    return uninitialized != noErr ? uninitialized : disposed;
}

- (OSStatus)createOutput {
    AudioComponentDescription description = {
        .componentType = kAudioUnitType_Output,
        .componentSubType = kAudioUnitSubType_RemoteIO,
        .componentManufacturer = kAudioUnitManufacturer_Apple
    };
    AudioComponent component = AudioComponentFindNext(NULL, &description);
    if (!component) return kAudioUnitErr_FailedInitialization;
    OSStatus status = _factory(component, &_unit);
    return status == noErr && !_unit ? kAudioUnitErr_FailedInitialization : status;
}

- (OSStatus)configureOutput {
    UInt32 disabled = 0;
    OSStatus status = AudioUnitSetProperty(_unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input,
                                          1, &disabled, sizeof(disabled));
    if (status != noErr) return status;
    AURenderCallbackStruct callback = { .inputProc = renderSilence, .inputProcRefCon = _callbacks };
    return AudioUnitSetProperty(_unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input,
                                0, &callback, sizeof(callback));
}

@end
