#pragma once

#import <CoreMedia/CoreMedia.h>

CMSampleBufferRef _Nullable GC_CreateVideoSample(CVPixelBufferRef _Nonnull image,
                                                  CMTime presentationTime,
                                                  uint32_t orientation,
                                                  CFStringRef _Nonnull orientationKey) CF_RETURNS_RETAINED;
