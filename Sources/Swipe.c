#include "Swipe.h"
#include <math.h>
#include <string.h>

Direction recognize(Swipe *session, const Contact *points, int count, double time) {
    if (count == 0) {
        *session = (Swipe){0};
        return NoSwipe;
    }
    if (session->locked) return NoSwipe;

    // Once a finger lifts, don't interpret the remaining fingers as a new swipe.
    if (count > 4 || count < session->peak) {
        session->locked = true;
        return NoSwipe;
    }
    if (count < 3) return NoSwipe;
    if (count > session->peak) {
        session->peak = count;
        session->began = time;
        memcpy(session->start, points, count * sizeof(Contact));
        return NoSwipe;
    }
    if (time - session->began > 0.8) {
        session->locked = true;
        return NoSwipe;
    }

    float dx[4], dy[4], x = 0, y = 0;
    for (int i = 0; i < count; i++) {
        int j = 0;
        while (j < count && session->start[j].id != points[i].id) j++;
        if (j == count) {
            session->locked = true;
            return NoSwipe;
        }
        dx[i] = points[i].x - session->start[j].x;
        dy[i] = points[i].y - session->start[j].y;
        x += dx[i] / count;
        y += dy[i] / count;
    }

    // Give a fourth finger time to land before committing a three-finger swipe.
    if (time - session->began < 0.075) return NoSwipe;
    bool horizontal = fabsf(x) > fabsf(y);
    float along = horizontal ? x : y;
    float across = horizontal ? y : x;
    if (fabsf(along) < 0.12f || fabsf(along) < 1.6f * fabsf(across)) return NoSwipe;
    for (int i = 0; i < count; i++) {
        float movement = horizontal ? dx[i] : dy[i];
        if ((along > 0 ? movement : -movement) < 0.055f) return NoSwipe;
    }
    session->locked = true;
    if (horizontal) return x > 0 ? Right : Left;
    return y > 0 ? Up : Down;
}
