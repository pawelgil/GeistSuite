#import "CameraDevices.h"

NSArray<NSNumber *> *geistcam_frontDevices(NSString *model, BOOL supportsDuo) {
    if (!supportsDuo || ![model isEqualToString:@"iPhone19,4"]) return @[@(GeistCameraDeviceWide)];
    return @[@(GeistCameraDeviceVirtualWide), @(GeistCameraDeviceVirtualUltraWide),
             @(GeistCameraDeviceOuter), @(GeistCameraDeviceInner)];
}

GeistCameraDeviceType geistcam_constituentType(NSString *display, GeistCameraDeviceType previous) {
    if ([display isEqualToString:@"primary"]) return GeistCameraDeviceOuter;
    if ([display isEqualToString:@"primary-1"]) return GeistCameraDeviceInner;
    return previous;
}
