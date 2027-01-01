#import <Foundation/Foundation.h>
#import "Swipe.h"

typedef void (^GestureHandler)(int fingers, GestureKind kind);
NSString *connectMouse(GestureHandler handler);
void disconnectMouse(void);
