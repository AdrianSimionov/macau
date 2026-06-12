#import "CommandRegistry.h"
#import "cmd_mousemove.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>

id handleMouseMove(NSArray *args, VariableStore *store) {

    if ([args count] < 2) return nil;

    NSInteger x = [args[0] integerValue];
    NSInteger y = [args[1] integerValue];
    NSInteger speed = ([args count] >= 3) ? [args[2] integerValue] : 10;

    if (speed <= 0) {

        CGEventRef move = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved,
                                                    CGPointMake(x, y),
                                                    kCGMouseButtonLeft);
        CGEventPost(kCGHIDEventTap, move);
        CFRelease(move);
    } else {

        CGEventRef cursorEvent = CGEventCreate(NULL);
        CGPoint current = CGEventGetLocation(cursorEvent);
        CFRelease(cursorEvent);

        if (speed > 100) speed = 100;

        CGFloat dx = x - current.x;
        CGFloat dy = y - current.y;
        CGFloat distance = sqrt(dx * dx + dy * dy);
        NSInteger steps = (NSInteger)(distance / (101 - speed));
        if (steps < 1) steps = 1;
        if (steps > 100) steps = 100;

        for (NSInteger i = 1; i <= steps; i++) {
            CGFloat t = (CGFloat)i / (CGFloat)steps;
            CGFloat px = current.x + dx * t;
            CGFloat py = current.y + dy * t;

            CGEventRef move = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved,
                                                        CGPointMake(px, py),
                                                        kCGMouseButtonLeft);
            CGEventPost(kCGHIDEventTap, move);
            CFRelease(move);
            usleep(1000);
        }

        CGEventRef finalMove = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved,
                                                         CGPointMake(x, y),
                                                         kCGMouseButtonLeft);
        CGEventPost(kCGHIDEventTap, finalMove);
        CFRelease(finalMove);
    }

    return nil;
}

void CmdRegister_MouseMove(CommandRegistry *registry) {
    [registry registerCommand:@"MouseMove" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseMove(args, store);
    }];
}
