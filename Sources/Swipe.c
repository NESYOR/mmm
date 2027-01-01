#include "Swipe.h"
#include <math.h>
#include <string.h>

const GestureSensitivity defaultSensitivity = {
    .swipeDistance = 0.12f,
    .pinchDistance = 0.12f,
    .zoomSensitivity = 2.0,
    .placementDelay = 0.075,
    .tapDuration = 0.25,
    .motionTimeout = 0.8
};

static float distanceBetween(Contact a, Contact b) {
    return hypotf(a.x - b.x, a.y - b.y);
}

static GestureKind motion(const GestureSession *session, const Contact *points,
                          const float *dx, const float *dy, float x, float y) {
    // A change in separation counts only if both fingers move in opposing directions.
    if (session->peak == 2 && dx[0] * dx[1] + dy[0] * dy[1] < 0 &&
        hypotf(dx[0], dy[0]) >= 0.035f && hypotf(dx[1], dy[1]) >= 0.035f) {
        float change = distanceBetween(points[0], points[1])
                     - distanceBetween(session->start[0], session->start[1]);
        if (fabsf(change) >= session->sensitivity.pinchDistance) return change < 0 ? Pinch : Spread;
    }

    bool horizontal = fabsf(x) > fabsf(y);
    float along = horizontal ? x : y;
    float across = horizontal ? y : x;
    if (fabsf(along) < session->sensitivity.swipeDistance || fabsf(along) < 1.6f * fabsf(across)) return NoGesture;
    for (int i = 0; i < session->peak; i++) {
        float movement = horizontal ? dx[i] : dy[i];
        if ((along > 0 ? movement : -movement) < 0.055f) return NoGesture;
    }
    if (horizontal) return x > 0 ? Right : Left;
    return y > 0 ? Up : Down;
}

GestureKind recognize(GestureSession *session, const Contact *points, int count, double time) {
    if (count == 0) {
        bool tap = !session->locked && session->tapPossible && session->peak >= 1
                && time - session->firstTouch <= session->sensitivity.tapDuration;
        *session = (GestureSession){0};
        return tap ? Tap : NoGesture;
    }
    if (session->locked) return NoGesture;

    // Allow staggered releases for taps, but reject fingers landing again mid-release.
    if (count > 4 || (session->previousCount < session->peak && count > session->previousCount)) {
        session->locked = true;
        return NoGesture;
    }
    session->previousCount = count;
    if (!session->peak) {
        if (!session->sensitivity.motionTimeout) session->sensitivity = defaultSensitivity;
        session->firstTouch = time;
        session->tapPossible = true;
    }
    if (count > session->peak) {
        if (time - session->firstTouch > 0.1) session->tapPossible = false;
        session->peak = count;
        session->began = time;
        memcpy(session->start, points, count * sizeof(Contact));
        return NoGesture;
    }
    // Keep checking motion for the full tap window, even after the landing delay.
    if (session->peak == 1 && time - session->firstTouch > session->sensitivity.tapDuration)
        return NoGesture;
    if (time - session->began > session->sensitivity.motionTimeout) {
        session->locked = true;
        return NoGesture;
    }

    float dx[4], dy[4], x = 0, y = 0;
    for (int i = 0; i < count; i++) {
        int j = 0;
        while (j < session->peak && session->start[j].id != points[i].id) j++;
        if (j == session->peak) {
            session->locked = true;
            return NoGesture;
        }
        dx[i] = points[i].x - session->start[j].x;
        dy[i] = points[i].y - session->start[j].y;
        if (dx[i] * dx[i] + dy[i] * dy[i] > 0.04f * 0.04f) session->tapPossible = false;
        x += dx[i] / count;
        y += dy[i] / count;
    }

    if (count < 2 || count < session->peak || time - session->began < session->sensitivity.placementDelay) return NoGesture;
    GestureKind result = motion(session, points, dx, dy, x, y);
    if (result == Pinch || result == Spread)
        session->lastDistance = distanceBetween(points[0], points[1]);
    if (result != NoGesture) session->locked = true;
    return result;
}

bool updateMagnification(GestureSession *session, const Contact *points, int count, double *delta) {
    *delta = 0;
    if (count != 2 || session->lastDistance <= 0) return false;
    int a = session->start[0].id;
    int b = session->start[1].id;
    if (!((points[0].id == a && points[1].id == b) ||
          (points[0].id == b && points[1].id == a))) return false;

    float distance = distanceBetween(points[0], points[1]);
    float change = distance - session->lastDistance;
    if (fabsf(change) >= 0.002f) {
        // Scaling by exp(change) makes equal outward and inward travel cancel.
        *delta = expm1(session->sensitivity.zoomSensitivity * change);
        session->lastDistance = distance;
    }
    return true;
}

int tapClickCount(TapSequence *sequence, double time, double x, double y, double interval) {
    double elapsed = time - sequence->time;
    // Allow a small amount of pointer drift between lifts, measured in screen points.
    if (sequence->pending && elapsed > 0 && elapsed <= interval &&
        hypot(x - sequence->x, y - sequence->y) <= 4.0) {
        sequence->pending = false;
        return 2;
    }
    *sequence = (TapSequence){.pending = true, .time = time, .x = x, .y = y};
    return 1;
}
