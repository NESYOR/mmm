#import <Foundation/Foundation.h>
#import "Swipe.h"

typedef void (^ZoomHandler)(double delta, bool ended);
typedef ZoomHandler (^GestureHandler)(int fingers, GestureKind kind);
NSString *connectMouse(GestureHandler handler);
void disconnectMouse(void);
void setSensitivity(GestureSensitivity sensitivity);
