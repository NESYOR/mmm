#import <Foundation/Foundation.h>
#import "Swipe.h"

typedef void (^FrameHandler)(int fingers, Direction direction);
NSString *connectMouse(FrameHandler handler);
void disconnectMouse(void);
