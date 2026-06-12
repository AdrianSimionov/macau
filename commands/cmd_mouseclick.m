#import "CommandRegistry.h"
#import "cmd_mouseclick.h"
#import "cmd_mousemove.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>

id handleMouseClick(NSArray *args, VariableStore *store) {

    NSString *button = @"left";
    NSInteger x, y;
    NSInteger clicks = 1;
    NSInteger speed = 10;
    NSUInteger argOffset = 0;

    if ([args count] == 0) return nil;

    NSString *first = [args[0] description];
    unichar c = [first characterAtIndex:0];
    if (!(c >= '0' && c <= '9') && c != '-') {

        button = [first lowercaseString];
        argOffset = 1;
    }

    if ([args count] < argOffset + 2) return nil;

    x = [args[argOffset] integerValue];
    y = [args[argOffset + 1] integerValue];
    if ([args count] > argOffset + 2) clicks = [args[argOffset + 2] integerValue];
    if ([args count] > argOffset + 3) speed = [args[argOffset + 3] integerValue];

    CGEventType downType, upType;
    CGMouseButton cgButton;

    if ([button isEqualToString:@"right"]) {
        downType = kCGEventRightMouseDown;
        upType = kCGEventRightMouseUp;
        cgButton = kCGMouseButtonRight;
    } else if ([button isEqualToString:@"middle"]) {
        downType = kCGEventOtherMouseDown;
        upType = kCGEventOtherMouseUp;
        cgButton = kCGMouseButtonCenter;
    } else {
        downType = kCGEventLeftMouseDown;
        upType = kCGEventLeftMouseUp;
        cgButton = kCGMouseButtonLeft;
    }

    if (speed > 0) {
        handleMouseMove(@[@(x), @(y), @(speed)], store);
    } else {
        CGEventRef move = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved,
                                                    CGPointMake(x, y), cgButton);
        CGEventPost(kCGHIDEventTap, move);
        CFRelease(move);
    }

    for (NSInteger i = 0; i < clicks; i++) {
        CGEventRef down = CGEventCreateMouseEvent(NULL, downType,
                                                    CGPointMake(x, y), cgButton);
        CGEventRef up = CGEventCreateMouseEvent(NULL, upType,
                                                  CGPointMake(x, y), cgButton);

        CGEventSetIntegerValueField(down, kCGMouseEventClickState, i + 1);
        CGEventSetIntegerValueField(up, kCGMouseEventClickState, i + 1);

        CGEventPost(kCGHIDEventTap, down);
        CGEventPost(kCGHIDEventTap, up);

        CFRelease(down);
        CFRelease(up);

        if (i < clicks - 1) usleep(50000);
    }

    return nil;
}

void CmdRegister_MouseClick(CommandRegistry *registry) {
    [registry registerCommand:@"MouseClick" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseClick(args, store);
    }];
}
