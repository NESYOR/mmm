#pragma once
#include <stdbool.h>

typedef struct {
    int id;
    float x, y;
} Contact;

typedef enum { NoGesture, Left, Right, Up, Down, Tap, Pinch, Spread } GestureKind;

typedef struct {
    float swipeDistance;
    float pinchDistance;
    double zoomSensitivity;
    double placementDelay;
    double tapDuration;
    double motionTimeout;
} GestureSensitivity;

extern const GestureSensitivity defaultSensitivity;

typedef struct {
    GestureSensitivity sensitivity;
    Contact start[4];
    int peak;
    int previousCount;
    double firstTouch;
    double began;
    bool tapPossible;
    bool locked;
    float lastDistance;
} GestureSession;

GestureKind recognize(GestureSession *session, const Contact *points, int count, double time);

// After a pinch or spread, follow the original pair until either contact leaves.
bool updateMagnification(GestureSession *session, const Contact *points, int count, double *delta);

typedef struct {
    bool pending;
    double time, x, y;
} TapSequence;

int tapClickCount(TapSequence *sequence, double time, double x, double y, double interval);
