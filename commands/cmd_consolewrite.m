#import "CommandRegistry.h"
#import "variables.h"

static id handleConsoleWrite(NSArray *args, VariableStore *store) {
    if ([args count] < 1) {
        return nil;
    }
    NSString *arg = args[0];
    NSString *resolved = [store resolveVariable:arg];
    if (!resolved) resolved = @"";

    NSMutableString *output = [resolved mutableCopy];
    [output replaceOccurrencesOfString:@"\\n" withString:@"\n" options:0 range:NSMakeRange(0, [output length])];
    [output replaceOccurrencesOfString:@"\\r" withString:@"\r" options:0 range:NSMakeRange(0, [output length])];
    [output replaceOccurrencesOfString:@"\\t" withString:@"\t" options:0 range:NSMakeRange(0, [output length])];

    printf("%s", [output UTF8String]);
    return nil;
}

void CmdRegister_ConsoleWrite(CommandRegistry *registry) {
    [registry registerCommand:@"ConsoleWrite" handler:^id(NSArray *args, VariableStore *store) {
        return handleConsoleWrite(args, store);
    }];
}
