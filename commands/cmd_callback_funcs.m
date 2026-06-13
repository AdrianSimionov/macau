#import "CommandRegistry.h"
#import "variables.h"
#import <dispatch/dispatch.h>

static NSMutableDictionary *s_hotkeyMap = nil;

static NSMutableDictionary *s_adlibTimers = nil;

static NSMutableArray *s_exitCallbacks = nil;

static CommandRegistry *s_registry = nil;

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

static void ensureInitialized(void) {
    if (!s_hotkeyMap) s_hotkeyMap = [NSMutableDictionary new];
    if (!s_adlibTimers) s_adlibTimers = [NSMutableDictionary new];
    if (!s_exitCallbacks) s_exitCallbacks = [NSMutableArray new];
}

static id handleHotKeySet(NSArray *args, VariableStore *store) {
    ensureInitialized();
    if ([args count] < 1) return @"0";

    NSString *key = resolveArg(args[0], store);
    if ([key length] == 0) return @"0";

    if ([args count] >= 2) {
        NSString *func = resolveArg(args[1], store);
        if ([func length] == 0) {

            [s_hotkeyMap removeObjectForKey:key];
        } else {

            s_hotkeyMap[key] = func;
        }
    } else {

        [s_hotkeyMap removeObjectForKey:key];
    }

    fprintf(stderr, "HotKeySet: '%s' registered (requires Accessibility permissions for actual interception)\n",
            [key UTF8String]);
    return @"1";
}

static id handleAdlibRegister(NSArray *args, VariableStore *store) {
    ensureInitialized();
    if ([args count] < 1) return @"0";

    NSString *func = resolveArg(args[0], store);
    if ([func length] == 0) return @"0";

    NSInteger intervalMs = 250;
    if ([args count] >= 2) {
        intervalMs = [resolveArg(args[1], store) integerValue];
    }
    if (intervalMs < 10) intervalMs = 10;

    dispatch_source_t existing = s_adlibTimers[func];
    if (existing) {
        dispatch_source_cancel(existing);
        [s_adlibTimers removeObjectForKey:func];
    }

    CommandRegistry *reg = s_registry;

    dispatch_source_t timer = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
        dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0));

    uint64_t intervalNanos = (uint64_t)intervalMs * NSEC_PER_MSEC;
    dispatch_source_set_timer(timer,
        dispatch_time(DISPATCH_TIME_NOW, intervalNanos),
        intervalNanos,
        (uint64_t)(intervalMs / 10) * NSEC_PER_MSEC);

    NSString *funcCopy = [func copy];

    dispatch_source_set_event_handler(timer, ^{
        if (reg) {

            VariableStore *cbStore = [VariableStore new];
            [reg executeCommand:funcCopy args:@[] store:cbStore];
        }
    });

    dispatch_resume(timer);
    s_adlibTimers[func] = timer;

    return @"1";
}

static id handleAdlibUnRegister(NSArray *args, VariableStore *store) {
    ensureInitialized();
    if ([args count] < 1) return @"0";

    NSString *func = resolveArg(args[0], store);
    if ([func length] == 0) return @"0";

    dispatch_source_t timer = s_adlibTimers[func];
    if (timer) {
        dispatch_source_cancel(timer);
        [s_adlibTimers removeObjectForKey:func];
        return @"1";
    }
    return @"0";
}

static id handleOnScriptExitRegister(NSArray *args, VariableStore *store) {
    ensureInitialized();
    if ([args count] < 1) return @"0";

    NSString *func = resolveArg(args[0], store);
    if ([func length] == 0) return @"0";

    if (![s_exitCallbacks containsObject:func]) {
        [s_exitCallbacks addObject:func];
    }
    return @"1";
}

static id handleOnScriptExitUnRegister(NSArray *args, VariableStore *store) {
    ensureInitialized();
    if ([args count] < 1) return @"0";

    NSString *func = resolveArg(args[0], store);
    if ([func length] == 0) return @"0";

    NSUInteger idx = [s_exitCallbacks indexOfObject:func];
    if (idx != NSNotFound) {
        [s_exitCallbacks removeObjectAtIndex:idx];
        return @"1";
    }
    return @"0";
}

void InvokeExitCallbacks(CommandRegistry *registry) {
    if (!s_exitCallbacks || [s_exitCallbacks count] == 0) return;

    VariableStore *exitStore = [VariableStore new];
    for (NSString *func in [s_exitCallbacks copy]) {
        [registry executeCommand:func args:@[] store:exitStore];
    }
}

void CancelAllAdlibTimers(void) {
    if (!s_adlibTimers) return;
    for (NSString *key in [s_adlibTimers allKeys]) {
        dispatch_source_t timer = s_adlibTimers[key];
        if (timer) dispatch_source_cancel(timer);
    }
    [s_adlibTimers removeAllObjects];
}

void CmdRegister_CallbackFuncs(CommandRegistry *registry) {

    s_registry = registry;

    [registry registerCommand:@"HotKeySet" handler:^id(NSArray *args, VariableStore *store) {
        return handleHotKeySet(args, store);
    }];
    [registry registerCommand:@"AdlibRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleAdlibRegister(args, store);
    }];
    [registry registerCommand:@"AdlibUnRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleAdlibUnRegister(args, store);
    }];
    [registry registerCommand:@"OnScriptExitRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleOnScriptExitRegister(args, store);
    }];
    [registry registerCommand:@"OnScriptExitRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleOnScriptExitRegister(args, store);
    }];
    [registry registerCommand:@"OnScriptExitUnRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleOnScriptExitUnRegister(args, store);
    }];
    [registry registerCommand:@"OnScriptExitUnRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleOnScriptExitUnRegister(args, store);
    }];
    [registry registerCommand:@"OnScriptExitUnRegister" handler:^id(NSArray *args, VariableStore *store) {
        return handleOnScriptExitUnRegister(args, store);
    }];
}
