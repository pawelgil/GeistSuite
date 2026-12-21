#import "VideoSample.h"
#import <Foundation/Foundation.h>

CMSampleBufferRef GC_CreateVideoSample(CVPixelBufferRef image, CMTime presentationTime,
                                        uint32_t orientation, CFStringRef orientationKey) {
    CMSampleTimingInfo timing = {
        .duration = orientation ? kCMTimeInvalid : CMTimeMake(1, 30),
        .presentationTimeStamp = presentationTime,
        .decodeTimeStamp = kCMTimeInvalid,
    };
    CMVideoFormatDescriptionRef format = NULL;
    if (CMVideoFormatDescriptionCreateForImageBuffer(NULL, image, &format) != noErr) return NULL;
    CMSampleBufferRef sample = NULL;
    OSStatus status = CMSampleBufferCreateForImageBuffer(NULL, image, true, NULL, NULL,
                                                         format, &timing, &sample);
    CFRelease(format);
    if (status != noErr) return NULL;
    if (orientation) {
        CMSetAttachment(sample, orientationKey, (__bridge CFNumberRef)@(orientation),
                        kCMAttachmentMode_ShouldNotPropagate);
    } else {
        CFArrayRef attachments = CMSampleBufferGetSampleAttachmentsArray(sample, true);
        if (attachments && CFArrayGetCount(attachments) > 0) {
            CFMutableDictionaryRef first = (CFMutableDictionaryRef)CFArrayGetValueAtIndex(attachments, 0);
            CFDictionarySetValue(first, kCMSampleAttachmentKey_DisplayImmediately, kCFBooleanTrue);
        }
    }
    return sample;
}
