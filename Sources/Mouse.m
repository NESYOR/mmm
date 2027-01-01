#import "Mouse.h"
#import <CoreGraphics/CoreGraphics.h>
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
static GestureHandler onGesture;
static GestureSession session;
static ZoomHandler activeZoom;
static GestureSensitivity sensitivity;

void setSensitivity(GestureSensitivity settings) {
    sensitivity = settings;
}

static void finishZoom(void) {
    if (activeZoom) activeZoom(0, true);
    activeZoom = nil;
}

typedef struct {
    Contact points[4];
    int count;
} Frame;

static bool mouseUsedDuringTap(double duration) {
    CGEventSourceStateID source = kCGEventSourceStateHIDSystemState;
    if (CGEventSourceButtonState(source, kCGMouseButtonLeft) ||
        CGEventSourceButtonState(source, kCGMouseButtonRight)) return true;

    // Touch frames and physical button events can arrive a few milliseconds apart.
    const CGEventType events[] = {kCGEventLeftMouseDown, kCGEventLeftMouseUp,
                                  kCGEventRightMouseDown, kCGEventRightMouseUp,
                                  kCGEventScrollWheel};
    for (size_t i = 0; i < sizeof(events) / sizeof(events[0]); i++) {
        if (CGEventSourceSecondsSinceLastEventType(source, events[i]) <= duration + 0.02)
            return true;
    }
    return false;
}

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
        if (activeZoom) {
            double delta;
            if (!updateMagnification(&session, frame.points, frame.count, &delta))
                finishZoom();
            else if (delta != 0)
                activeZoom(delta, false);
        }
        // Keep thresholds stable until all contacts have lifted.
        if (!session.peak && frame.count) session.sensitivity = sensitivity;
        // A tap completes on the empty frame, when recognize resets the session.
        int fingers = frame.count ? frame.count : session.peak;
        double duration = time - session.firstTouch;
        GestureKind kind = recognize(&session, frame.points, frame.count, time);
        if (kind == Tap && fingers == 1 && mouseUsedDuringTap(duration)) return;
        if (kind != NoGesture) activeZoom = onGesture(fingers, kind);
    });
    return 0;
}

void disconnectMouse(void) {
    finishZoom();
    if (mouse) {
        unregisterFrame(mouse, receive);
        stopDevice(mouse);
        mouse = NULL;
    }
    if (devices) CFRelease(devices);
    devices = NULL;
    session = (GestureSession){0};
    onGesture = nil;
}

NSString *connectMouse(GestureHandler handler) {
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
        onGesture = handler;
        registerFrame(mouse, receive);
        if (start(mouse, 0) == 0) return @"Monitoring Magic Mouse";
        disconnectMouse();
        return @"Couldn’t start Magic Mouse input";
    }
    disconnectMouse();
    return @"No supported Magic Mouse found";
}
