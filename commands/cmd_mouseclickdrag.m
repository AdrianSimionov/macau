#import "CommandRegistry.h"
#import "cmd_mouseclickdrag.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>

id handleMouseClickDrag(NSArray *args, VariableStore *store) {

    if ([args count] < 5) return nil;

    NSString *button = [[args[0] description] lowercaseString];
    NSInteger x1 = [args[1] integerValue];
    NSInteger y1 = [args[2] integerValue];
    NSInteger x2 = [args[3] integerValue];
    NSInteger y2 = [args[4] integerValue];
    NSInteger speed = ([args count] >= 6) ? [args[5] integerValue] : 10;

    CGEventType downType, upType, moveType;
    CGMouseButton cgButton;

    if ([button isEqualToString:@"right"]) {
        downType = kCGEventRightMouseDown;
        upType = kCGEventRightMouseUp;
        moveType = kCGEventRightMouseDragged;
        cgButton = kCGMouseButtonRight;
    } else if ([button isEqualToString:@"middle"]) {
        downType = kCGEventOtherMouseDown;
        upType = kCGEventOtherMouseUp;
        moveType = kCGEventOtherMouseDragged;
        cgButton = kCGMouseButtonCenter;
    } else {
        downType = kCGEventLeftMouseDown;
        upType = kCGEventLeftMouseUp;
        moveType = kCGEventLeftMouseDragged;
        cgButton = kCGMouseButtonLeft;
    }

    CGEventRef moveStart = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved,
                                                     CGPointMake(x1, y1), cgButton);
    CGEventPost(kCGHIDEventTap, moveStart);
    CFRelease(moveStart);
    usleep(10000);

    CGEventRef down = CGEventCreateMouseEvent(NULL, downType,
                                                CGPointMake(x1, y1), cgButton);
    CGEventPost(kCGHIDEventTap, down);
    CFRelease(down);
    usleep(10000);

    if (speed <= 0) {

        CGEventRef drag = CGEventCreateMouseEvent(NULL, moveType,
                                                    CGPointMake(x2, y2), cgButton);
        CGEventPost(kCGHIDEventTap, drag);
        CFRelease(drag);
    } else {

        if (speed > 100) speed = 100;
        CGFloat dx = x2 - x1;
        CGFloat dy = y2 - y1;
        CGFloat distance = sqrt(dx * dx + dy * dy);
        NSInteger steps = (NSInteger)(distance / (101 - speed));
        if (steps < 1) steps = 1;
        if (steps > 100) steps = 100;

        for (NSInteger i = 1; i <= steps; i++) {
            CGFloat t = (CGFloat)i / (CGFloat)steps;
            CGFloat px = x1 + dx * t;
            CGFloat py = y1 + dy * t;

            CGEventRef drag = CGEventCreateMouseEvent(NULL, moveType,
                                                        CGPointMake(px, py), cgButton);
            CGEventPost(kCGHIDEventTap, drag);
            CFRelease(drag);
            usleep(1000);
        }

        CGEventRef finalDrag = CGEventCreateMouseEvent(NULL, moveType,
                                                         CGPointMake(x2, y2), cgButton);
        CGEventPost(kCGHIDEventTap, finalDrag);
        CFRelease(finalDrag);
    }

    usleep(10000);

    CGEventRef up = CGEventCreateMouseEvent(NULL, upType,
                                              CGPointMake(x2, y2), cgButton);
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(up);

    return nil;
}

void CmdRegister_MouseClickDrag(CommandRegistry *registry) {
    [registry registerCommand:@"MouseClickDrag" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseClickDrag(args, store);
    }];
}
