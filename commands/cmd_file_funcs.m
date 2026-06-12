#import "CommandRegistry.h"
#import "variables.h"
#import <sys/stat.h>
#import <sys/dirent.h>
#import <unistd.h>
#import <errno.h>
#import <dlfcn.h>

static NSMutableDictionary *s_fileHandles = nil;
static int s_nextFileHandle = 1;

static NSMutableDictionary *s_searchHandles = nil;
static int s_nextSearchHandle = 1;

static void ensureFileHandleInit(void) {
    if (!s_fileHandles) {
        s_fileHandles = [NSMutableDictionary new];
        s_searchHandles = [NSMutableDictionary new];
    }
}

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

static FILE *fileForHandle(NSInteger handle) {
    NSNumber *key = @(handle);
    NSValue *val = s_fileHandles[key];
    if (!val) return NULL;
    FILE *fp = NULL;
    [val getValue:&fp];
    return fp;
}

static NSString *expandPath(NSString *path) {
    if ([path hasPrefix:@"~/"]) {
        NSString *home = NSHomeDirectory();
        return [home stringByAppendingPathComponent:[path substringFromIndex:2]];
    }
    return path;
}

static BOOL ensureDirectoryForFile(NSString *filePath) {
    NSString *dir = [filePath stringByDeletingLastPathComponent];
    if ([dir length] == 0) return YES;
    NSFileManager *fm = [NSFileManager defaultManager];
    return [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
}

static id handleFileOpen(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"-1";
    ensureFileHandleInit();

    NSString *path = expandPath(resolveArg(args[0], store));
    NSInteger mode = 0;
    if ([args count] >= 2) {
        mode = [resolveArg(args[1], store) integerValue];
    }

    const char *cpath = [path UTF8String];
    const char *cmode;
    switch (mode) {
        case 1:  cmode = "a";  break;
        case 2:  cmode = "w";  break;
        default: cmode = "r";  break;
    }

    FILE *fp = fopen(cpath, cmode);
    if (!fp) return @"-1";

    int handle = s_nextFileHandle++;
    s_fileHandles[@(handle)] = [NSValue valueWithPointer:fp];
    return [NSString stringWithFormat:@"%d", handle];
}

static id handleFileClose(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    FILE *fp = fileForHandle(handle);
    if (!fp) return @"0";

    fclose(fp);
    [s_fileHandles removeObjectForKey:@(handle)];
    return @"1";
}

static id handleFileRead(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    ensureFileHandleInit();

    NSString *arg0 = resolveArg(args[0], store);
    NSInteger count = 0;
    if ([args count] >= 2) {
        count = [resolveArg(args[1], store) integerValue];
    }

    BOOL needClose = NO;
    FILE *fp = NULL;

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isHandle = YES;
    for (NSUInteger i = 0; i < [arg0 length]; i++) {
        if (![digits characterIsMember:[arg0 characterAtIndex:i]]) {
            isHandle = NO;
            break;
        }
    }

    if (isHandle && [arg0 length] > 0) {
        fp = fileForHandle([arg0 integerValue]);
    }

    if (!fp) {

        NSString *path = expandPath(arg0);
        fp = fopen([path UTF8String], "r");
        if (!fp) return @"";
        needClose = YES;
    }

    NSMutableString *result = [NSMutableString string];
    if (count > 0) {

        char buf[4096];
        NSInteger remaining = count;
        while (remaining > 0 && !feof(fp)) {
            size_t toRead = (remaining < 4096) ? (size_t)remaining : 4096;
            size_t nread = fread(buf, 1, toRead, fp);
            if (nread > 0) {
                [result appendString:[[NSString alloc] initWithBytes:buf length:nread encoding:NSUTF8StringEncoding]];
            }
            remaining -= (NSInteger)nread;
            if (nread < toRead) break;
        }
    } else {

        char buf[8192];
        while (!feof(fp)) {
            size_t nread = fread(buf, 1, sizeof(buf), fp);
            if (nread > 0) {
                [result appendString:[[NSString alloc] initWithBytes:buf length:nread encoding:NSUTF8StringEncoding]];
            }
        }
    }

    if (needClose) fclose(fp);
    return result;
}

static id handleFileReadLine(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    ensureFileHandleInit();

    NSString *arg0 = resolveArg(args[0], store);
    NSInteger lineNum = 0;

    if ([args count] >= 2) {
        lineNum = [resolveArg(args[1], store) integerValue];
    }

    BOOL needClose = NO;
    FILE *fp = NULL;

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isHandle = YES;
    for (NSUInteger i = 0; i < [arg0 length]; i++) {
        if (![digits characterIsMember:[arg0 characterAtIndex:i]]) {
            isHandle = NO;
            break;
        }
    }

    if (isHandle && [arg0 length] > 0) {
        fp = fileForHandle([arg0 integerValue]);
    }

    if (!fp) {
        NSString *path = expandPath(arg0);
        fp = fopen([path UTF8String], "r");
        if (!fp) return @"";
        needClose = YES;
    }

    if (lineNum > 0) {

        fseek(fp, 0, SEEK_SET);
        char buf[8192];
        NSInteger currentLine = 1;
        while (fgets(buf, sizeof(buf), fp)) {
            if (currentLine == lineNum) {

                NSString *line = @(buf);
                line = [line stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
                if (needClose) fclose(fp);
                return line;
            }
            currentLine++;
        }
        if (needClose) fclose(fp);
        return @"";
    }

    char buf[8192];
    if (fgets(buf, sizeof(buf), fp)) {
        NSString *line = @(buf);
        line = [line stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        if (needClose) fclose(fp);
        return line;
    }

    if (needClose) fclose(fp);
    return @"";
}

static id handleFileWrite(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    ensureFileHandleInit();

    NSString *arg0 = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);

    BOOL needClose = NO;
    FILE *fp = NULL;

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isHandle = YES;
    for (NSUInteger i = 0; i < [arg0 length]; i++) {
        if (![digits characterIsMember:[arg0 characterAtIndex:i]]) {
            isHandle = NO;
            break;
        }
    }

    if (isHandle && [arg0 length] > 0) {
        fp = fileForHandle([arg0 integerValue]);
    }

    if (!fp) {
        NSString *path = expandPath(arg0);
        ensureDirectoryForFile(path);
        fp = fopen([path UTF8String], "a");
        if (!fp) return @"0";
        needClose = YES;
    }

    const char *str = [text UTF8String];
    size_t written = fwrite(str, 1, strlen(str), fp);
    if (needClose) fclose(fp);
    return (written > 0) ? @"1" : @"0";
}

static id handleFileWriteLine(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    ensureFileHandleInit();

    NSString *arg0 = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);

    BOOL needClose = NO;
    FILE *fp = NULL;

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    BOOL isHandle = YES;
    for (NSUInteger i = 0; i < [arg0 length]; i++) {
        if (![digits characterIsMember:[arg0 characterAtIndex:i]]) {
            isHandle = NO;
            break;
        }
    }

    if (isHandle && [arg0 length] > 0) {
        fp = fileForHandle([arg0 integerValue]);
    }

    if (!fp) {
        NSString *path = expandPath(arg0);
        ensureDirectoryForFile(path);
        fp = fopen([path UTF8String], "a");
        if (!fp) return @"0";
        needClose = YES;
    }

    const char *str = [text UTF8String];
    size_t written = fwrite(str, 1, strlen(str), fp);
    fwrite("\n", 1, 1, fp);
    if (needClose) fclose(fp);
    return (written > 0) ? @"1" : @"0";
}

static id handleFileReadToArray(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @[];
    NSString *path = expandPath(resolveArg(args[0], store));

    FILE *fp = fopen([path UTF8String], "r");
    if (!fp) return @[];

    NSMutableArray *lines = [NSMutableArray array];
    char buf[8192];
    while (fgets(buf, sizeof(buf), fp)) {
        NSString *line = @(buf);
        line = [line stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        [lines addObject:line];
    }
    fclose(fp);
    return lines;
}

static id handleFileFlush(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    FILE *fp = fileForHandle(handle);
    if (!fp) return @"0";

    fflush(fp);
    return @"1";
}

static id handleFileGetPos(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    FILE *fp = fileForHandle(handle);
    if (!fp) return @"0";

    long pos = ftell(fp);
    return [NSString stringWithFormat:@"%ld", pos];
}

static id handleFileSetPos(NSArray *args, VariableStore *store) {
    if ([args count] < 3) return @"0";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    long offset = [resolveArg(args[1], store) integerValue];
    NSInteger origin = [resolveArg(args[2], store) integerValue];

    FILE *fp = fileForHandle(handle);
    if (!fp) return @"0";

    int whence;
    switch (origin) {
        case 0:  whence = SEEK_SET; break;
        case 1:  whence = SEEK_CUR; break;
        case 2:  whence = SEEK_END; break;
        default: whence = SEEK_SET; break;
    }

    int result = fseek(fp, offset, whence);
    return (result == 0) ? @"1" : @"0";
}

static id handleFileSetEnd(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    FILE *fp = fileForHandle(handle);
    if (!fp) return @"0";

    int fd = fileno(fp);
    long pos = ftell(fp);
    if (pos < 0) return @"0";

    int result = ftruncate(fd, (off_t)pos);
    return (result == 0) ? @"1" : @"0";
}

static id handleFileGetEncoding(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    FILE *fp = fileForHandle(handle);
    if (!fp) return @"";

    long savedPos = ftell(fp);
    fseek(fp, 0, SEEK_SET);

    unsigned char bom[4] = {0};
    size_t nread = fread(bom, 1, 4, fp);

    fseek(fp, savedPos, SEEK_SET);

    if (nread >= 3 && bom[0] == 0xEF && bom[1] == 0xBB && bom[2] == 0xBF) {
        return @"UTF-8 BOM";
    }
    if (nread >= 2 && bom[0] == 0xFF && bom[1] == 0xFE) {
        return @"UTF-16 LE";
    }
    if (nread >= 2 && bom[0] == 0xFE && bom[1] == 0xFF) {
        return @"UTF-16 BE";
    }
    if (nread >= 4 && bom[0] == 0xFF && bom[1] == 0xFE && bom[2] == 0x00 && bom[3] == 0x00) {
        return @"UTF-32 LE";
    }
    if (nread >= 4 && bom[0] == 0x00 && bom[1] == 0x00 && bom[2] == 0xFE && bom[3] == 0xFF) {
        return @"UTF-32 BE";
    }
    return @"UTF-8";
}

static id handleFileExists(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));
    BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:path];
    return exists ? @"1" : @"0";
}

static id handleFileDelete(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));
    NSError *error = nil;
    BOOL success = [[NSFileManager defaultManager] removeItemAtPath:path error:&error];
    return success ? @"1" : @"0";
}

static id handleFileCopy(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *src = expandPath(resolveArg(args[0], store));
    NSString *dest = expandPath(resolveArg(args[1], store));
    NSInteger flag = 0;
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    NSFileManager *fm = [NSFileManager defaultManager];

    if (flag & 8) {
        ensureDirectoryForFile(dest);
    }

    if ([fm fileExistsAtPath:dest]) {
        if (!(flag & 1)) return @"0";
        [fm removeItemAtPath:dest error:nil];
    }

    NSError *error = nil;
    BOOL success = [fm copyItemAtPath:src toPath:dest error:&error];
    return success ? @"1" : @"0";
}

static id handleFileMove(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *src = expandPath(resolveArg(args[0], store));
    NSString *dest = expandPath(resolveArg(args[1], store));
    NSInteger flag = 0;
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    NSFileManager *fm = [NSFileManager defaultManager];

    if (flag & 8) {
        ensureDirectoryForFile(dest);
    }

    if ([fm fileExistsAtPath:dest]) {
        if (!(flag & 1)) return @"0";
        [fm removeItemAtPath:dest error:nil];
    }

    NSError *error = nil;
    BOOL success = [fm moveItemAtPath:src toPath:dest error:&error];
    return success ? @"1" : @"0";
}

static id handleFileGetSize(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));

    struct stat st;
    if (stat([path UTF8String], &st) != 0) return @"0";
    return [NSString stringWithFormat:@"%lld", (long long)st.st_size];
}

static id handleFileGetTime(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *path = expandPath(resolveArg(args[0], store));
    NSInteger option = 0;
    NSInteger format = 0;
    if ([args count] >= 2) {
        option = [resolveArg(args[1], store) integerValue];
    }
    if ([args count] >= 3) {
        format = [resolveArg(args[2], store) integerValue];
    }

    struct stat st;
    if (stat([path UTF8String], &st) != 0) return @"";

    time_t t;
    switch (option) {
        case 1:  t = st.st_birthtime; break;
        case 2:  t = st.st_atime; break;
        default: t = st.st_mtime; break;
    }

    struct tm *tm_info = localtime(&t);
    char buf[64];

    if (format == 1) {
        strftime(buf, sizeof(buf), "%Y/%m/%d %H:%M:%S", tm_info);
    } else {
        strftime(buf, sizeof(buf), "%Y%m%d%H%M%S", tm_info);
    }

    return @(buf);
}

static id handleFileGetAttrib(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *path = expandPath(resolveArg(args[0], store));

    struct stat st;
    if (stat([path UTF8String], &st) != 0) return @"";

    NSMutableString *attrib = [NSMutableString string];

    if (!(st.st_mode & S_IWUSR)) [attrib appendString:@"R"];

    if (S_ISREG(st.st_mode)) [attrib appendString:@"A"];

    NSString *name = [path lastPathComponent];
    if ([name hasPrefix:@"."]) [attrib appendString:@"H"];

    if (S_ISREG(st.st_mode) && (st.st_mode & S_IWUSR)) [attrib appendString:@"N"];

    if (S_ISDIR(st.st_mode)) [attrib appendString:@"D"];

    if (st.st_mode & S_IXUSR) [attrib appendString:@"X"];

    if ([attrib length] == 0) [attrib appendString:@"N"];
    return attrib;
}

static id handleFileSetAttrib(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));
    NSString *attrib = resolveArg(args[1], store);

    struct stat st;
    if (stat([path UTF8String], &st) != 0) return @"0";

    mode_t mode = st.st_mode;
    NSUInteger len = [attrib length];
    NSUInteger i = 0;

    BOOL adding = YES;
    while (i < len) {
        unichar c = [attrib characterAtIndex:i];
        if (c == '+') {
            adding = YES;
            i++;
            continue;
        }
        if (c == '-') {
            adding = NO;
            i++;
            continue;
        }

        switch (c) {
            case 'R':
                if (adding) {
                    mode &= ~(S_IWUSR | S_IWGRP | S_IWOTH);
                } else {
                    mode |= S_IWUSR;
                }
                break;
            case 'H':

                break;
            case 'A':
            case 'N':

                break;
            case 'S':
            case 'D':
            case 'O':
            case 'T':
            case 'C':

                break;
            default:
                break;
        }
        i++;
    }

    int result = chmod([path UTF8String], mode);
    return (result == 0) ? @"1" : @"0";
}

static id handleFileRecycle(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));

    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *error = nil;
    BOOL success = [[NSFileManager defaultManager] trashItemAtURL:url resultingItemURL:nil error:&error];
    return success ? @"1" : @"0";
}

static id handleFileChangeDir(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));
    int result = chdir([path UTF8String]);
    return (result == 0) ? @"1" : @"0";
}

static id handleDirCreate(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));
    NSError *error = nil;
    BOOL success = [[NSFileManager defaultManager] createDirectoryAtPath:path
                                             withIntermediateDirectories:YES
                                                              attributes:nil
                                                                   error:&error];
    return success ? @"1" : @"0";
}

static id handleDirRemove(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));
    NSInteger recursive = 0;
    if ([args count] >= 2) {
        recursive = [resolveArg(args[1], store) integerValue];
    }

    NSFileManager *fm = [NSFileManager defaultManager];

    if (recursive) {
        NSError *error = nil;
        BOOL success = [fm removeItemAtPath:path error:&error];
        return success ? @"1" : @"0";
    }

    NSArray *contents = [fm contentsOfDirectoryAtPath:path error:nil];
    if ([contents count] > 0) return @"0";

    NSError *error = nil;
    BOOL success = [fm removeItemAtPath:path error:&error];
    return success ? @"1" : @"0";
}

static id handleDirCopy(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *src = expandPath(resolveArg(args[0], store));
    NSString *dest = expandPath(resolveArg(args[1], store));
    NSInteger flag = 0;
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    NSFileManager *fm = [NSFileManager defaultManager];

    if ([fm fileExistsAtPath:dest]) {
        if (!(flag & 1)) return @"0";
        [fm removeItemAtPath:dest error:nil];
    }

    NSError *error = nil;
    BOOL success = [fm copyItemAtPath:src toPath:dest error:&error];
    return success ? @"1" : @"0";
}

static id handleDirMove(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *src = expandPath(resolveArg(args[0], store));
    NSString *dest = expandPath(resolveArg(args[1], store));
    NSInteger flag = 0;
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    NSFileManager *fm = [NSFileManager defaultManager];

    if ([fm fileExistsAtPath:dest]) {
        if (!(flag & 1)) return @"0";
        [fm removeItemAtPath:dest error:nil];
    }

    NSError *error = nil;
    BOOL success = [fm moveItemAtPath:src toPath:dest error:&error];
    return success ? @"1" : @"0";
}

static id handleDirGetSize(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *path = expandPath(resolveArg(args[0], store));

    NSFileManager *fm = [NSFileManager defaultManager];
    NSDirectoryEnumerator *enumerator = [fm enumeratorAtPath:path];
    unsigned long long totalSize = 0;
    NSString *file;

    while ((file = [enumerator nextObject])) {
        NSString *fullPath = [path stringByAppendingPathComponent:file];
        NSDictionary *attrs = [fm attributesOfItemAtPath:fullPath error:nil];
        if (attrs) {
            totalSize += [attrs fileSize];
        }
    }

    return [NSString stringWithFormat:@"%llu", totalSize];
}

static id handleFileFindFirstFile(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"-1";
    ensureFileHandleInit();

    NSString *mask = resolveArg(args[0], store);

    NSString *dir = [mask stringByDeletingLastPathComponent];
    NSString *pattern = [mask lastPathComponent];

    if ([dir length] == 0) dir = @".";

    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *error = nil;
    NSArray *contents = [fm contentsOfDirectoryAtPath:dir error:&error];
    if (!contents) return @"-1";

    NSMutableString *regexStr = [NSMutableString string];
    [regexStr appendString:@"^"];
    NSUInteger len = [pattern length];
    for (NSUInteger i = 0; i < len; i++) {
        unichar c = [pattern characterAtIndex:i];
        if (c == '*') {
            [regexStr appendString:@".*"];
        } else if (c == '?') {
            [regexStr appendString:@"."];
        } else if (c == '.') {
            [regexStr appendString:@"\\."];
        } else {
            [regexStr appendFormat:@"%C", c];
        }
    }
    [regexStr appendString:@"$"];

    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:regexStr
                                                                           options:NSRegularExpressionCaseInsensitive
                                                                             error:&error];

    NSMutableArray *matched = [NSMutableArray array];
    for (NSString *entry in contents) {
        if (regex) {
            NSTextCheckingResult *match = [regex firstMatchInString:entry options:0
                                                              range:NSMakeRange(0, [entry length])];
            if (match) {
                [matched addObject:entry];
            }
        } else {

            if ([entry caseInsensitiveCompare:pattern] == NSOrderedSame) {
                [matched addObject:entry];
            }
        }
    }

    if ([matched count] == 0) return @"-1";

    int handle = s_nextSearchHandle++;
    s_searchHandles[@(handle)] = @{@"files": matched, @"index": @0, @"dir": dir};
    return [NSString stringWithFormat:@"%d", handle];
}

static id handleFileFindNextFile(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    ensureFileHandleInit();

    NSInteger handle = [resolveArg(args[0], store) integerValue];
    NSDictionary *search = s_searchHandles[@(handle)];
    if (!search) return @"";

    NSArray *files = search[@"files"];
    NSUInteger index = [search[@"index"] unsignedIntegerValue];

    if (index >= [files count]) {

        [s_searchHandles removeObjectForKey:@(handle)];
        return @"";
    }

    NSString *result = files[index];
    s_searchHandles[@(handle)] = @{@"files": files, @"index": @(index + 1), @"dir": search[@"dir"]};
    return result;
}

static id handleFileGetShortName(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    return resolveArg(args[0], store);
}

static id handleFileGetLongName(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *path = expandPath(resolveArg(args[0], store));

    char resolved[PATH_MAX];
    if (realpath([path UTF8String], resolved)) {
        return @(resolved);
    }
    return path;
}

static id handleFileGetVersion(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *path = expandPath(resolveArg(args[0], store));

    if ([path hasSuffix:@".app"] || [path rangeOfString:@".app/"].location != NSNotFound) {

        NSString *appPath = path;
        NSRange appRange = [path rangeOfString:@".app"];
        if (appRange.location != NSNotFound) {
            appPath = [path substringToIndex:appRange.location + 4];
        }

        NSBundle *bundle = [NSBundle bundleWithPath:appPath];
        if (bundle) {
            NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
            if (!version) {
                version = [bundle objectForInfoDictionaryKey:@"CFBundleVersion"];
            }
            if (version) return version;
        }
    }

    return @"";
}

static id handleFileInstall(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *src = expandPath(resolveArg(args[0], store));
    NSString *dest = expandPath(resolveArg(args[1], store));
    NSInteger flag = 0;
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    NSFileManager *fm = [NSFileManager defaultManager];

    if ([fm fileExistsAtPath:dest]) {
        if (!(flag & 1)) return @"0";
        [fm removeItemAtPath:dest error:nil];
    }

    ensureDirectoryForFile(dest);

    NSError *error = nil;
    BOOL success = [fm copyItemAtPath:src toPath:dest error:&error];
    return success ? @"1" : @"0";
}

void CmdRegister_FileFuncs(CommandRegistry *registry) {

    [registry registerCommand:@"FileOpen" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileOpen(args, store);
    }];
    [registry registerCommand:@"FileClose" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileClose(args, store);
    }];
    [registry registerCommand:@"FileRead" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileRead(args, store);
    }];
    [registry registerCommand:@"FileReadLine" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileReadLine(args, store);
    }];
    [registry registerCommand:@"FileWrite" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileWrite(args, store);
    }];
    [registry registerCommand:@"FileWriteLine" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileWriteLine(args, store);
    }];
    [registry registerCommand:@"FileReadToArray" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileReadToArray(args, store);
    }];
    [registry registerCommand:@"FileFlush" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileFlush(args, store);
    }];
    [registry registerCommand:@"FileGetPos" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetPos(args, store);
    }];
    [registry registerCommand:@"FileSetPos" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileSetPos(args, store);
    }];
    [registry registerCommand:@"FileSetEnd" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileSetEnd(args, store);
    }];
    [registry registerCommand:@"FileGetEncoding" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetEncoding(args, store);
    }];

    [registry registerCommand:@"FileExists" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileExists(args, store);
    }];
    [registry registerCommand:@"FileDelete" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileDelete(args, store);
    }];
    [registry registerCommand:@"FileCopy" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileCopy(args, store);
    }];
    [registry registerCommand:@"FileMove" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileMove(args, store);
    }];
    [registry registerCommand:@"FileGetSize" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetSize(args, store);
    }];
    [registry registerCommand:@"FileGetTime" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetTime(args, store);
    }];
    [registry registerCommand:@"FileGetAttrib" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetAttrib(args, store);
    }];
    [registry registerCommand:@"FileSetAttrib" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileSetAttrib(args, store);
    }];
    [registry registerCommand:@"FileRecycle" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileRecycle(args, store);
    }];
    [registry registerCommand:@"FileChangeDir" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileChangeDir(args, store);
    }];

    [registry registerCommand:@"DirCreate" handler:^id(NSArray *args, VariableStore *store) {
        return handleDirCreate(args, store);
    }];
    [registry registerCommand:@"DirRemove" handler:^id(NSArray *args, VariableStore *store) {
        return handleDirRemove(args, store);
    }];
    [registry registerCommand:@"DirCopy" handler:^id(NSArray *args, VariableStore *store) {
        return handleDirCopy(args, store);
    }];
    [registry registerCommand:@"DirMove" handler:^id(NSArray *args, VariableStore *store) {
        return handleDirMove(args, store);
    }];
    [registry registerCommand:@"DirGetSize" handler:^id(NSArray *args, VariableStore *store) {
        return handleDirGetSize(args, store);
    }];

    [registry registerCommand:@"FileFindFirstFile" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileFindFirstFile(args, store);
    }];
    [registry registerCommand:@"FileFindNextFile" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileFindNextFile(args, store);
    }];

    [registry registerCommand:@"FileGetShortName" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetShortName(args, store);
    }];
    [registry registerCommand:@"FileGetLongName" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetLongName(args, store);
    }];
    [registry registerCommand:@"FileGetVersion" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileGetVersion(args, store);
    }];
    [registry registerCommand:@"FileInstall" handler:^id(NSArray *args, VariableStore *store) {
        return handleFileInstall(args, store);
    }];
}
