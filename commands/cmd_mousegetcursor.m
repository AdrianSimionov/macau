#import "CommandRegistry.h"
#import "cmd_mousegetcursor.h"
#import "variables.h"
#import <AppKit/AppKit.h>

id handleMouseGetCursor(NSArray *args, VariableStore *store) {

    NSCursor *cursor = [NSCursor currentSystemCursor];

    NSInteger cursorId = 0;

    if (cursor) {

        if (cursor == [NSCursor arrowCursor]) {
            cursorId = 1;
        } else if (cursor == [NSCursor IBeamCursor]) {
            cursorId = 2;
        } else if (cursor == [NSCursor crosshairCursor]) {
            cursorId = 3;
        } else if (cursor == [NSCursor pointingHandCursor]) {
            cursorId = 4;
        } else if (cursor == [NSCursor openHandCursor]) {
            cursorId = 8;
        } else if (cursor == [NSCursor closedHandCursor]) {
            cursorId = 8;
        } else if (cursor == [NSCursor resizeUpDownCursor]) {
            cursorId = 9;
        } else if (cursor == [NSCursor resizeLeftRightCursor]) {
            cursorId = 10;
        } else if (cursor == [NSCursor disappearingItemCursor]) {
            cursorId = 17;
        }

    }

    return [NSString stringWithFormat:@"%ld", (long)cursorId];
}

void CmdRegister_MouseGetCursor(CommandRegistry *registry) {
    [registry registerCommand:@"MouseGetCursor" handler:^id(NSArray *args, VariableStore *store) {
        return handleMouseGetCursor(args, store);
    }];
}
