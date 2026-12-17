#include "CMultitouch.h"

#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>

typedef CFTypeRef MTDeviceRef;
typedef int (*ContactCallback)(MTDeviceRef, const MTContact *, int32_t, double, int32_t);

static struct {
    CFArrayRef (*createList)(void);
    MTDeviceRef (*createDefault)(void);
    bool (*supportsForce)(MTDeviceRef);
    void (*registerCallback)(MTDeviceRef, ContactCallback);
    void (*unregisterCallback)(MTDeviceRef, ContactCallback);
    int (*start)(MTDeviceRef, int);
    int (*stop)(MTDeviceRef);
} api;

static MTDeviceRef activeDevice;
static MTFrameHandler activeHandler;

static bool loadAPI(void) {
    static bool loaded;
    if (loaded) return true;
    void *lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW);
    if (!lib) return false;
    api.createList = dlsym(lib, "MTDeviceCreateList");
    api.createDefault = dlsym(lib, "MTDeviceCreateDefault");
    api.supportsForce = dlsym(lib, "MTDeviceSupportsForce");
    api.registerCallback = dlsym(lib, "MTRegisterContactFrameCallback");
    api.unregisterCallback = dlsym(lib, "MTUnregisterContactFrameCallback");
    api.start = dlsym(lib, "MTDeviceStart");
    api.stop = dlsym(lib, "MTDeviceStop");
    loaded = api.createList && api.createDefault && api.supportsForce && api.registerCallback
        && api.unregisterCallback && api.start && api.stop;
    return loaded;
}

// The default trackpad if it senses force, otherwise any other attached one that does.
static MTDeviceRef copyForceTrackpad(void) {
    MTDeviceRef device = api.createDefault();
    if (device && api.supportsForce(device)) return device;
    if (device) CFRelease(device);

    MTDeviceRef found = NULL;
    CFArrayRef devices = api.createList();
    if (!devices) return NULL;
    for (CFIndex i = 0; i < CFArrayGetCount(devices) && !found; i++) {
        MTDeviceRef candidate = CFArrayGetValueAtIndex(devices, i);
        if (api.supportsForce(candidate)) found = CFRetain(candidate);
    }
    CFRelease(devices);
    return found;
}

static int forwardFrame(MTDeviceRef device, const MTContact *contacts, int32_t count, double timestamp, int32_t frame) {
    (void)device;
    (void)frame;
    MTFrameHandler handler = activeHandler;
    if (handler) handler(contacts, count, timestamp);
    return 0;
}

MTStartResult MTReaderStart(MTFrameHandler handler) {
    MTReaderStop();
    if (!loadAPI()) return MTStartFrameworkUnavailable;
    MTDeviceRef device = copyForceTrackpad();
    if (!device) return MTStartNoForceTrackpad;

    activeHandler = handler;
    api.registerCallback(device, forwardFrame);
    if (api.start(device, 0) != 0) {
        api.unregisterCallback(device, forwardFrame);
        CFRelease(device);
        activeHandler = NULL;
        return MTStartFailed;
    }
    activeDevice = device;
    return MTStartOK;
}

void MTReaderStop(void) {
    if (!activeDevice) return;
    api.unregisterCallback(activeDevice, forwardFrame);
    api.stop(activeDevice);
    CFRelease(activeDevice);
    activeDevice = NULL;
    activeHandler = NULL;
}
