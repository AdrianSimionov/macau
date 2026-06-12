#import "CommandRegistry.h"
#import "cmd_mouseup.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>

id handleMouseUp(NSArray *args, VariableStore *store) {
    NSString *button = ([args count] >= 1) ? [[args[0] description] lowercaseString] : @"left";

    CGEventRef cursorEvent = CGEventCreate(NULL);
    CGPoint pos = CGEventGetLocation(cursorEvent);
    CFRelease(cursorEvent);

    CGEventType upType;
    CGMouseButton cgButton;

    if ([button isEqualToString:@"right"]) {
        upType = kCGEventRightMouseUp;
        cgButton = kCGMouseButtonRight;
    } else if ([button isEqualToString:@"middle"]) {
        upType = kCGEventOtherMouseUp;
        cgButton = kCGMouseButtonCenter;
    } else {
        upType = kCGEventLeftMouseUp;
        cgButton = kCGMouseButtonLeft;
    }

    CGEventRef up = CGEventCreateMouseEvent(NULL, upType, pos, cgButton);
    CGEventPost(kCGHIDEventTap, up);
    CFRelease(up);

    return nil;
}

void CmdRegister_MouseUp(CommandRegistry *registry) {
    [registry registerCommand:@"MouseUp" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseUp(args, store);
    }];
}
