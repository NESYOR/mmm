#include "../Sources/Swipe.h"
#include <assert.h>
#include <stdio.h>

static void testDoubleTap(void) {
    TapSequence taps = {0};
    assert(tapClickCount(&taps, 1, 100, 100, .5) == 1);
    assert(tapClickCount(&taps, 1.25, 102, 101, .5) == 2);
    assert(tapClickCount(&taps, 1.5, 102, 101, .5) == 1);
    // Moving to a new target or exceeding the configured interval starts a new pair.
    assert(tapClickCount(&taps, 1.75, 110, 101, .5) == 1);
    assert(tapClickCount(&taps, 2, 110, 101, .2) == 1);
    assert(tapClickCount(&taps, 2.25, 110, 101, .25) == 2);
}

static void testSingleTap(void) {
    Contact start = {1,.5,.5};
    Contact jitter = {1,.51,.5};
    Contact scroll = {1,.5,.6};
    GestureSession session = {0};

    assert(recognize(&session, &start, 1, 0) == NoGesture);
    assert(recognize(&session, &jitter, 1, .08) == NoGesture);
    assert(recognize(&session, NULL, 0, .12) == Tap);
    assert(recognize(&session, NULL, 0, .13) == NoGesture);

    // Scrolling can begin after the multi-finger landing window.
    recognize(&session, &start, 1, 0);
    assert(recognize(&session, &scroll, 1, .15) == NoGesture);
    assert(recognize(&session, &start, 1, .18) == NoGesture);
    assert(recognize(&session, NULL, 0, .2) == NoGesture);

    recognize(&session, &start, 1, 0);
    assert(recognize(&session, NULL, 0, .3) == NoGesture);
    session.sensitivity = defaultSensitivity;
    session.sensitivity.tapDuration = .4;
    recognize(&session, &start, 1, 0);
    assert(recognize(&session, NULL, 0, .3) == Tap);
}

static void testTaps(void) {
    Contact points[] = {{1,.2,.5},{2,.4,.5},{3,.6,.5},{4,.8,.5}};
    GestureSession session = {0};
    for (int n = 2; n <= 4; n++) {
        for (int i = 1; i <= n; i++)
            assert(recognize(&session, points, i, i * .015) == NoGesture);
        for (int i = n - 1; i > 0; i--)
            assert(recognize(&session, points, i, .15 - i * .01) == NoGesture);
        assert(session.peak == n);
        assert(recognize(&session, NULL, 0, .16) == Tap);
        assert(recognize(&session, NULL, 0, .17) == NoGesture);
    }

    // Ignore long holds, excessive motion and late arrivals.
    recognize(&session, points, 2, 0);
    assert(recognize(&session, NULL, 0, .3) == NoGesture);
    recognize(&session, points, 2, 0);
    points[0].x += .06;
    assert(recognize(&session, points, 2, .05) == NoGesture);
    assert(recognize(&session, NULL, 0, .12) == NoGesture);
    recognize(&session, points, 1, 0);
    recognize(&session, points, 2, .15);
    assert(recognize(&session, NULL, 0, .2) == NoGesture);
}

static void testPinchAndSpread(void) {
    Contact wide[] = {{1,.3,.3},{2,.7,.7}};
    Contact narrow[] = {{2,.6,.6},{1,.4,.4}};
    GestureSession session = {0};
    assert(recognize(&session, wide, 2, 0) == NoGesture);
    assert(recognize(&session, narrow, 2, .04) == NoGesture);
    assert(recognize(&session, narrow, 2, .1) == Pinch);
    double delta;
    assert(updateMagnification(&session, narrow, 2, &delta) && delta == 0);
    assert(updateMagnification(&session, wide, 2, &delta) && delta > 0);
    double scale = 1 + delta;
    assert(updateMagnification(&session, narrow, 2, &delta) && delta < 0);
    scale *= 1 + delta;
    assert(scale > .99999 && scale < 1.00001);
    Contact replacement[] = {{1,.3,.3},{3,.7,.7}};
    assert(!updateMagnification(&session, replacement, 2, &delta));
    assert(!updateMagnification(&session, wide, 1, &delta));
    assert(!updateMagnification(&session, NULL, 0, &delta));
    assert(recognize(&session, wide, 2, .15) == NoGesture);
    assert(recognize(&session, NULL, 0, .2) == NoGesture);
    recognize(&session, narrow, 2, 0);
    assert(recognize(&session, wide, 2, .1) == Spread);
    assert(updateMagnification(&session, narrow, 2, &delta) && delta < 0);
    assert(recognize(&session, NULL, 0, .2) == NoGesture);

    // A single moving finger can change separation without a pinch.
    recognize(&session, wide, 2, 0);
    wide[0].x = .55;
    assert(recognize(&session, wide, 2, .1) == NoGesture);
    assert(recognize(&session, NULL, 0, .2) == NoGesture);
}

static void testSensitivity(void) {
    Contact start[] = {{1,.2,.5},{2,.6,.5}};
    Contact shortSwipe[] = {{1,.3,.5},{2,.7,.5}};
    Contact longSwipe[] = {{1,.4,.5},{2,.8,.5}};
    Contact slightPinch[] = {{1,.25,.5},{2,.55,.5}};
    GestureSensitivity settings = defaultSensitivity;
    GestureSession session = {0};

    recognize(&session, start, 2, 0);
    assert(recognize(&session, shortSwipe, 2, .1) == NoGesture);
    assert(recognize(&session, NULL, 0, .2) == NoGesture);

    settings.swipeDistance = .08f;
    settings.placementDelay = .15;
    settings.motionTimeout = 1.2;
    session.sensitivity = settings;
    recognize(&session, start, 2, 0);
    assert(recognize(&session, longSwipe, 2, .1) == NoGesture);
    assert(recognize(&session, shortSwipe, 2, .2) == Right);
    recognize(&session, NULL, 0, .3);

    session.sensitivity = settings;
    recognize(&session, start, 2, 0);
    assert(recognize(&session, longSwipe, 2, 1) == Right);
    recognize(&session, NULL, 0, 1.1);

    settings.tapDuration = .4;
    session.sensitivity = settings;
    recognize(&session, start, 2, 0);
    assert(recognize(&session, NULL, 0, .35) == Tap);

    settings.pinchDistance = .08f;
    settings.zoomSensitivity = 1;
    session.sensitivity = settings;
    recognize(&session, start, 2, 0);
    assert(recognize(&session, slightPinch, 2, .2) == Pinch);
    double delta;
    assert(updateMagnification(&session, start, 2, &delta));
    assert(delta > .105 && delta < .106);
    recognize(&session, NULL, 0, .3);

    session.sensitivity = defaultSensitivity;
    recognize(&session, start, 2, 0);
    assert(recognize(&session, slightPinch, 2, .2) == NoGesture);
    assert(recognize(&session, NULL, 0, .35) == NoGesture);
}

int main(void) {
    testSensitivity();
    testDoubleTap();
    testSingleTap();
    testTaps();
    testPinchAndSpread();
    Contact start[] = {{1,.2,.5},{2,.4,.5},{3,.6,.5},{4,.8,.5}};
    for (int n = 2; n <= 4; n++) {
        for (GestureKind d = Left; d <= Down; d++) {
            GestureSession s = {0};
            Contact end[4];
            for (int i = 0; i < n; i++) {
                end[i] = start[n-1-i];
                end[i].x += .15 * ((d == Right) - (d == Left));
                end[i].y += .15 * ((d == Up) - (d == Down));
            }
            assert(recognize(&s,start,n-1,0) == NoGesture);
            assert(recognize(&s,start,n,.02) == NoGesture);
            assert(recognize(&s,end,n,.05) == NoGesture);
            assert(recognize(&s,end,n,.2) == d);
            assert(recognize(&s,end,n,.3) == NoGesture);
            assert(recognize(&s,NULL,0,.4) == NoGesture);
            assert(!s.locked && s.peak == 0);
        }
    }
    Contact moved[] = {{1,.4,.5},{2,.6,.5},{3,.8,.5}};
    GestureSession s = {0};
    assert(recognize(&s,start,2,0) == NoGesture);
    assert(recognize(&s,moved,2,.04) == NoGesture);
    assert(recognize(&s,moved,3,.06) == NoGesture);
    assert(recognize(&s,start,3,.2) == Left);
    s = (GestureSession){0};
    recognize(&s,start,3,0);
    assert(recognize(&s,moved,2,.2) == NoGesture);
    assert(recognize(&s,start,2,.4) == NoGesture);
    s = (GestureSession){0};
    recognize(&s,start,4,0);
    assert(recognize(&s,moved,3,.2) == NoGesture);
    assert(recognize(&s,moved,3,.3) == NoGesture);
    s = (GestureSession){0};
    recognize(&s,start,3,0);
    assert(recognize(&s,moved,3,1) == NoGesture);
    s = (GestureSession){0};
    recognize(&s,start,3,0);
    moved[2] = start[2];
    assert(recognize(&s,moved,3,.2) == NoGesture);
    moved[2].x = .8;
    moved[2].id = 5;
    assert(recognize(&s,moved,3,.3) == NoGesture);
    puts("Gesture tests passed");
}
