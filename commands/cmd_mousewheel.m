#import "CommandRegistry.h"
#import "cmd_mousewheel.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>

id handleMouseWheel(NSArray *args, VariableStore *store) {

    if ([args count] < 1) return nil;

    NSString *direction = [[args[0] description] lowercaseString];
    NSInteger clicks = ([args count] >= 2) ? [args[1] integerValue] : 1;

    NSInteger deltaY;
    if ([direction isEqualToString:@"up"]) {
        deltaY = clicks * 10;
    } else if ([direction isEqualToString:@"down"]) {
        deltaY = -(clicks * 10);
    } else {
        return nil;
    }

    CGEventRef scroll = CGEventCreateScrollWheelEvent(
        NULL,
        kCGScrollEventUnitLine,
        1,
        (int32_t)deltaY
    );

    if (scroll) {
        CGEventPost(kCGHIDEventTap, scroll);
        CFRelease(scroll);
    }

    return nil;
}

void CmdRegister_MouseWheel(CommandRegistry *registry) {
    [registry registerCommand:@"MouseWheel" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseWheel(args, store);
    }];
}
