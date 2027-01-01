#include "../Sources/Swipe.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    Contact start[] = {{1,.2,.5},{2,.4,.5},{3,.6,.5},{4,.8,.5}};
    for (int n = 2; n <= 4; n++) {
        for (Direction d = Left; d <= Down; d++) {
            Swipe s = {0};
            Contact end[4];
            for (int i = 0; i < n; i++) {
                end[i] = start[n-1-i];
                end[i].x += .15 * ((d == Right) - (d == Left));
                end[i].y += .15 * ((d == Up) - (d == Down));
            }
            assert(recognize(&s,start,n-1,0) == NoSwipe);
            assert(recognize(&s,start,n,.02) == NoSwipe);
            assert(recognize(&s,end,n,.05) == NoSwipe);
            assert(recognize(&s,end,n,.2) == d);
            assert(recognize(&s,end,n,.3) == NoSwipe);
            assert(recognize(&s,NULL,0,.4) == NoSwipe);
            assert(!s.locked && s.peak == 0);
        }
    }
    Contact moved[] = {{1,.4,.5},{2,.6,.5},{3,.8,.5}};
    Swipe s = {0};
    assert(recognize(&s,start,2,0) == NoSwipe);
    assert(recognize(&s,moved,2,.04) == NoSwipe);
    assert(recognize(&s,moved,3,.06) == NoSwipe);
    assert(recognize(&s,start,3,.2) == Left);
    s = (Swipe){0};
    recognize(&s,start,3,0);
    assert(recognize(&s,moved,2,.2) == NoSwipe);
    assert(recognize(&s,start,2,.4) == NoSwipe);
    s = (Swipe){0};
    recognize(&s,start,4,0);
    assert(recognize(&s,moved,3,.2) == NoSwipe);
    assert(recognize(&s,moved,3,.3) == NoSwipe);
    s = (Swipe){0};
    recognize(&s,start,3,0);
    assert(recognize(&s,moved,3,1) == NoSwipe);
    s = (Swipe){0};
    recognize(&s,start,3,0);
    moved[2] = start[2];
    assert(recognize(&s,moved,3,.2) == NoSwipe);
    moved[2].x = .8;
    moved[2].id = 5;
    assert(recognize(&s,moved,3,.3) == NoSwipe);
    puts("Swipe tests passed");
}
