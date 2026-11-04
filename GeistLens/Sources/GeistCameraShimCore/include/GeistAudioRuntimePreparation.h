#import <AudioToolbox/AudioToolbox.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol GeistAudioPreparationOutput <NSObject>
- (OSStatus)start;
- (BOOL)awaitReadiness;
- (OSStatus)close;
@end

@interface GeistAudioRuntimePreparation : NSObject
- (OSStatus)prepareWithOutputPermitted:(BOOL)permitted
                        createOutput:(id<GeistAudioPreparationOutput> _Nullable (^)(void))createOutput;
@end

NS_ASSUME_NONNULL_END
