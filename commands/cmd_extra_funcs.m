#import "CommandRegistry.h"
#import "variables.h"
#import <AppKit/AppKit.h>

static NSString *stripArgQuotes(NSString *s) {
    if ([s length] >= 2 &&
        [s characterAtIndex:0] == '"' &&
        [s characterAtIndex:[s length] - 1] == '"') {
        return [s substringWithRange:NSMakeRange(1, [s length] - 2)];
    }
    return s;
}

static NSString *resolveArg(NSString *arg, VariableStore *store) {
    if (!arg) return @"";
    NSString *s = stripArgQuotes(arg);
    if ([s hasPrefix:@"$"] && [s length] > 1) {
        NSString *varName = [s substringFromIndex:1];
        id val = [store valueForName:varName];
        if ([val isKindOfClass:[NSString class]]) return val;
        if ([val isKindOfClass:[NSArray class]] && [(NSArray *)val count] > 0) {
            id first = ((NSArray *)val)[0];
            if ([first isKindOfClass:[NSString class]]) return first;
        }
        return @"0";
    }
    return s;
}

void CmdRegister_ExtraFuncs(CommandRegistry *registry) {

    [registry registerCommand:@"MsgBox" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 3) return @"0";
        NSString *title = resolveArg(args[1], store);
        NSString *text = resolveArg(args[2], store);
        NSString *timeout = ([args count] >= 4) ? resolveArg(args[3], store) : @"0";
        NSInteger flag = [resolveArg(args[0], store) integerValue];

        __block NSInteger result = 1;
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSAlert *alert = [[NSAlert alloc] init];
            [alert setMessageText:title];
            [alert setInformativeText:text];
            [alert setAlertStyle:NSAlertStyleInformational];

            if (flag == 1 || flag == 3) {
                [alert addButtonWithTitle:@"OK"];
                [alert addButtonWithTitle:@"Cancel"];
            } else if (flag == 4) {
                [alert addButtonWithTitle:@"Yes"];
                [alert addButtonWithTitle:@"No"];
            } else if (flag == 5) {
                [alert addButtonWithTitle:@"Retry"];
                [alert addButtonWithTitle:@"Cancel"];
            } else {
                [alert addButtonWithTitle:@"OK"];
            }

            if ([timeout integerValue] > 0) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, [timeout integerValue] * NSEC_PER_SEC),
                    dispatch_get_main_queue(), ^{
                    [NSApp abortModal];
                });
            }

            NSModalResponse resp = [alert runModal];
            if (resp == NSAlertFirstButtonReturn) {
                if (flag == 4) result = 6;      // Yes
                else if (flag == 5) result = 4;  // Retry
                else result = 1;                 // OK
            } else if (resp == NSAlertSecondButtonReturn) {
                if (flag == 4) result = 7;       // No
                else result = 2;                 // Cancel
            } else {
                result = -1;                     // timeout
            }
        });
        return [NSString stringWithFormat:@"%ld", (long)result];
    }];

    [registry registerCommand:@"InputBox" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"";
        NSString *title = resolveArg(args[0], store);
        NSString *prompt = resolveArg(args[1], store);
        NSString *defaultVal = ([args count] >= 3) ? resolveArg(args[2], store) : @"";
        NSString *passwordChar = ([args count] >= 4) ? resolveArg(args[3], store) : @"";

        __block NSString *result = @"";
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSAlert *alert = [[NSAlert alloc] init];
            [alert setMessageText:title];
            [alert setInformativeText:prompt];
            [alert addButtonWithTitle:@"OK"];
            [alert addButtonWithTitle:@"Cancel"];

            NSTextField *input;
            if ([passwordChar length] > 0) {
                input = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(0, 0, 300, 24)];
            } else {
                input = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 300, 24)];
            }
            [input setStringValue:defaultVal];
            [alert setAccessoryView:input];

            NSModalResponse resp = [alert runModal];
            if (resp == NSAlertFirstButtonReturn) {
                result = [input stringValue];
            }
        });
        return result;
    }];

    [registry registerCommand:@"ShellExecute" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *filename = resolveArg(args[0], store);
        NSString *params = ([args count] >= 2) ? resolveArg(args[1], store) : @"";
        NSString *workdir = ([args count] >= 3) ? resolveArg(args[2], store) : @"";

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/open"];
        NSMutableArray *taskArgs = [NSMutableArray arrayWithObject:filename];
        if ([params length] > 0) {
            [taskArgs addObject:@"--args"];
            [taskArgs addObjectsFromArray:[params componentsSeparatedByString:@" "]];
        }
        [task setArguments:taskArgs];
        if ([workdir length] > 0) {
            [task setCurrentDirectoryPath:workdir];
        }
        @try {
            [task launch];
        } @catch (NSException *e) {
            return @"0";
        }
        return @"1";
    }];

    [registry registerCommand:@"ShellExecuteWait" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *filename = resolveArg(args[0], store);
        NSString *params = ([args count] >= 2) ? resolveArg(args[1], store) : @"";
        NSString *workdir = ([args count] >= 3) ? resolveArg(args[2], store) : @"";

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/open"];
        NSMutableArray *taskArgs = [NSMutableArray arrayWithObject:filename];
        if ([params length] > 0) {
            [taskArgs addObject:@"--args"];
            [taskArgs addObjectsFromArray:[params componentsSeparatedByString:@" "]];
        }
        [task setArguments:taskArgs];
        if ([workdir length] > 0) {
            [task setCurrentDirectoryPath:workdir];
        }
        @try {
            [task launch];
            [task waitUntilExit];
        } @catch (NSException *e) {
            return @"0";
        }
        return [NSString stringWithFormat:@"%d", [task terminationStatus]];
    }];

    [registry registerCommand:@"IsAdmin" handler:^id(NSArray *args, VariableStore *store) {
        return (geteuid() == 0) ? @"1" : @"0";
    }];

    [registry registerCommand:@"IsBinary" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *arg = args[0];
        if ([arg hasPrefix:@"$"] && [arg length] > 1) {
            id val = [store valueForName:[arg substringFromIndex:1]];
            if ([val isKindOfClass:[NSData class]]) return @"1";
        }
        if ([arg hasPrefix:@"0x"] || [arg hasPrefix:@"0X"]) return @"1";
        return @"0";
    }];

    [registry registerCommand:@"IsMap" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *arg = args[0];
        if ([arg hasPrefix:@"$"] && [arg length] > 1) {
            NSString *name = [arg substringFromIndex:1];
            return [store isMapForName:name] ? @"1" : @"0";
        }
        return @"0";
    }];

    [registry registerCommand:@"IsKeyword" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *arg = stripArgQuotes(args[0]);
        if ([arg caseInsensitiveCompare:@"default"] == NSOrderedSame) return @"1";
        if ([arg caseInsensitiveCompare:@"null"] == NSOrderedSame) return @"1";
        if ([arg caseInsensitiveCompare:@"true"] == NSOrderedSame) return @"1";
        if ([arg caseInsensitiveCompare:@"false"] == NSOrderedSame) return @"1";
        return @"0";
    }];

    [registry registerCommand:@"MapAppend" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 3) return @"0";
        NSString *mapName = stripArgQuotes(args[0]);
        if ([mapName hasPrefix:@"$"]) mapName = [mapName substringFromIndex:1];
        NSString *key = resolveArg(args[1], store);
        NSString *value = resolveArg(args[2], store);
        [store setMapValue:value forKeyPath:key inMap:mapName];
        return @"1";
    }];

    [registry registerCommand:@"MapExists" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0";
        NSString *mapName = stripArgQuotes(args[0]);
        if ([mapName hasPrefix:@"$"]) mapName = [mapName substringFromIndex:1];
        NSString *key = resolveArg(args[1], store);
        id val = [store mapValueForKeyPath:key inMap:mapName];
        return (val != nil) ? @"1" : @"0";
    }];

    [registry registerCommand:@"MapKeys" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @[];
        NSString *mapName = stripArgQuotes(args[0]);
        if ([mapName hasPrefix:@"$"]) mapName = [mapName substringFromIndex:1];
        id val = [store valueForName:mapName];
        if ([val isKindOfClass:[NSDictionary class]]) {
            NSArray *keys = [(NSDictionary *)val allKeys];
            return keys;
        }
        return @[];
    }];

    [registry registerCommand:@"MapRemove" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0";
        NSString *mapName = stripArgQuotes(args[0]);
        if ([mapName hasPrefix:@"$"]) mapName = [mapName substringFromIndex:1];
        NSString *key = resolveArg(args[1], store);
        id val = [store valueForName:mapName];
        if ([val isKindOfClass:[NSMutableDictionary class]]) {
            [(NSMutableDictionary *)val removeObjectForKey:key];
            return @"1";
        }
        return @"0";
    }];

    [registry registerCommand:@"FuncName" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"";
        return resolveArg(args[0], store);
    }];

    [registry registerCommand:@"ToolTip" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *text = resolveArg(args[0], store);

        fprintf(stderr, "[ToolTip] %s\n", [text UTF8String]);
        return @"0";
    }];

    [registry registerCommand:@"MB_OK" handler:^id(NSArray *args, VariableStore *store) { return @"0"; }];
    [registry registerCommand:@"MB_OKCANCEL" handler:^id(NSArray *args, VariableStore *store) { return @"1"; }];
    [registry registerCommand:@"MB_YESNO" handler:^id(NSArray *args, VariableStore *store) { return @"4"; }];
    [registry registerCommand:@"MB_YESNOCANCEL" handler:^id(NSArray *args, VariableStore *store) { return @"3"; }];

    [registry registerCommand:@"IniRead" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 4) return @"";
        NSString *filename = resolveArg(args[0], store);
        NSString *section = resolveArg(args[1], store);
        NSString *key = resolveArg(args[2], store);
        NSString *defaultVal = resolveArg(args[3], store);

        NSError *err = nil;
        NSString *contents = [NSString stringWithContentsOfFile:filename encoding:NSUTF8StringEncoding error:&err];
        if (!contents) return defaultVal;

        BOOL inSection = NO;
        NSString *targetSection = [NSString stringWithFormat:@"[%@]", section];
        for (NSString *line in [contents componentsSeparatedByString:@"\n"]) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([trimmed caseInsensitiveCompare:targetSection] == NSOrderedSame) {
                inSection = YES;
                continue;
            }
            if (inSection && [trimmed hasPrefix:@"["]) break;
            if (inSection && [trimmed rangeOfString:@"="].location != NSNotFound) {
                NSArray *parts = [trimmed componentsSeparatedByString:@"="];
                NSString *k = [parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if ([k caseInsensitiveCompare:key] == NSOrderedSame) {
                    NSMutableArray *valueParts = [NSMutableArray arrayWithArray:parts];
                    [valueParts removeObjectAtIndex:0];
                    return [valueParts componentsJoinedByString:@"="];
                }
            }
        }
        return defaultVal;
    }];

    [registry registerCommand:@"IniWrite" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 4) return @"0";
        NSString *filename = resolveArg(args[0], store);
        NSString *section = resolveArg(args[1], store);
        NSString *key = resolveArg(args[2], store);
        NSString *value = resolveArg(args[3], store);

        NSMutableString *contents;
        NSError *err = nil;
        NSString *existing = [NSString stringWithContentsOfFile:filename encoding:NSUTF8StringEncoding error:&err];
        if (existing) {
            contents = [existing mutableCopy];
        } else {
            contents = [NSMutableString string];
        }

        NSString *targetSection = [NSString stringWithFormat:@"[%@]", section];
        if ([contents rangeOfString:targetSection options:NSCaseInsensitiveSearch].location == NSNotFound) {
            [contents appendFormat:@"\n%@\n%@=%@\n", targetSection, key, value];
        } else {

            NSMutableArray *lines = [NSMutableArray arrayWithArray:[contents componentsSeparatedByString:@"\n"]];
            BOOL inSection = NO;
            BOOL found = NO;
            NSUInteger insertIdx = [lines count];
            for (NSUInteger i = 0; i < [lines count]; i++) {
                NSString *trimmed = [lines[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if ([trimmed caseInsensitiveCompare:targetSection] == NSOrderedSame) {
                    inSection = YES;
                    continue;
                }
                if (inSection && [trimmed hasPrefix:@"["]) {
                    insertIdx = i;
                    break;
                }
                if (inSection) {
                    NSArray *parts = [trimmed componentsSeparatedByString:@"="];
                    NSString *k = [parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    if ([k caseInsensitiveCompare:key] == NSOrderedSame) {
                        lines[i] = [NSString stringWithFormat:@"%@=%@", key, value];
                        found = YES;
                        break;
                    }
                    insertIdx = i + 1;
                }
            }
            if (!found) {
                [lines insertObject:[NSString stringWithFormat:@"%@=%@", key, value] atIndex:insertIdx];
            }
            contents = [NSMutableString stringWithString:[lines componentsJoinedByString:@"\n"]];
        }

        [contents writeToFile:filename atomically:YES encoding:NSUTF8StringEncoding error:&err];
        return err ? @"0" : @"1";
    }];

    [registry registerCommand:@"IniDelete" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0";
        NSString *filename = resolveArg(args[0], store);
        NSString *section = resolveArg(args[1], store);
        NSString *key = ([args count] >= 3) ? resolveArg(args[2], store) : nil;

        NSError *err = nil;
        NSString *contents = [NSString stringWithContentsOfFile:filename encoding:NSUTF8StringEncoding error:&err];
        if (!contents) return @"0";

        NSMutableArray *lines = [NSMutableArray arrayWithArray:[contents componentsSeparatedByString:@"\n"]];
        NSString *targetSection = [NSString stringWithFormat:@"[%@]", section];
        BOOL inSection = NO;
        NSMutableIndexSet *removeLines = [NSMutableIndexSet indexSet];

        for (NSUInteger i = 0; i < [lines count]; i++) {
            NSString *trimmed = [lines[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([trimmed caseInsensitiveCompare:targetSection] == NSOrderedSame) {
                inSection = YES;
                if (!key) [removeLines addIndex:i];
                continue;
            }
            if (inSection && [trimmed hasPrefix:@"["]) {
                inSection = NO;
                continue;
            }
            if (inSection) {
                if (!key) {
                    [removeLines addIndex:i];
                } else {
                    NSArray *parts = [trimmed componentsSeparatedByString:@"="];
                    NSString *k = [parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    if ([k caseInsensitiveCompare:key] == NSOrderedSame) {
                        [removeLines addIndex:i];
                    }
                }
            }
        }

        [lines removeObjectsAtIndexes:removeLines];
        NSMutableString *result = [NSMutableString stringWithString:[lines componentsJoinedByString:@"\n"]];
        [result writeToFile:filename atomically:YES encoding:NSUTF8StringEncoding error:&err];
        return err ? @"0" : @"1";
    }];

    [registry registerCommand:@"IniReadSection" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @[];
        NSString *filename = resolveArg(args[0], store);
        NSString *section = resolveArg(args[1], store);

        NSError *err = nil;
        NSString *contents = [NSString stringWithContentsOfFile:filename encoding:NSUTF8StringEncoding error:&err];
        if (!contents) return @[];

        NSMutableArray *result = [NSMutableArray array];
        BOOL inSection = NO;
        NSString *targetSection = [NSString stringWithFormat:@"[%@]", section];

        for (NSString *line in [contents componentsSeparatedByString:@"\n"]) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([trimmed caseInsensitiveCompare:targetSection] == NSOrderedSame) {
                inSection = YES;
                continue;
            }
            if (inSection && [trimmed hasPrefix:@"["]) break;
            if (inSection && [trimmed rangeOfString:@"="].location != NSNotFound) {
                NSArray *parts = [trimmed componentsSeparatedByString:@"="];
                NSString *k = [parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                NSMutableArray *valueParts = [NSMutableArray arrayWithArray:parts];
                [valueParts removeObjectAtIndex:0];
                NSString *v = [valueParts componentsJoinedByString:@"="];
                [result addObject:@[k, v ?: @""]];
            }
        }
        return result;
    }];

    [registry registerCommand:@"IniReadSectionNames" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @[];
        NSString *filename = resolveArg(args[0], store);

        NSError *err = nil;
        NSString *contents = [NSString stringWithContentsOfFile:filename encoding:NSUTF8StringEncoding error:&err];
        if (!contents) return @[];

        NSMutableArray *sections = [NSMutableArray array];
        for (NSString *line in [contents componentsSeparatedByString:@"\n"]) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([trimmed hasPrefix:@"["] && [trimmed hasSuffix:@"]"]) {
                NSString *name = [trimmed substringWithRange:NSMakeRange(1, [trimmed length] - 2)];
                [sections addObject:name];
            }
        }
        return sections;
    }];

    [registry registerCommand:@"IniWriteSection" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 3) return @"0";
        NSString *filename = resolveArg(args[0], store);
        NSString *section = resolveArg(args[1], store);
        NSString *data = resolveArg(args[2], store);

        NSMutableString *contents;
        NSError *err = nil;
        NSString *existing = [NSString stringWithContentsOfFile:filename encoding:NSUTF8StringEncoding error:&err];
        contents = existing ? [existing mutableCopy] : [NSMutableString string];

        [contents appendFormat:@"\n[%@]\n%@\n", section, data];
        [contents writeToFile:filename atomically:YES encoding:NSUTF8StringEncoding error:&err];
        return err ? @"0" : @"1";
    }];

    [registry registerCommand:@"InetGet" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0";
        NSString *url = resolveArg(args[0], store);
        NSString *filename = resolveArg(args[1], store);

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/curl"];
        [task setArguments:@[@"-sL", @"-o", filename, url]];
        [task launch];
        [task waitUntilExit];

        if ([task terminationStatus] == 0) {
            NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:filename error:nil];
            return [NSString stringWithFormat:@"%llu", [attrs[NSFileSize] unsignedLongLongValue]];
        }
        return @"0";
    }];

    [registry registerCommand:@"InetRead" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"";
        NSString *url = resolveArg(args[0], store);

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/curl"];
        [task setArguments:@[@"-sL", url]];
        NSPipe *pipe = [NSPipe pipe];
        [task setStandardOutput:pipe];
        [task launch];
        [task waitUntilExit];

        NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
        return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    }];

    [registry registerCommand:@"InetGetSize" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *url = resolveArg(args[0], store);

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/curl"];
        [task setArguments:@[@"-sIL", url]];
        NSPipe *pipe = [NSPipe pipe];
        [task setStandardOutput:pipe];
        [task launch];
        [task waitUntilExit];

        NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
        NSString *headers = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
        for (NSString *line in [headers componentsSeparatedByString:@"\n"]) {
            if ([[line lowercaseString] hasPrefix:@"content-length:"]) {
                NSString *val = [[line componentsSeparatedByString:@":"] lastObject];
                return [val stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            }
        }
        return @"0";
    }];

    [registry registerCommand:@"TCPNameToIP" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"";
        NSString *hostname = resolveArg(args[0], store);

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/usr/bin/dig"];
        [task setArguments:@[@"+short", hostname]];
        NSPipe *pipe = [NSPipe pipe];
        [task setStandardOutput:pipe];
        [task launch];
        [task waitUntilExit];

        NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
        NSString *result = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
        result = [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

        NSArray *lines = [result componentsSeparatedByString:@"\n"];
        return ([lines count] > 0) ? lines[0] : @"";
    }];

    [registry registerCommand:@"FileOpenDialog" handler:^id(NSArray *args, VariableStore *store) {
        NSString *title = ([args count] >= 1) ? resolveArg(args[0], store) : @"Open";
        NSString *initDir = ([args count] >= 2) ? resolveArg(args[1], store) : @"~";

        __block NSString *result = @"";
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSOpenPanel *panel = [NSOpenPanel openPanel];
            [panel setMessage:title];
            [panel setCanChooseFiles:YES];
            [panel setCanChooseDirectories:NO];
            [panel setAllowsMultipleSelection:NO];
            if ([initDir length] > 0) {
                NSString *expanded = [initDir stringByReplacingOccurrencesOfString:@"~" withString:NSHomeDirectory()];
                [panel setDirectoryURL:[NSURL fileURLWithPath:expanded]];
            }
            if ([panel runModal] == NSModalResponseOK) {
                result = [[[panel URL] path] copy];
            }
        });
        return result;
    }];

    [registry registerCommand:@"FileSaveDialog" handler:^id(NSArray *args, VariableStore *store) {
        NSString *title = ([args count] >= 1) ? resolveArg(args[0], store) : @"Save";
        NSString *initDir = ([args count] >= 2) ? resolveArg(args[1], store) : @"~";

        __block NSString *result = @"";
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSSavePanel *panel = [NSSavePanel savePanel];
            [panel setMessage:title];
            if ([initDir length] > 0) {
                NSString *expanded = [initDir stringByReplacingOccurrencesOfString:@"~" withString:NSHomeDirectory()];
                [panel setDirectoryURL:[NSURL fileURLWithPath:expanded]];
            }
            if ([panel runModal] == NSModalResponseOK) {
                result = [[[panel URL] path] copy];
            }
        });
        return result;
    }];

    [registry registerCommand:@"FileSelectFolder" handler:^id(NSArray *args, VariableStore *store) {
        NSString *title = ([args count] >= 1) ? resolveArg(args[0], store) : @"Select Folder";

        __block NSString *result = @"";
        dispatch_sync(dispatch_get_main_queue(), ^{
            NSOpenPanel *panel = [NSOpenPanel openPanel];
            [panel setMessage:title];
            [panel setCanChooseFiles:NO];
            [panel setCanChooseDirectories:YES];
            [panel setAllowsMultipleSelection:NO];
            if ([panel runModal] == NSModalResponseOK) {
                result = [[[panel URL] path] copy];
            }
        });
        return result;
    }];

    [registry registerCommand:@"ProcessGetStats" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @[];
        NSString *pid = resolveArg(args[0], store);
        NSInteger type = ([args count] >= 2) ? [resolveArg(args[1], store) integerValue] : 0;

        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/bin/ps"];
        [task setArguments:@[@"-o", @"rss,vsz", @"-p", pid]];
        NSPipe *pipe = [NSPipe pipe];
        [task setStandardOutput:pipe];
        [task setStandardError:[NSPipe pipe]];
        [task launch];
        [task waitUntilExit];

        NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
        NSString *result = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
        NSArray *lines = [result componentsSeparatedByString:@"\n"];
        if ([lines count] >= 2) {
            NSString *values = [lines[1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSArray *parts = [values componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *clean = [NSMutableArray array];
            for (NSString *p in parts) {
                if ([p length] > 0) [clean addObject:p];
            }
            return clean;
        }
        return @[];
    }];

    [registry registerCommand:@"StdoutRead" handler:^id(NSArray *args, VariableStore *store) {

        static NSMutableData *s_lastStdout = nil;
        if ([args count] >= 1) {
            NSString *pid = resolveArg(args[0], store);

        }
        if (s_lastStdout) {
            return [[NSString alloc] initWithData:s_lastStdout encoding:NSUTF8StringEncoding] ?: @"";
        }
        return @"";
    }];

    [registry registerCommand:@"StderrRead" handler:^id(NSArray *args, VariableStore *store) {
        static NSMutableData *s_lastStderr = nil;
        if (s_lastStderr) {
            return [[NSString alloc] initWithData:s_lastStderr encoding:NSUTF8StringEncoding] ?: @"";
        }
        return @"";
    }];

    [registry registerCommand:@"StdinWrite" handler:^id(NSArray *args, VariableStore *store) {

        return @"0";
    }];

    [registry registerCommand:@"StdioClose" handler:^id(NSArray *args, VariableStore *store) {
        return @"0";
    }];

    [registry registerCommand:@"ProgressOn" handler:^id(NSArray *args, VariableStore *store) {

        if ([args count] >= 3) {
            fprintf(stderr, "[Progress] %s: %s\n",
                    [resolveArg(args[1], store) UTF8String],
                    [resolveArg(args[2], store) UTF8String]);
        }
        return @"0";
    }];

    [registry registerCommand:@"ProgressSet" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] >= 1) {
            fprintf(stderr, "[Progress] %s%%\n", [resolveArg(args[0], store) UTF8String]);
        }
        return @"0";
    }];

    [registry registerCommand:@"ProgressOff" handler:^id(NSArray *args, VariableStore *store) {
        fprintf(stderr, "[Progress] Done\n");
        return @"0";
    }];

    [registry registerCommand:@"SplashTextOn" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] >= 3) {
            fprintf(stderr, "[Splash] %s\n", [resolveArg(args[2], store) UTF8String]);
        }
        return @"0";
    }];

    [registry registerCommand:@"SplashOff" handler:^id(NSArray *args, VariableStore *store) {
        return @"0";
    }];
}
