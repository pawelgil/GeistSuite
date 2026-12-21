#import <Foundation/Foundation.h>

typedef NS_ENUM(int32_t, GeistCameraDeviceType) {
    GeistCameraDeviceAudio = 0,
    GeistCameraDeviceWide = 2,
    GeistCameraDeviceInner = 22,
    GeistCameraDeviceOuter = 23,
    GeistCameraDeviceVirtualWide = 26,
    GeistCameraDeviceVirtualUltraWide = 27,
};

FOUNDATION_EXPORT NSArray<NSNumber *> * _Nonnull geistcam_frontDevices(
    NSString * _Nullable model, BOOL supportsDuo
);
FOUNDATION_EXPORT GeistCameraDeviceType geistcam_constituentType(
    NSString * _Nullable display, GeistCameraDeviceType previous
);
