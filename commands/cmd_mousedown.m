#import "CommandRegistry.h"
#import "cmd_mousedown.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>

id handleMouseDown(NSArray *args, VariableStore *store) {
    NSString *button = ([args count] >= 1) ? [[args[0] description] lowercaseString] : @"left";

    CGEventRef cursorEvent = CGEventCreate(NULL);
    CGPoint pos = CGEventGetLocation(cursorEvent);
    CFRelease(cursorEvent);

    CGEventType downType;
    CGMouseButton cgButton;

    if ([button isEqualToString:@"right"]) {
        downType = kCGEventRightMouseDown;
        cgButton = kCGMouseButtonRight;
    } else if ([button isEqualToString:@"middle"]) {
        downType = kCGEventOtherMouseDown;
        cgButton = kCGMouseButtonCenter;
    } else {
        downType = kCGEventLeftMouseDown;
        cgButton = kCGMouseButtonLeft;
    }

    CGEventRef down = CGEventCreateMouseEvent(NULL, downType, pos, cgButton);
    CGEventPost(kCGHIDEventTap, down);
    CFRelease(down);

    return nil;
}

void CmdRegister_MouseDown(CommandRegistry *registry) {
    [registry registerCommand:@"MouseDown" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseDown(args, store);
    }];
}
