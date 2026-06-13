#import "CommandRegistry.h"
#import "variables.h"
#import <AppKit/AppKit.h>
#import <sys/stat.h>
#import <sys/param.h>
#import <sys/mount.h>
#import <unistd.h>
#import <mach/mach.h>
#import <mach/mach_host.h>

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

static NSString *runCommand(NSString *launchPath, NSArray *arguments) {
    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:launchPath];
    [task setArguments:arguments];

    NSPipe *outPipe = [NSPipe pipe];
    [task setStandardOutput:outPipe];
    [task setStandardError:[NSPipe pipe]];

    @try {
        [task launch];
    } @catch (NSException *e) {
        return @"";
    }

    NSData *data = [[outPipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];

    NSString *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return [output stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static void runAppleScript(NSString *script) {
    NSAppleScript *appleScript = [[NSAppleScript alloc] initWithSource:script];
    NSDictionary *error = nil;
    [appleScript executeAndReturnError:&error];
}

static id handleShutdown(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSInteger code = [resolveArg(args[0], store) integerValue];

    BOOL force = (code & 8) != 0;
    NSInteger action = code & ~8;

    NSString *script = nil;
    switch (action) {
        case 0:
            if (force) {
                script = @"tell application \"System Events\" to log out";
            } else {
                script = @"tell application \"System Events\" to log out";
            }
            break;
        case 2:
            if (force) {
                script = @"tell application \"System Events\" to restart";
            } else {
                script = @"tell application \"System Events\" to restart";
            }
            break;
        case 4:
            if (force) {
                script = @"tell application \"System Events\" to shut down";
            } else {
                script = @"tell application \"System Events\" to shut down";
            }
            break;
        default:
            return @"0";
    }

    if (force) {

        if (action == 4) {
            script = @"tell application \"System Events\" to shut down with forcing";
        } else if (action == 2) {
            script = @"tell application \"System Events\" to restart with forcing";
        }

    }

    runAppleScript(script);
    return @"1";
}

static id handleDriveGetFileSystem(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *path = resolveArg(args[0], store);

    struct statfs buf;
    if (statfs([path UTF8String], &buf) != 0) {
        return @"";
    }

    return @(buf.f_fstypename);
}

static id handleDriveGetSerial(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *path = resolveArg(args[0], store);

    struct statfs buf;
    if (statfs([path UTF8String], &buf) != 0) {
        return @"";
    }

    NSString *device = @(buf.f_mntfromname);

    NSString *output = runCommand(@"/usr/sbin/diskutil", @[@"info", device]);
    if ([output length] == 0) return @"";

    NSArray *lines = [output componentsSeparatedByString:@"\n"];
    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]];

        if ([trimmed hasPrefix:@"Volume UUID:"]) {
            NSString *value = [trimmed substringFromIndex:[@"Volume UUID:" length]];
            value = [value stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceCharacterSet]];
            if ([value length] > 0 && ![value isEqualToString:@"n/a"]) {
                return value;
            }
        }

        if ([trimmed hasPrefix:@"Serial Number:"]) {
            NSString *value = [trimmed substringFromIndex:[@"Serial Number:" length]];
            value = [value stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceCharacterSet]];
            if ([value length] > 0 && ![value isEqualToString:@"n/a"]) {
                return value;
            }
        }
    }

    return @"";
}

static id handleDriveGetType(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *path = resolveArg(args[0], store);

    struct statfs buf;
    if (statfs([path UTF8String], &buf) != 0) {
        return @"";
    }

    NSString *fstype = @(buf.f_fstypename);
    if ([fstype isEqualToString:@"nfs"] ||
        [fstype isEqualToString:@"smbfs"] ||
        [fstype isEqualToString:@"afpfs"] ||
        [fstype isEqualToString:@"webdav"] ||
        [fstype isEqualToString:@"cifs"]) {
        return @"Network";
    }

    if ([fstype isEqualToString:@"udf"] || [fstype isEqualToString:@"cd9660"]) {
        return @"CDROM";
    }

    if ([fstype isEqualToString:@"tmpfs"] || [fstype isEqualToString:@"devfs"]) {
        return @"RAMDISK";
    }

    NSString *device = @(buf.f_mntfromname);

    if ([device rangeOfString:@"/dev/disk"].location != NSNotFound) {

        return @"Fixed";
    }

    return @"Fixed";
}

static id handleDriveStatus(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"INVALID";

    NSString *path = resolveArg(args[0], store);

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL exists = [fm fileExistsAtPath:path];

    if (exists) {
        return @"READY";
    }

    return @"NOTREADY";
}

static NSMutableDictionary *s_timerStore = nil;
static int s_nextTimerHandle = 1;

static void ensureTimerInit(void) {
    if (!s_timerStore) {
        s_timerStore = [NSMutableDictionary new];
    }
}

static id handleBeep(NSArray *args, VariableStore *store) {
    (void)args; (void)store;
    NSBeep();
    return @"";
}

static id handleSoundPlay(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *filename = resolveArg(args[0], store);
    NSInteger wait = 0;
    if ([args count] >= 2) {
        wait = [resolveArg(args[1], store) integerValue];
    }

    if ([filename hasPrefix:@"~/"]) {
        NSString *home = NSHomeDirectory();
        filename = [home stringByAppendingPathComponent:[filename substringFromIndex:2]];
    }

    NSSound *sound = [[NSSound alloc] initWithContentsOfFile:filename byReference:YES];
    if (!sound) return @"";

    [sound play];

    if (wait) {

        while ([sound isPlaying]) {
            [NSThread sleepForTimeInterval:0.05];
        }
    }

    return @"";
}

static id handleTimerInit(NSArray *args, VariableStore *store) {
    (void)args; (void)store;
    ensureTimerInit();

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    int handle = s_nextTimerHandle++;
    s_timerStore[@(handle)] = @(now);

    return [NSString stringWithFormat:@"%d", handle];
}

static id handleTimerDiff(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    ensureTimerInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    NSNumber *stored = s_timerStore[@((int)handle)];
    if (!stored) return @"0";

    CFAbsoluteTime startTime = [stored doubleValue];
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    double elapsedMs = (now - startTime) * 1000.0;

    return [NSString stringWithFormat:@"%.4f", elapsedMs];
}

static id handleEnvGet(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *varname = resolveArg(args[0], store);
    const char *val = getenv([varname UTF8String]);
    if (!val) return @"";

    return @(val);
}

static id handleEnvSet(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *varname = resolveArg(args[0], store);
    const char *value = "";
    if ([args count] >= 2) {
        value = [resolveArg(args[1], store) UTF8String];
    }

    setenv([varname UTF8String], value, 1);
    return @"1";
}

static id handleEnvUpdate(NSArray *args, VariableStore *store) {
    (void)args; (void)store;
    return @"1";
}

static id handlePing(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *host = resolveArg(args[0], store);
    NSInteger timeout = 4;
    if ([args count] >= 2) {
        timeout = [resolveArg(args[1], store) integerValue];
        if (timeout < 1) timeout = 1;
    }

    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:@"/sbin/ping"];
    [task setArguments:@[@"-c", @"1",
                         @"-W", [NSString stringWithFormat:@"%ld", (long)(timeout * 1000)],
                         host]];

    NSPipe *outPipe = [NSPipe pipe];
    NSPipe *errPipe = [NSPipe pipe];
    [task setStandardOutput:outPipe];
    [task setStandardError:errPipe];

    @try {
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *e) {
        return @"0";
    }

    int status = [task terminationStatus];
    if (status != 0) return @"0";

    NSData *data = [[outPipe fileHandleForReading] readDataToEndOfFile];
    NSString *output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];

    NSRange timeRange = [output rangeOfString:@"time="];
    if (timeRange.location == NSNotFound) return @"0";

    NSString *afterTime = [output substringFromIndex:timeRange.location + 5];
    NSRange msRange = [afterTime rangeOfString:@" ms"];
    if (msRange.location == NSNotFound) return @"0";

    NSString *timeStr = [afterTime substringToIndex:msRange.location];
    return timeStr;
}

static id handleMemGetStats(NSArray *args, VariableStore *store) {
    (void)args; (void)store;

    uint64_t totalBytes = [[NSProcessInfo processInfo] physicalMemory];
    double totalMB = (double)totalBytes / (1024.0 * 1024.0);

    mach_port_t host = mach_host_self();
    vm_size_t pageSize;
    host_page_size(host, &pageSize);

    vm_statistics64_data_t vmStats;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    kern_return_t kr = host_statistics64(host, HOST_VM_INFO64,
                                         (host_info64_t)&vmStats, &count);

    double freeMB = 0.0;
    if (kr == KERN_SUCCESS) {
        uint64_t freeBytes = ((uint64_t)vmStats.free_count +
                              (uint64_t)vmStats.inactive_count) * (uint64_t)pageSize;
        freeMB = (double)freeBytes / (1024.0 * 1024.0);
    }

    return @[
        [NSString stringWithFormat:@"%.0f", totalMB],
        [NSString stringWithFormat:@"%.0f", freeMB],
        @"0",
        @"0"
    ];
}

static id handleDriveGetDrive(NSArray *args, VariableStore *store) {
    (void)args; (void)store;

    NSArray<NSURL *> *volumes = [[NSFileManager defaultManager]
        mountedVolumeURLsIncludingResourceValuesForKeys:nil
                                                options:0];
    if (!volumes) return @[];

    NSMutableArray *result = [NSMutableArray array];
    for (NSURL *url in volumes) {
        [result addObject:[url path]];
    }

    return result;
}

static id handleDriveSpaceFree(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *path = resolveArg(args[0], store);
    NSDictionary *attrs = [[NSFileManager defaultManager]
        attributesOfFileSystemForPath:path error:nil];
    if (!attrs) return @"0";

    NSNumber *freeSize = attrs[NSFileSystemFreeSize];
    if (!freeSize) return @"0";

    double freeMB = [freeSize doubleValue] / (1024.0 * 1024.0);
    return [NSString stringWithFormat:@"%.0f", freeMB];
}

static id handleDriveSpaceTotal(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";

    NSString *path = resolveArg(args[0], store);
    NSDictionary *attrs = [[NSFileManager defaultManager]
        attributesOfFileSystemForPath:path error:nil];
    if (!attrs) return @"0";

    NSNumber *totalSize = attrs[NSFileSystemSize];
    if (!totalSize) return @"0";

    double totalMB = [totalSize doubleValue] / (1024.0 * 1024.0);
    return [NSString stringWithFormat:@"%.0f", totalMB];
}

static id handleDriveGetLabel(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *path = resolveArg(args[0], store);
    NSString *label = [[NSFileManager defaultManager] displayNameAtPath:path];
    return label ?: @"";
}

static id handleConsoleRead(NSArray *args, VariableStore *store) {
    (void)args; (void)store;

    NSData *data = [[NSFileHandle fileHandleWithStandardInput] availableData];
    if (!data || [data length] == 0) return @"";

    NSString *str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return str ?: @"";
}

static id handleConsoleWriteError(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return nil;

    NSString *arg = args[0];
    NSString *resolved = [store resolveVariable:arg];
    if (!resolved) resolved = @"";

    NSMutableString *output = [resolved mutableCopy];
    [output replaceOccurrencesOfString:@"\\n" withString:@"\n" options:0 range:NSMakeRange(0, [output length])];
    [output replaceOccurrencesOfString:@"\\r" withString:@"\r" options:0 range:NSMakeRange(0, [output length])];
    [output replaceOccurrencesOfString:@"\\t" withString:@"\t" options:0 range:NSMakeRange(0, [output length])];

    fprintf(stderr, "%s", [output UTF8String]);
    return nil;
}

void CmdRegister_MiscFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"Shutdown" handler:^id(NSArray *args, VariableStore *store) {
        return handleShutdown(args, store);
    }];
    [registry registerCommand:@"DriveGetFileSystem" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveGetFileSystem(args, store);
    }];
    [registry registerCommand:@"DriveGetSerial" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveGetSerial(args, store);
    }];
    [registry registerCommand:@"DriveGetType" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveGetType(args, store);
    }];
    [registry registerCommand:@"DriveStatus" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveStatus(args, store);
    }];
    [registry registerCommand:@"Beep" handler:^id(NSArray *args, VariableStore *store) {
        return handleBeep(args, store);
    }];
    [registry registerCommand:@"SoundPlay" handler:^id(NSArray *args, VariableStore *store) {
        return handleSoundPlay(args, store);
    }];
    [registry registerCommand:@"TimerInit" handler:^id(NSArray *args, VariableStore *store) {
        return handleTimerInit(args, store);
    }];
    [registry registerCommand:@"TimerDiff" handler:^id(NSArray *args, VariableStore *store) {
        return handleTimerDiff(args, store);
    }];
    [registry registerCommand:@"EnvGet" handler:^id(NSArray *args, VariableStore *store) {
        return handleEnvGet(args, store);
    }];
    [registry registerCommand:@"EnvSet" handler:^id(NSArray *args, VariableStore *store) {
        return handleEnvSet(args, store);
    }];
    [registry registerCommand:@"EnvUpdate" handler:^id(NSArray *args, VariableStore *store) {
        return handleEnvUpdate(args, store);
    }];
    [registry registerCommand:@"Ping" handler:^id(NSArray *args, VariableStore *store) {
        return handlePing(args, store);
    }];
    [registry registerCommand:@"MemGetStats" handler:^id(NSArray *args, VariableStore *store) {
        return handleMemGetStats(args, store);
    }];
    [registry registerCommand:@"DriveGetDrive" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveGetDrive(args, store);
    }];
    [registry registerCommand:@"DriveSpaceFree" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveSpaceFree(args, store);
    }];
    [registry registerCommand:@"DriveSpaceTotal" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveSpaceTotal(args, store);
    }];
    [registry registerCommand:@"DriveGetLabel" handler:^id(NSArray *args, VariableStore *store) {
        return handleDriveGetLabel(args, store);
    }];
    [registry registerCommand:@"ConsoleRead" handler:^id(NSArray *args, VariableStore *store) {
        return handleConsoleRead(args, store);
    }];
    [registry registerCommand:@"ConsoleWriteError" handler:^id(NSArray *args, VariableStore *store) {
        return handleConsoleWriteError(args, store);
    }];
}
