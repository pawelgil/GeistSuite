#import "FrontCamera.h"
#import "CameraDevices.h"
#import "Session.h"
#import "Source.h"
#import "Util.h"
#import <UIKit/UIKit.h>
#import <stdatomic.h>

static IMP originalExposes;
static IMP originalActive;
static _Atomic int32_t activeType;

static BOOL isVirtualFront(AVCaptureDevice *device) {
    GeistCamSource *source = findDeviceByUniqueID(device.uniqueID);
    return source && (source->deviceType == GeistCameraDeviceVirtualWide ||
                      source->deviceType == GeistCameraDeviceVirtualUltraWide);
}

static BOOL exposesConstituents(AVCaptureDevice *device, SEL selector) {
    if (isVirtualFront(device)) return YES;
    return ((BOOL (*)(id, SEL))originalExposes)(device, selector);
}

static NSArray<AVCaptureDevice *> *runningFrontDevices(void) {
    NSMutableOrderedSet *devices = [NSMutableOrderedSet orderedSet];
    for (AVCaptureSession *session in snapshotRunningSessions()) {
        for (AVCaptureInput *input in session.inputs) {
            if (![input isKindOfClass:AVCaptureDeviceInput.class]) continue;
            AVCaptureDevice *device = ((AVCaptureDeviceInput *)input).device;
            if (isVirtualFront(device)) [devices addObject:device];
        }
    }
    return devices.array;
}

static AVCaptureDevice *activeConstituent(AVCaptureDevice *device, SEL selector) {
    if (!isVirtualFront(device)) return ((id (*)(id, SEL))originalActive)(device, selector);
    if (![runningFrontDevices() containsObject:device]) return nil;
    int32_t type = atomic_load(&activeType);
    for (AVCaptureDevice *lens in device.constituentDevices) {
        GeistCamSource *source = findDeviceByUniqueID(lens.uniqueID);
        if (source && source->deviceType == type) return lens;
    }
    return nil;
}

static void refreshFrontCamera(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            ![scene.session.role isEqual:UIWindowSceneSessionRoleApplication] ||
            scene.activationState == UISceneActivationStateBackground) continue;
        UIScreen *screen = ((UIWindowScene *)scene).screen;
        if (![screen respondsToSelector:@selector(_display)]) continue;
        id display = [screen performSelector:@selector(_display)];
        if (![display respondsToSelector:@selector(deviceName)]) continue;
        NSString *name = [display performSelector:@selector(deviceName)];
        int32_t previous = atomic_load(&activeType);
        int32_t next = geistcam_constituentType(name, previous);
        if (next == previous) continue;
        NSArray *devices = runningFrontDevices();
        for (id device in devices) [device willChangeValueForKey:@"activePrimaryConstituentDevice"];
        atomic_store(&activeType, next);
        for (id device in devices) [device didChangeValueForKey:@"activePrimaryConstituentDevice"];
        return;
    }
}

void refreshFrontCameraForSession(void) {
    if (!originalActive) return;
    dispatch_async(dispatch_get_main_queue(), ^{ refreshFrontCamera(); });
}

void installFrontCameraHooks(void) {
    if (![NSProcessInfo.processInfo.environment[@"SIMULATOR_MODEL_IDENTIFIER"] isEqual:@"iPhone19,4"]) return;
    swizzleMethod(@"AVCaptureDevice", NSSelectorFromString(@"_exposesOmahaConstituentDevices"),
                  (IMP)exposesConstituents, &originalExposes);
    swizzleMethod(@"AVCaptureFigVideoDevice", @selector(activePrimaryConstituentDevice),
                  (IMP)activeConstituent, &originalActive);
    for (NSString *name in @[UISceneWillConnectNotification, UISceneDidActivateNotification,
                             @"UIWindowDidMoveToScreenNotification"]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
            refreshFrontCameraForSession();
        }];
    }
}
