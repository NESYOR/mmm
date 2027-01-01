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
} GestureSession;

GestureKind recognize(GestureSession *session, const Contact *points, int count, double time);
