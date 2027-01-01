#pragma once
#include <stdbool.h>

typedef struct {
    int id;
    float x, y;
} Contact;

typedef enum { NoSwipe, Left, Right, Up, Down } Direction;

typedef struct {
    Contact start[4];
    int peak;
    double began;
    bool locked;
} Swipe;

Direction recognize(Swipe *session, const Contact *points, int count, double time);
