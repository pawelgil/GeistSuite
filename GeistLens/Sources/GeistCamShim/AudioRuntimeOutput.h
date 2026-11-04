#import "GeistAudioRuntimePreparation.h"

NS_ASSUME_NONNULL_BEGIN

typedef OSStatus (*GeistAudioComponentFactory)(AudioComponent, AudioComponentInstance *);

@interface GeistAudioRuntimeOutput : NSObject <GeistAudioPreparationOutput>
- (nullable instancetype)initWithFactory:(GeistAudioComponentFactory)factory;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
