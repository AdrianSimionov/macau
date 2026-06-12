#import "CommandRegistry.h"
#import "variables.h"
#import <unistd.h>

static id handleSleep(NSArray *args, VariableStore *store) {
    if ([args count] < 1) {
        fprintf(stderr, "Sleep: missing argument\n");
        return nil;
    }
    NSUInteger ms = (NSUInteger)[args[0] integerValue];
    usleep((useconds_t)(ms * 1000));
    return nil;
}

void CmdRegister_Sleep(CommandRegistry *registry) {
    [registry registerCommand:@"Sleep" handler:^id(NSArray *args, VariableStore *store) {
        return handleSleep(args, store);
    }];
}
