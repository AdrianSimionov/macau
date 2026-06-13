#import "CommandRegistry.h"
#import "variables.h"
#import <signal.h>
#import <sys/resource.h>
#import <errno.h>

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

static pid_t findPIDByName(NSString *name) {
    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:@"/usr/bin/pgrep"];
    [task setArguments:@[@"-x", name]];

    NSPipe *pipe = [NSPipe pipe];
    [task setStandardOutput:pipe];
    [task setStandardError:[NSPipe pipe]];

    @try {
        [task launch];
    } @catch (NSException *e) {
        return 0;
    }

    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    NSString *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    output = [output stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];

    if ([output length] == 0) return 0;

    NSArray *lines = [output componentsSeparatedByString:@"\n"];
    if ([lines count] == 0) return 0;
    return (pid_t)[lines[0] integerValue];
}

static id handleRun(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *program = resolveArg(args[0], store);
    NSString *workdir = nil;
    if ([args count] >= 2 && [args[1] length] > 0) {
        workdir = resolveArg(args[1], store);
    }

    NSTask *task = [[NSTask alloc] init];

    NSString *launchPath = program;
    NSArray *taskArgs = @[];

    NSArray *parts = [program componentsSeparatedByString:@" "];
    if ([parts count] > 1) {
        launchPath = parts[0];
        NSMutableArray *margs = [NSMutableArray array];
        for (NSUInteger i = 1; i < [parts count]; i++) {
            if ([parts[i] length] > 0) {
                [margs addObject:parts[i]];
            }
        }
        taskArgs = margs;
    }

    if (![launchPath hasPrefix:@"/"]) {

        if (workdir) {
            NSString *candidate = [workdir stringByAppendingPathComponent:launchPath];
            if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) {
                launchPath = candidate;
            }
        }
    }

    [task setLaunchPath:launchPath];
    [task setArguments:taskArgs];

    if (workdir) {
        [task setCurrentDirectoryPath:workdir];
    }

    NSPipe *outPipe = [NSPipe pipe];
    [task setStandardOutput:outPipe];
    [task setStandardError:[NSPipe pipe]];

    @try {
        [task launch];
    } @catch (NSException *e) {
        return @"0";
    }

    pid_t pid = [task processIdentifier];
    return [NSString stringWithFormat:@"%d", pid];
}

static id handleRunWait(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *program = resolveArg(args[0], store);
    NSString *workdir = nil;
    if ([args count] >= 2 && [args[1] length] > 0) {
        workdir = resolveArg(args[1], store);
    }

    NSTask *task = [[NSTask alloc] init];

    NSString *launchPath = program;
    NSArray *taskArgs = @[];

    NSArray *parts = [program componentsSeparatedByString:@" "];
    if ([parts count] > 1) {
        launchPath = parts[0];
        NSMutableArray *margs = [NSMutableArray array];
        for (NSUInteger i = 1; i < [parts count]; i++) {
            if ([parts[i] length] > 0) {
                [margs addObject:parts[i]];
            }
        }
        taskArgs = margs;
    }

    if (![launchPath hasPrefix:@"/"]) {
        if (workdir) {
            NSString *candidate = [workdir stringByAppendingPathComponent:launchPath];
            if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) {
                launchPath = candidate;
            }
        }
    }

    [task setLaunchPath:launchPath];
    [task setArguments:taskArgs];

    if (workdir) {
        [task setCurrentDirectoryPath:workdir];
    }

    NSPipe *outPipe = [NSPipe pipe];
    [task setStandardOutput:outPipe];
    [task setStandardError:[NSPipe pipe]];

    @try {
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *e) {
        return @"0";
    }

    int status = [task terminationStatus];
    return [NSString stringWithFormat:@"%d", status];
}

static id handleProcessClose(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *proc = resolveArg(args[0], store);
    pid_t pid = 0;

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isNumeric = YES;
    for (NSUInteger i = 0; i < [proc length]; i++) {
        if (![digits characterIsMember:[proc characterAtIndex:i]]) {
            isNumeric = NO;
            break;
        }
    }

    if (isNumeric && [proc length] > 0) {
        pid = (pid_t)[proc integerValue];
    } else {
        pid = findPIDByName(proc);
    }

    if (pid <= 0) return @"0";

    int result = kill(pid, SIGTERM);
    return (result == 0) ? @"1" : @"0";
}

static id handleProcessExists(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *proc = resolveArg(args[0], store);

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isNumeric = YES;
    for (NSUInteger i = 0; i < [proc length]; i++) {
        if (![digits characterIsMember:[proc characterAtIndex:i]]) {
            isNumeric = NO;
            break;
        }
    }

    if (isNumeric && [proc length] > 0) {
        pid_t pid = (pid_t)[proc integerValue];
        if (pid <= 0) return @"0";
        int result = kill(pid, 0);
        if (result == 0) return proc;

        if (errno == EPERM) return proc;
        return @"0";
    }

    pid_t pid = findPIDByName(proc);
    return (pid > 0) ? [NSString stringWithFormat:@"%d", pid] : @"0";
}

static id handleProcessList(NSArray *args, VariableStore *store) {
    NSString *filterName = nil;
    if ([args count] >= 1) {
        filterName = resolveArg(args[0], store);
        if ([filterName length] == 0) filterName = nil;
    }

    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:@"/bin/ps"];
    [task setArguments:@[@"-ax", @"-o", @"comm,pid"]];

    NSPipe *pipe = [NSPipe pipe];
    [task setStandardOutput:pipe];
    [task setStandardError:[NSPipe pipe]];

    @try {
        [task launch];
    } @catch (NSException *e) {
        return @[];
    }

    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    NSString *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSArray *lines = [output componentsSeparatedByString:@"\n"];

    NSMutableArray *result = [NSMutableArray array];
    NSInteger count = 0;

    for (NSUInteger i = 0; i < [lines count]; i++) {
        NSString *line = [lines[i] stringByTrimmingCharactersInSet:
                          [NSCharacterSet whitespaceCharacterSet]];
        if ([line length] == 0) continue;

        if (i == 0 && [line hasPrefix:@"COMM"]) continue;

        NSArray *fields = [line componentsSeparatedByCharactersInSet:
                          [NSCharacterSet whitespaceCharacterSet]];

        NSMutableArray *nonEmpty = [NSMutableArray array];
        for (NSString *f in fields) {
            if ([f length] > 0) [nonEmpty addObject:f];
        }

        if ([nonEmpty count] < 2) continue;

        NSString *comm = nonEmpty[0];
        NSString *pid  = nonEmpty[[nonEmpty count] - 1];

        if (filterName) {
            NSString *baseName = [comm lastPathComponent];
            if (![baseName isEqualToString:filterName]) continue;
        }

        count++;
        [result addObject:@[comm, pid]];
    }

    NSMutableArray *finalResult = [NSMutableArray array];
    [finalResult addObject:@[[NSString stringWithFormat:@"%ld", (long)count], @"0"]];
    for (NSArray *entry in result) {
        [finalResult addObject:entry];
    }

    return finalResult;
}

static id handleProcessWait(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *name = resolveArg(args[0], store);
    double timeoutSec = 0;
    if ([args count] >= 2) {
        timeoutSec = [resolveArg(args[1], store) doubleValue];
    }

    NSDate *start = [NSDate date];
    NSTimeInterval pollInterval = 0.25;

    while (1) {
        pid_t pid = findPIDByName(name);
        if (pid > 0) {
            return [NSString stringWithFormat:@"%d", pid];
        }

        if (timeoutSec > 0) {
            NSTimeInterval elapsed = -[start timeIntervalSinceNow];
            if (elapsed >= timeoutSec) {
                return @"0";
            }
        }

        [NSThread sleepForTimeInterval:pollInterval];
    }
}

static id handleProcessWaitClose(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *proc = resolveArg(args[0], store);
    double timeoutSec = 0;
    if ([args count] >= 2) {
        timeoutSec = [resolveArg(args[1], store) doubleValue];
    }

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isNumeric = YES;
    for (NSUInteger i = 0; i < [proc length]; i++) {
        if (![digits characterIsMember:[proc characterAtIndex:i]]) {
            isNumeric = NO;
            break;
        }
    }

    NSDate *start = [NSDate date];
    NSTimeInterval pollInterval = 0.25;

    while (1) {
        BOOL exists = NO;

        if (isNumeric && [proc length] > 0) {
            pid_t pid = (pid_t)[proc integerValue];
            if (pid > 0) {
                int kr = kill(pid, 0);
                exists = (kr == 0 || errno == EPERM);
            }
        } else {
            pid_t pid = findPIDByName(proc);
            exists = (pid > 0);
        }

        if (!exists) {
            return @"1";
        }

        if (timeoutSec > 0) {
            NSTimeInterval elapsed = -[start timeIntervalSinceNow];
            if (elapsed >= timeoutSec) {
                return @"0";
            }
        }

        [NSThread sleepForTimeInterval:pollInterval];
    }
}

static id handleProcessSetPriority(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";

    NSString *proc = resolveArg(args[0], store);
    NSInteger priority = [resolveArg(args[1], store) integerValue];

    pid_t pid = 0;

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isNumeric = YES;
    for (NSUInteger i = 0; i < [proc length]; i++) {
        if (![digits characterIsMember:[proc characterAtIndex:i]]) {
            isNumeric = NO;
            break;
        }
    }

    if (isNumeric && [proc length] > 0) {
        pid = (pid_t)[proc integerValue];
    } else {
        pid = findPIDByName(proc);
    }

    if (pid <= 0) return @"0";

    int niceValue;
    switch (priority) {
        case 0:  niceValue = 20;  break;
        case 1:  niceValue = 10;  break;
        case 2:  niceValue = 0;   break;
        case 3:  niceValue = -10; break;
        case 4:  niceValue = -20; break;
        default: return @"0";
    }

    int result = setpriority(PRIO_PROCESS, (id_t)pid, niceValue);
    return (result == 0) ? @"1" : @"0";
}

void CmdRegister_ProcessFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"Run" handler:^id(NSArray *args, VariableStore *store) {
        return handleRun(args, store);
    }];
    [registry registerCommand:@"RunWait" handler:^id(NSArray *args, VariableStore *store) {
        return handleRunWait(args, store);
    }];
    [registry registerCommand:@"ProcessClose" handler:^id(NSArray *args, VariableStore *store) {
        return handleProcessClose(args, store);
    }];
    [registry registerCommand:@"ProcessExists" handler:^id(NSArray *args, VariableStore *store) {
        return handleProcessExists(args, store);
    }];
    [registry registerCommand:@"ProcessList" handler:^id(NSArray *args, VariableStore *store) {
        return handleProcessList(args, store);
    }];
    [registry registerCommand:@"ProcessWait" handler:^id(NSArray *args, VariableStore *store) {
        return handleProcessWait(args, store);
    }];
    [registry registerCommand:@"ProcessWaitClose" handler:^id(NSArray *args, VariableStore *store) {
        return handleProcessWaitClose(args, store);
    }];
    [registry registerCommand:@"ProcessSetPriority" handler:^id(NSArray *args, VariableStore *store) {
        return handleProcessSetPriority(args, store);
    }];
}
