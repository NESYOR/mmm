#pragma once
#include <stdbool.h>

typedef struct {
    int id;
    float x, y;
} Contact;

typedef enum { NoGesture, Left, Right, Up, Down, Tap, Pinch, Spread } GestureKind;

typedef struct {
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
