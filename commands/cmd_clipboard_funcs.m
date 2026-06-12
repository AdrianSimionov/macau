#import "CommandRegistry.h"
#import "variables.h"
#import <AppKit/AppKit.h>

static NSString *resolveArg(NSString *arg, VariableStore *store) {
    if (!arg) return @"";

    if ([arg length] >= 2 &&
        [arg characterAtIndex:0] == '"' &&
        [arg characterAtIndex:[arg length] - 1] == '"') {
        arg = [arg substringWithRange:NSMakeRange(1, [arg length] - 2)];
    }

    if ([arg hasPrefix:@"$"] && [arg length] > 1) {
        unichar second = [arg characterAtIndex:1];
        if ((second >= 'a' && second <= 'z') ||
            (second >= 'A' && second <= 'Z') ||
            second == '_') {
            NSString *resolved = [store resolveVariable:arg];
            if (resolved) return resolved;
            return @"0";
        }
    }

    if ([arg hasPrefix:@"@"]) {
        NSString *resolved = [store resolveVariable:arg];
        if (resolved) return resolved;
        return @"0";
    }

    return arg;
}

static id handleClipGet(NSArray *args, VariableStore *store) {
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSString *text = [pb stringForType:NSPasteboardTypeString];
    if (text) return text;
    return @"";
}

static id handleClipPut(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *text = resolveArg(args[0], store);

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    BOOL ok = [pb writeObjects:@[text]];
    return ok ? @"1" : @"0";
}

void CmdRegister_ClipboardFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"ClipGet" handler:^id(NSArray *args, VariableStore *store) {
        return handleClipGet(args, store);
    }];
    [registry registerCommand:@"ClipPut" handler:^id(NSArray *args, VariableStore *store) {
        return handleClipPut(args, store);
    }];
}
