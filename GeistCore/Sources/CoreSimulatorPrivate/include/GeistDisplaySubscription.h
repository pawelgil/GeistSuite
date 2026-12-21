#import <Foundation/Foundation.h>

@class SimDevice;

NS_ASSUME_NONNULL_BEGIN

@interface GeistDisplaySubscription : NSObject
- (nullable instancetype)initWithDevice:(SimDevice *)device
                               handler:(void (^)(NSArray<NSNumber *> * _Nullable))handler;
@end

NS_ASSUME_NONNULL_END
