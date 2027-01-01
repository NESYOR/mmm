#import "Mouse.h"
#include <dlfcn.h>

// Private MultitouchSupport ABI. Only copy active positions while the frame is valid.
typedef struct {
    int frame;
    double timestamp;
    int path, state, finger, hand;
    float x, y, vx, vy;
    float attributes[12];
} Touch;
_Static_assert(sizeof(Touch) == 96, "Unexpected touch layout");

typedef int (*Callback)(CFTypeRef, Touch *, int, double, int);
static CFArrayRef devices;
static CFTypeRef mouse;
static void (*unregisterFrame)(CFTypeRef, Callback);
static int (*stopDevice)(CFTypeRef);
static FrameHandler onFrame;
static Swipe swipe;

typedef struct {
    Contact points[4];
    int count;
} Frame;

static int receive(CFTypeRef device, Touch *touches, int count, double time, int number) {
    Frame frame = {0};
    for (int i = 0; i < count; i++) {
        Touch t = touches[i];
        if (t.state != 3 && t.state != 4) continue;
        if (frame.count < 4) {
            frame.points[frame.count] = (Contact){t.path, t.x, t.y};
        }
        frame.count++;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!mouse || device != mouse) return;
        Direction direction = recognize(&swipe, frame.points, frame.count, time);
        onFrame(frame.count, direction);
    });
    return 0;
}

void disconnectMouse(void) {
    if (mouse) {
        unregisterFrame(mouse, receive);
        stopDevice(mouse);
        mouse = NULL;
    }
    if (devices) CFRelease(devices);
    devices = NULL;
    swipe = (Swipe){0};
    onFrame = nil;
}

NSString *connectMouse(FrameHandler handler) {
    disconnectMouse();
    static void *library;
    if (!library) {
        library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW);
    }
    if (!library) return @"MultitouchSupport unavailable";
    CFArrayRef (*list)(void) = dlsym(library, "MTDeviceCreateList");
    int (*familyID)(CFTypeRef, int *) = dlsym(library, "MTDeviceGetFamilyID");
    void (*registerFrame)(CFTypeRef, Callback) = dlsym(library, "MTRegisterContactFrameCallback");
    unregisterFrame = dlsym(library, "MTUnregisterContactFrameCallback");
    int (*start)(CFTypeRef, int) = dlsym(library, "MTDeviceStart");
    stopDevice = dlsym(library, "MTDeviceStop");
    if (!list || !familyID || !registerFrame || !unregisterFrame || !start || !stopDevice)
        return @"Incompatible MultitouchSupport version";

    devices = list();
    for (CFIndex i = 0; devices && i < CFArrayGetCount(devices); i++) {
        CFTypeRef device = CFArrayGetValueAtIndex(devices, i);
        int family = 0;
        familyID(device, &family);
        if (family != 112 && family != 113) continue;
        mouse = device;
        onFrame = handler;
        registerFrame(mouse, receive);
        if (start(mouse, 0) == 0) return @"Monitoring Magic Mouse";
        disconnectMouse();
        return @"Couldn’t start Magic Mouse input";
    }
    disconnectMouse();
    return @"No supported Magic Mouse found";
}
