#import "GeistDisplaySubscription.h"
#import "SimDevice.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <xpc/xpc.h>

typedef void (^DisplayHandler)(NSArray<NSNumber *> * _Nullable);
typedef xpc_endpoint_t (*CreateEndpoint)(mach_port_t);
typedef void (*EnableReplies)(xpc_connection_t);

static const char *feature = "com.apple.coredevice.feature.displayinfoupdates";

static xpc_object_t clientVersion(void) {
    NSBundle *bundle = [NSBundle bundleWithPath:@"/Library/Developer/PrivateFrameworks/CoreDevice.framework"];
    NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleVersion"];
    if (!version.length) return nil;
    xpc_object_t numbers = xpc_array_create_empty();
    for (NSString *part in [version componentsSeparatedByString:@"."]) {
        NSScanner *scanner = [NSScanner scannerWithString:part];
        unsigned long long number;
        if (![scanner scanUnsignedLongLong:&number] || !scanner.isAtEnd) return nil;
        xpc_array_set_uint64(numbers, XPC_ARRAY_APPEND, number);
    }
    xpc_object_t result = xpc_dictionary_create_empty();
    xpc_dictionary_set_string(result, "stringValue", version.UTF8String);
    xpc_dictionary_set_value(result, "components", numbers);
    xpc_dictionary_set_int64(result, "originalComponentsCount", xpc_array_get_count(numbers));
    return result;
}

static xpc_object_t subscription(NSUUID *device, NSUUID *channel, xpc_object_t version) {
    uuid_t bytes;
    [channel getUUIDBytes:bytes];
    xpc_object_t proxy = xpc_dictionary_create_empty();
    xpc_dictionary_set_uuid(proxy, "sideChannel", bytes);
    xpc_object_t input = xpc_dictionary_create_empty();
    xpc_dictionary_set_value(input, "streamProxy", proxy);
    xpc_dictionary_set_value(input, "actualInput", xpc_dictionary_create_empty());
    xpc_object_t request = xpc_dictionary_create_empty();
    xpc_dictionary_set_string(request, "CoreDevice.actionIdentifier", "com.apple.coredevice.action.displayinfoupdates");
    xpc_dictionary_set_string(request, "CoreDevice.featureIdentifier", feature);
    xpc_dictionary_set_string(request, "CoreDevice.invocationIdentifier", NSUUID.UUID.UUIDString.UTF8String);
    xpc_dictionary_set_string(request, "CoreDevice.deviceIdentifier", device.UUIDString.UTF8String);
    xpc_dictionary_set_value(request, "CoreDevice.coreDeviceVersion", version);
    xpc_dictionary_set_int64(request, "CoreDevice.CoreDeviceDDIProtocolVersion", 0);
    xpc_dictionary_set_value(request, "CoreDevice.input", input);
    return request;
}

static NSArray<NSNumber *> *activePanels(xpc_object_t snapshot) {
    if (xpc_get_type(snapshot) != XPC_TYPE_DICTIONARY || !xpc_dictionary_get_bool(snapshot, "current")) return nil;
    xpc_object_t displays = xpc_dictionary_get_array(snapshot, "displays");
    if (!displays) return nil;
    NSMutableArray *ids = [NSMutableArray array];
    xpc_array_apply(displays, ^bool(size_t index, xpc_object_t display) {
        if (xpc_get_type(display) != XPC_TYPE_DICTIONARY) return true;
        if (xpc_dictionary_get_value(display, "external") != XPC_BOOL_FALSE ||
            !xpc_dictionary_get_bool(display, "active")) return true;
        uint64_t value = xpc_dictionary_get_uint64(display, "displayId");
        if (!value) value = xpc_dictionary_get_int64(display, "displayId");
        if (value && value <= UINT32_MAX) [ids addObject:@(value)];
        return true;
    });
    return ids;
}

static BOOL failed(xpc_object_t message) {
    return xpc_get_type(message) == XPC_TYPE_ERROR ||
        (xpc_get_type(message) == XPC_TYPE_DICTIONARY &&
         (xpc_dictionary_get_value(message, "XPCErrorDescription") || xpc_dictionary_get_value(message, "CoreDevice.error")));
}

static void receive(xpc_object_t event, NSUUID *channel, DisplayHandler handler) {
    if (failed(event)) { handler(nil); return; }
    if (xpc_get_type(event) != XPC_TYPE_DICTIONARY) return;
    const char *key = xpc_dictionary_get_string(event, "XPCSideChannel.uniqueIdentifier");
    if (!key || ![channel.UUIDString isEqualToString:@(key)]) return;
    xpc_object_t status = xpc_dictionary_get_dictionary(event, "CoreDevice.XPCMessageKey.sideChannelStatus");
    xpc_object_t push = status ? xpc_dictionary_get_dictionary(status, "pushing") : nil;
    xpc_object_t elements = push ? xpc_dictionary_get_array(push, "elements") : nil;
    if (!elements) { handler(nil); return; }
    xpc_array_apply(elements, ^bool(size_t index, xpc_object_t element) {
        NSArray *ids = activePanels(element);
        if (ids) handler(ids);
        return true;
    });
}

@implementation GeistDisplaySubscription {
    mach_port_t _port;
    xpc_connection_t _connection;
}

- (instancetype)initWithDevice:(SimDevice *)device handler:(DisplayHandler)handler {
    if (!(self = [super init])) return nil;
    CreateEndpoint endpoint = (CreateEndpoint)dlsym(RTLD_DEFAULT, "xpc_endpoint_create_mach_port_4sim");
    EnableReplies enable = (EnableReplies)dlsym(RTLD_DEFAULT, "xpc_connection_enable_sim2host_4sim");
    xpc_object_t version = clientVersion();
    if (!endpoint || !enable || !version || !device.UDID) return nil;
    _port = [device lookup:@(feature) error:NULL];
    if (!_port) return nil;
    xpc_endpoint_t target = endpoint(_port);
    if (!target || !(_connection = xpc_connection_create_from_endpoint(target))) return nil;

    NSUUID *channel = NSUUID.UUID;
    dispatch_queue_t queue = dispatch_queue_create("com.geist.display-updates", DISPATCH_QUEUE_SERIAL);
    xpc_connection_set_target_queue(_connection, queue);
    xpc_connection_set_event_handler(_connection, ^(xpc_object_t event) { receive(event, channel, handler); });
    enable(_connection);
    xpc_connection_resume(_connection);
    xpc_connection_send_message_with_reply(_connection, subscription(device.UDID, channel, version), queue, ^(xpc_object_t reply) {
        if (failed(reply)) handler(nil);
    });
    return self;
}

- (void)dealloc {
    if (_connection) xpc_connection_cancel(_connection);
    if (_port) mach_port_deallocate(mach_task_self(), _port);
}
@end
