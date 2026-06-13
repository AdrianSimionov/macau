#import "CommandRegistry.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>

static id handleMouseGetPos(NSArray *args, VariableStore *store) {
    CGEventRef event = CGEventCreate(NULL);
    CGPoint cursor = CGEventGetLocation(event);
    CFRelease(event);
    return @[
        [NSString stringWithFormat:@"%d", (int)cursor.x],
        [NSString stringWithFormat:@"%d", (int)cursor.y]
    ];
}

void CmdRegister_MouseGetPos(CommandRegistry *registry) {
    [registry registerCommand:@"MouseGetPos" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseGetPos(args, store);
    }];
}
