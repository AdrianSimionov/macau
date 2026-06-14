#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ApplicationServices/ApplicationServices.h>
#import <unistd.h>
#import "parser.h"
#import "variables.h"
#import "commands.h"
#import "evaluator.h"
#import "lexer.h"

extern void InvokeExitCallbacks(CommandRegistry *registry);
extern void CancelAllAdlibTimers(void);

static NSMutableSet *s_includeOnceFiles = nil;

static NSMutableSet *s_currentlyIncluding = nil;

static NSString *processIncludes(NSString *source, NSString *currentScriptPath) {
    NSMutableString *result = [NSMutableString string];
    NSArray *lines = [source componentsSeparatedByString:@"\n"];
    NSString *scriptDir = [currentScriptPath stringByDeletingLastPathComponent];

    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]];
        NSString *trimmedLower = [trimmed lowercaseString];

        if ([trimmedLower hasPrefix:@"#include"]) {
            NSString *rest = [trimmed substringFromIndex:8];
            rest = [rest stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

            NSString *includePath = nil;
            BOOL isRelative = NO;

            if ([rest length] >= 3 && [rest characterAtIndex:0] == '"' &&
                [rest characterAtIndex:[rest length] - 1] == '"') {

                includePath = [rest substringWithRange:NSMakeRange(1, [rest length] - 2)];
                isRelative = YES;
            } else if ([rest length] >= 3 && [rest characterAtIndex:0] == '<' &&
                       [rest characterAtIndex:[rest length] - 1] == '>') {

                [result appendString:@"\n"];
                continue;
            }

            if (includePath) {
                NSString *fullPath;
                if (isRelative) {
                    fullPath = [scriptDir stringByAppendingPathComponent:includePath];
                } else {
                    fullPath = includePath;
                }

                fullPath = [fullPath stringByStandardizingPath];

                if ([s_currentlyIncluding containsObject:fullPath]) {

                    [result appendString:@"\n"];
                    continue;
                }

                if ([s_includeOnceFiles containsObject:fullPath]) {

                    [result appendString:@"\n"];
                    continue;
                }

                NSError *err = nil;
                NSString *includedContents = [NSString stringWithContentsOfFile:fullPath
                                                                      encoding:NSUTF8StringEncoding
                                                                         error:&err];
                if (!includedContents) {
                    fprintf(stderr, "Warning: Cannot include file '%s': %s\n",
                            [fullPath UTF8String], [[err localizedDescription] UTF8String]);
                    [result appendString:@"\n"];
                    continue;
                }

                NSString *incTrimmed = [includedContents stringByTrimmingCharactersInSet:
                                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
                NSString *incLower = [incTrimmed lowercaseString];
                if ([incLower hasPrefix:@"#include-once"] || [incLower hasPrefix:@"#include_once"]) {
                    [s_includeOnceFiles addObject:fullPath];
                }

                [s_currentlyIncluding addObject:fullPath];

                NSString *processed = processIncludes(includedContents, fullPath);

                [s_currentlyIncluding removeObject:fullPath];

                [result appendString:processed];
                [result appendString:@"\n"];
                continue;
            }
        }

        if ([trimmedLower hasPrefix:@"#notrayicon"]) {
            [result appendString:@"\n"];
            continue;
        }

        if ([trimmedLower hasPrefix:@"#onscriptstartregister"] || [trimmedLower hasPrefix:@"#onscriptstartregister"]) {
            [result appendString:@"\n"];
            continue;
        }

        if ([trimmedLower hasPrefix:@"#pragma"]) {
            [result appendString:@"\n"];
            continue;
        }

        if ([trimmedLower hasPrefix:@"#requireadmin"]) {
            if (geteuid() != 0) {

                NSMutableArray *sudoArgs = [NSMutableArray arrayWithObject:[[NSProcessInfo processInfo] arguments][0]];
                NSArray *origArgs = [[NSProcessInfo processInfo] arguments];
                for (NSUInteger i = 1; i < [origArgs count]; i++) {
                    [sudoArgs addObject:origArgs[i]];
                }

                NSMutableString *cmd = [NSMutableString stringWithFormat:@"sudo \"%@\"", origArgs[0]];
                for (NSUInteger i = 1; i < [origArgs count]; i++) {
                    [cmd appendFormat:@" \"%@\"", origArgs[i]];
                }
                const char *cmdStr = [cmd UTF8String];
                fprintf(stderr, "Requesting administrator privileges...\n");
                int ret = system(cmdStr);
                exit(WIFEXITED(ret) ? WEXITSTATUS(ret) : 1);
            }
            [result appendString:@"\n"];
            continue;
        }

        if ([trimmedLower hasPrefix:@"#include-once"] || [trimmedLower hasPrefix:@"#include_once"]) {
            if (s_includeOnceFiles && currentScriptPath) {
                NSString *absPath = [currentScriptPath stringByStandardizingPath];
                [s_includeOnceFiles addObject:absPath];
            }
            [result appendString:@"\n"];
            continue;
        }

        [result appendString:line];
        [result appendString:@"\n"];
    }

    return result;
}

static NSInteger evaluateValue(NSString *expr, VariableStore *store) {
    if (!expr) return 0;

    NSString *s = expr;
    if ([s length] >= 2 &&
        [s characterAtIndex:0] == '"' &&
        [s characterAtIndex:[s length] - 1] == '"') {
        s = [s substringWithRange:NSMakeRange(1, [s length] - 2)];
    }

    if ([s hasPrefix:@"$"]) {
        NSString *resolved = [store resolveVariable:s];
        if (resolved) return [resolved integerValue];
        return 0;
    }

    NSInteger directVal = [s integerValue];
    if (directVal != 0 || [s isEqualToString:@"0"]) return directVal;

    NSString *evaluated = [ExpressionEvaluator evaluate:expr withStore:store];
    if (evaluated) return [evaluated integerValue];
    return 0;
}

static double evaluateValueAsDouble(NSString *expr, VariableStore *store) {
    if (!expr) return 0.0;

    NSString *s = expr;
    if ([s length] >= 2 &&
        [s characterAtIndex:0] == '"' &&
        [s characterAtIndex:[s length] - 1] == '"') {
        s = [s substringWithRange:NSMakeRange(1, [s length] - 2)];
    }

    if ([s hasPrefix:@"$"]) {
        NSString *resolved = [store resolveVariable:s];
        if (resolved) return [resolved doubleValue];
        return 0.0;
    }

    NSString *collapsed = [s stringByReplacingOccurrencesOfString:@" " withString:@""];

    NSScanner *scanner = [NSScanner scannerWithString:collapsed];
    double val;
    if ([scanner scanDouble:&val] && [scanner isAtEnd]) {
        return val;
    }

    NSString *evaluated = [ExpressionEvaluator evaluate:expr withStore:store];
    if (evaluated) return [evaluated doubleValue];
    return 0.0;
}

static NSString *formatDouble(double val) {
    if (val == (double)(NSInteger)val) {
        return [NSString stringWithFormat:@"%ld", (long)(NSInteger)val];
    }
    return [NSString stringWithFormat:@"%g", val];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "Usage: %s <script.mcs>\n", argv[0]);
            fprintf(stderr, "       %s --help\n", argv[0]);
            fprintf(stderr, "       %s --version\n", argv[0]);
            fprintf(stderr, "       %s --check-permissions\n", argv[0]);
            fprintf(stderr, "       %s --request-accessibility\n", argv[0]);
            return 1;
        }

        NSString *firstArg = [NSString stringWithUTF8String:argv[1]];

        if ([firstArg isEqualToString:@"--version"] || [firstArg isEqualToString:@"-v"]) {
            printf("macau %s\n", MACAU_VERSION);
            return 0;
        }

        if ([firstArg isEqualToString:@"--help"] || [firstArg isEqualToString:@"-h"]) {
            printf("macau — macOS scripting engine\n\n");
            printf("Usage:\n");
            printf("  macau <script.mcs>        Run a script\n");
            printf("  macau --version, -v       Show version\n");
            printf("  macau --help, -h          Show this help\n");
            printf("  macau --check-permissions Check macOS permissions\n");
            printf("  macau --request-accessibility Request Accessibility permission\n");
            printf("\nScript files use the .mcs extension.\n");
            printf("Documentation: https://adriansimionov.github.io/macau/\n");
            return 0;
        }

        // Check all permissions
        if ([firstArg isEqualToString:@"--check-permissions"]) {
            BOOL axTrusted = AXIsProcessTrusted();
            printf("Accessibility:    %s\n", axTrusted ? "GRANTED" : "NOT GRANTED");
            printf("Screen Recording: check System Settings > Privacy & Security > Screen Recording\n");
            printf("Full Disk Access: check System Settings > Privacy & Security > Full Disk Access\n");
            return axTrusted ? 0 : 1;
        }

        // Request Accessibility permission (shows system dialog)
        if ([firstArg isEqualToString:@"--request-accessibility"]) {
            NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
            BOOL axTrusted = AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
            if (axTrusted) {
                printf("Accessibility: GRANTED\n");
            } else {
                printf("Accessibility: Prompt shown. Enable in System Settings > Privacy & Security > Accessibility\n");
            }
            return axTrusted ? 0 : 1;
        }

        NSString *filePath = firstArg;
        NSError *error = nil;
        NSString *contents = [NSString stringWithContentsOfFile:filePath
                                                       encoding:NSUTF8StringEncoding
                                                          error:&error];
        if (!contents) {
            fprintf(stderr, "Error reading file: %s\n", [[error localizedDescription] UTF8String]);
            return 1;
        }

        VariableStore *store = [VariableStore new];
        store.scriptDir = [filePath stringByDeletingLastPathComponent];
        store.scriptName = [filePath lastPathComponent];
        ScriptParser *parser = [[ScriptParser alloc] init];
        CommandExecutor *executor = [[CommandExecutor alloc] init];

        s_includeOnceFiles = [NSMutableSet set];
        s_currentlyIncluding = [NSMutableSet set];
        [s_currentlyIncluding addObject:[filePath stringByStandardizingPath]];

        NSString *processedSource = processIncludes(contents, filePath);

        NSArray *allTokens = [Lexer tokenizeSource:processedSource];

        NSMutableArray *parsedLines = [NSMutableArray array];
        NSMutableArray *currentLine = [NSMutableArray array];
        for (Token *tok in allTokens) {
            if (tok.type == AToken_NEWLINE) {
                [parsedLines addObject:[parser parseLineTokens:currentLine]];
                currentLine = [NSMutableArray array];
            } else if (tok.type == AToken_EOF) {
                if ([currentLine count] > 0) {
                    [parsedLines addObject:[parser parseLineTokens:currentLine]];
                }
            } else {
                [currentLine addObject:tok];
            }
        }

        NSMutableDictionary *forToNext = [NSMutableDictionary dictionary];
        NSMutableDictionary *nextToFor = [NSMutableDictionary dictionary];
        NSMutableArray *forStack = [NSMutableArray array];

        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSDictionary *parsed = parsedLines[i];
            NSString *type = parsed[@"type"];

            if ([type isEqualToString:@"for_in"] || [type isEqualToString:@"for_to"]) {
                [forStack addObject:@(i)];
            } else if ([type isEqualToString:@"next"]) {
                if ([forStack count] == 0) {
                    fprintf(stderr, "Error: Next without For at line %lu\n", (unsigned long)i);
                    return 1;
                }
                NSNumber *forIndex = [forStack lastObject];
                [forStack removeLastObject];
                forToNext[forIndex] = @(i);
                nextToFor[@(i)] = forIndex;
            }
        }

        if ([forStack count] > 0) {
            fprintf(stderr, "Error: For without Next\n");
            return 1;
        }

        NSMutableDictionary *whileToDo = [NSMutableDictionary dictionary];
        NSMutableDictionary *wendToDo = [NSMutableDictionary dictionary];
        NSMutableArray *whileStack = [NSMutableArray array];
        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSString *type = parsedLines[i][@"type"];
            if ([type isEqualToString:@"while"]) {
                [whileStack addObject:@(i)];
            } else if ([type isEqualToString:@"wend"]) {
                if ([whileStack count] == 0) { fprintf(stderr, "Error: WEnd without While at line %lu\n", (unsigned long)i); return 1; }
                NSNumber *whileIdx = [whileStack lastObject];
                [whileStack removeLastObject];
                whileToDo[whileIdx] = @(i);
                wendToDo[@(i)] = whileIdx;
            }
        }
        if ([whileStack count] > 0) { fprintf(stderr, "Error: While without WEnd\n"); return 1; }

        NSMutableDictionary *doToUntil = [NSMutableDictionary dictionary];
        NSMutableDictionary *untilToDo = [NSMutableDictionary dictionary];
        NSMutableArray *doStack = [NSMutableArray array];
        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSString *type = parsedLines[i][@"type"];
            if ([type isEqualToString:@"do"]) {
                [doStack addObject:@(i)];
            } else if ([type isEqualToString:@"until"]) {
                if ([doStack count] == 0) { fprintf(stderr, "Error: Until without Do at line %lu\n", (unsigned long)i); return 1; }
                NSNumber *doIdx = [doStack lastObject];
                [doStack removeLastObject];
                doToUntil[doIdx] = @(i);
                untilToDo[@(i)] = doIdx;
            }
        }
        if ([doStack count] > 0) { fprintf(stderr, "Error: Do without Until\n"); return 1; }

        NSMutableArray *allLoops = [NSMutableArray array];
        for (NSNumber *forPC in forToNext) {
            [allLoops addObject:@{
                @"header": forPC,
                @"terminator": forToNext[forPC],
                @"type": @"for"
            }];
        }
        for (NSNumber *whilePC in whileToDo) {
            [allLoops addObject:@{
                @"header": whilePC,
                @"terminator": whileToDo[whilePC],
                @"type": @"while"
            }];
        }
        for (NSNumber *doPC in doToUntil) {
            [allLoops addObject:@{
                @"header": doPC,
                @"terminator": doToUntil[doPC],
                @"type": @"do"
            }];
        }

        NSMutableDictionary *ifFalseJump = [NSMutableDictionary dictionary];
        NSMutableDictionary *ifToEnd = [NSMutableDictionary dictionary];

        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSString *type = parsedLines[i][@"type"];
            if ([type isEqualToString:@"if"] || [type isEqualToString:@"elseif"] || [type isEqualToString:@"else"]) {

                NSInteger depth = [type isEqualToString:@"if"] ? 0 : 1;
                NSUInteger searchStart = [type isEqualToString:@"if"] ? i : (i + 1);
                for (NSUInteger j = searchStart; j < [parsedLines count]; j++) {
                    NSString *jt = parsedLines[j][@"type"];
                    if ([jt isEqualToString:@"if"]) depth++;
                    if ([jt isEqualToString:@"endif"]) {
                        depth--;
                        if (depth == 0) { ifToEnd[@(i)] = @(j); break; }
                    }
                }

                if (![type isEqualToString:@"else"]) {
                    depth = 0;
                    for (NSUInteger j = i + 1; j < [parsedLines count]; j++) {
                        NSString *jt = parsedLines[j][@"type"];
                        if ([jt isEqualToString:@"if"]) depth++;
                        if (depth == 0 && ([jt isEqualToString:@"elseif"] || [jt isEqualToString:@"else"] || [jt isEqualToString:@"endif"])) {
                            ifFalseJump[@(i)] = @(j);
                            break;
                        }
                        if ([jt isEqualToString:@"endif"]) depth--;
                    }
                }
            }
        }

        NSMutableDictionary *selectToEndSelect = [NSMutableDictionary dictionary];
        NSMutableDictionary *switchToEndSwitch = [NSMutableDictionary dictionary];
        NSMutableDictionary *caseToNextCase = [NSMutableDictionary dictionary];
        NSMutableDictionary *caseToEnd = [NSMutableDictionary dictionary];
        NSMutableDictionary *caseContext = [NSMutableDictionary dictionary];
        NSMutableDictionary *selectSwitchToFirstCase = [NSMutableDictionary dictionary];

        NSMutableArray *selectSwitchStack = [NSMutableArray array];

        NSMutableArray *contextStack = [NSMutableArray array];

        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSString *type = parsedLines[i][@"type"];

            if ([type isEqualToString:@"select"]) {
                [selectSwitchStack addObject:@{ @"start": @(i), @"type": @"select", @"cases": [NSMutableArray array] }];
                [contextStack addObject:@"select"];
            } else if ([type isEqualToString:@"switch"]) {
                [selectSwitchStack addObject:@{ @"start": @(i), @"type": @"switch", @"cases": [NSMutableArray array] }];
                [contextStack addObject:@"switch"];
            } else if ([type isEqualToString:@"case"] || [type isEqualToString:@"case_else"]) {
                if ([selectSwitchStack count] == 0) {
                    fprintf(stderr, "Error: Case without Select/Switch at line %lu\n", (unsigned long)i);
                    return 1;
                }
                NSMutableDictionary *ctx = [[selectSwitchStack lastObject] mutableCopy];
                NSMutableArray *cases = ctx[@"cases"];
                [cases addObject:@(i)];
                caseContext[@(i)] = ctx[@"type"];
                [selectSwitchStack removeLastObject];
                [selectSwitchStack addObject:ctx];
            } else if ([type isEqualToString:@"endselect"]) {
                if ([selectSwitchStack count] == 0 ||
                    ![[selectSwitchStack lastObject][@"type"] isEqualToString:@"select"]) {
                    fprintf(stderr, "Error: EndSelect without Select at line %lu\n", (unsigned long)i);
                    return 1;
                }
                NSDictionary *ctx = [selectSwitchStack lastObject];
                NSUInteger selectIdx = [ctx[@"start"] unsignedIntegerValue];
                NSArray *cases = ctx[@"cases"];
                selectToEndSelect[@(selectIdx)] = @(i);
                if ([cases count] > 0) {
                    selectSwitchToFirstCase[@(selectIdx)] = cases[0];
                }

                for (NSUInteger ci = 0; ci < [cases count]; ci++) {
                    NSUInteger caseIdx = [cases[ci] unsignedIntegerValue];
                    caseToEnd[@(caseIdx)] = @(i);
                    if (ci + 1 < [cases count]) {
                        caseToNextCase[@(caseIdx)] = cases[ci + 1];
                    }
                }
                [selectSwitchStack removeLastObject];
                [contextStack removeLastObject];
            } else if ([type isEqualToString:@"endswitch"]) {
                if ([selectSwitchStack count] == 0 ||
                    ![[selectSwitchStack lastObject][@"type"] isEqualToString:@"switch"]) {
                    fprintf(stderr, "Error: EndSwitch without Switch at line %lu\n", (unsigned long)i);
                    return 1;
                }
                NSDictionary *ctx = [selectSwitchStack lastObject];
                NSUInteger switchIdx = [ctx[@"start"] unsignedIntegerValue];
                NSArray *cases = ctx[@"cases"];
                switchToEndSwitch[@(switchIdx)] = @(i);
                if ([cases count] > 0) {
                    selectSwitchToFirstCase[@(switchIdx)] = cases[0];
                }

                for (NSUInteger ci = 0; ci < [cases count]; ci++) {
                    NSUInteger caseIdx = [cases[ci] unsignedIntegerValue];
                    caseToEnd[@(caseIdx)] = @(i);
                    if (ci + 1 < [cases count]) {
                        caseToNextCase[@(caseIdx)] = cases[ci + 1];
                    }
                }
                [selectSwitchStack removeLastObject];
                [contextStack removeLastObject];
            }
        }

        if ([selectSwitchStack count] > 0) {
            fprintf(stderr, "Error: Unclosed Select/Switch\n");
            return 1;
        }

        NSMutableDictionary *funcTable = [NSMutableDictionary dictionary];
        NSMutableDictionary *funcToNext = [NSMutableDictionary dictionary];
        NSMutableDictionary *endfuncToFunc = [NSMutableDictionary dictionary];
        NSMutableArray *funcStack = [NSMutableArray array];
        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSString *type = parsedLines[i][@"type"];
            if ([type isEqualToString:@"func"]) {
                [funcStack addObject:@(i)];
            } else if ([type isEqualToString:@"endfunc"]) {
                if ([funcStack count] == 0) {
                    fprintf(stderr, "Error: EndFunc without Func at line %lu\n", (unsigned long)i);
                    return 1;
                }
                NSNumber *funcIdx = [funcStack lastObject];
                [funcStack removeLastObject];
                funcToNext[funcIdx] = @(i);
                endfuncToFunc[@(i)] = funcIdx;

                NSDictionary *funcParsed = parsedLines[[funcIdx unsignedIntegerValue]];
                NSString *funcName = [funcParsed[@"name"] lowercaseString];
                funcTable[funcName] = @{
                    @"params": funcParsed[@"params"] ?: @[],
                    @"startPC": @([funcIdx unsignedIntegerValue] + 1),
                    @"endPC": @(i)
                };
            }
        }
        if ([funcStack count] > 0) {
            fprintf(stderr, "Error: Func without EndFunc\n");
            return 1;
        }

        NSMutableDictionary *withToEnd = [NSMutableDictionary dictionary];
        NSMutableArray *withStack2 = [NSMutableArray array];
        for (NSUInteger i = 0; i < [parsedLines count]; i++) {
            NSString *type = parsedLines[i][@"type"];
            if ([type isEqualToString:@"with"]) {
                [withStack2 addObject:@(i)];
            } else if ([type isEqualToString:@"endwith"]) {
                if ([withStack2 count] == 0) {
                    fprintf(stderr, "Error: EndWith without With at line %lu\n", (unsigned long)i);
                    return 1;
                }
                NSNumber *withIdx = [withStack2 lastObject];
                [withStack2 removeLastObject];
                withToEnd[withIdx] = @(i);
            }
        }
        if ([withStack2 count] > 0) {
            fprintf(stderr, "Error: With without EndWith\n");
            return 1;
        }

        executor.userFunctions = funcTable;
        executor.parsedLines = parsedLines;
        executor.store = store;
        store.commandExecutor = executor;

        NSUInteger pc = 0;
        NSMutableArray *loopStack = [NSMutableArray array];
        NSMutableArray *takenBranchStack = [NSMutableArray array];
        NSMutableArray *switchContextStack = [NSMutableArray array];
        BOOL continueCaseActive = NO;
        NSMutableArray *callStack = [NSMutableArray array];
        NSMutableArray *withContextStack = [NSMutableArray array];

        while (pc < [parsedLines count]) {
            NSDictionary *parsed = parsedLines[pc];
            NSString *type = parsed[@"type"];

            if ([type isEqualToString:@"if_inline"]) {
                NSString *cond = parsed[@"condition"];
                NSString *result = [ExpressionEvaluator evaluate:cond withStore:store];
                BOOL isTrue = (result && [result integerValue] != 0);
                if (isTrue) {
                    parsed = parsed[@"statement"];
                    type = parsed[@"type"];
                } else {
                    pc++;
                    continue;
                }
            }

            if ([takenBranchStack count] > 0) {
                NSUInteger targetEnd = [[takenBranchStack lastObject] unsignedIntegerValue];
                if (pc == targetEnd) {
                    [takenBranchStack removeLastObject];

                } else if ([type isEqualToString:@"elseif"] || [type isEqualToString:@"else"]) {
                    pc = targetEnd;
                    continue;
                } else if ([type isEqualToString:@"case"] || [type isEqualToString:@"case_else"]) {

                    NSNumber *myEnd = caseToEnd[@(pc)];
                    if (myEnd && [myEnd unsignedIntegerValue] == targetEnd) {
                        pc = targetEnd;
                        continue;
                    }
                }
            }

            if ([type isEqualToString:@"comment"] || [type isEqualToString:@"empty"]) {

            } else if ([type isEqualToString:@"command"]) {

                NSArray *rawArgs = parsed[@"args"];
                NSMutableArray *evalArgs = [NSMutableArray arrayWithCapacity:[rawArgs count]];
                for (NSString *arg in rawArgs) {
                    NSString *evaluated = [ExpressionEvaluator evaluate:arg withStore:store];
                    [evalArgs addObject:(evaluated ?: arg)];
                }

                NSString *cmdName = parsed[@"name"];
                NSString *cmdLower = [cmdName lowercaseString];

                NSDictionary *funcInfo = funcTable[cmdLower];
                if (funcInfo) {

                    NSUInteger returnPC = pc + 1;
                    [callStack addObject:@{ @"returnPC": @(returnPC) }];

                    NSArray *paramNames = funcInfo[@"params"];
                    NSArray *rawArgs = parsed[@"args"];
                    for (NSUInteger pi = 0; pi < [paramNames count]; pi++) {
                        NSString *paramName = paramNames[pi];
                        if (pi < [rawArgs count]) {
                            NSString *rawArg = rawArgs[pi];

                            if ([rawArg hasPrefix:@"$"]) {
                                id varVal = [store valueForName:[rawArg substringFromIndex:1]];
                                if ([varVal isKindOfClass:[NSArray class]]) {
                                    [store setValue:varVal forName:paramName];
                                } else {
                                    NSString *evaluated = [ExpressionEvaluator evaluate:rawArg withStore:store];
                                    [store setValue:(evaluated ?: @"") forName:paramName];
                                }
                            } else {
                                NSString *evaluated = [ExpressionEvaluator evaluate:rawArg withStore:store];
                                [store setValue:(evaluated ?: @"") forName:paramName];
                            }
                        } else {
                            [store setValue:@"" forName:paramName];
                        }
                    }

                    pc = [funcInfo[@"startPC"] unsignedIntegerValue];
                    continue;
                }

                NSDictionary *evaluatedParsed = @{
                    @"type": @"command",
                    @"name": cmdName,
                    @"args": evalArgs,
                    @"raw": parsed[@"raw"] ?: @""
                };
                [executor executeParsed:evaluatedParsed withStore:store];
            } else if ([type isEqualToString:@"assignment"]) {
                NSString *varName = parsed[@"name"];
                NSString *valueExpr = parsed[@"value"];

                NSString *checkName = varName;
                NSRange cb = [varName rangeOfString:@"["];
                if (cb.location != NSNotFound) {
                    checkName = [varName substringToIndex:cb.location];
                }
                NSRange dotRange = [checkName rangeOfString:@"."];
                if (dotRange.location != NSNotFound) {
                    checkName = [checkName substringToIndex:dotRange.location];
                }
                if ([store isConst:checkName]) {
                    fprintf(stderr, "Error: Cannot reassign const variable '%s' at line %lu\n",
                            [checkName UTF8String], (unsigned long)pc);
                    pc++;
                    continue;
                }

                if (dotRange.location != NSNotFound) {
                    NSString *mapName = [varName substringToIndex:dotRange.location];
                    NSString *keyPath = [varName substringFromIndex:dotRange.location + 1];
                    NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:store];
                    NSString *value = evaluated;
                    if (!value) {
                        value = valueExpr;
                        if ([value length] >= 2 &&
                            [value characterAtIndex:0] == '"' &&
                            [value characterAtIndex:[value length] - 1] == '"') {
                            value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                        }
                    }
                    [store setMapValue:value forKeyPath:keyPath inMap:mapName];
                    pc++;
                    continue;
                }

                NSRange bracketOpen = [varName rangeOfString:@"["];
                NSRange bracketClose = [varName rangeOfString:@"]"];
                BOOL isArrayElement = (bracketOpen.location != NSNotFound &&
                                       bracketClose.location != NSNotFound &&
                                       bracketClose.location > bracketOpen.location);
                NSString *arrayName = nil;
                NSUInteger arrayIndex = 0;
                BOOL is2D = NO;
                NSUInteger colIndex = 0;
                if (isArrayElement) {
                    arrayName = [varName substringToIndex:bracketOpen.location];
                    NSString *indexStr = [varName substringWithRange:
                                          NSMakeRange(bracketOpen.location + 1,
                                                      bracketClose.location - bracketOpen.location - 1)];
                    arrayIndex = (NSUInteger)[indexStr integerValue];

                    NSString *afterFirst = [varName substringFromIndex:bracketClose.location + 1];
                    if ([afterFirst length] > 0 && [afterFirst characterAtIndex:0] == '[') {
                        NSRange bracketClose2 = [afterFirst rangeOfString:@"]"];
                        if (bracketClose2.location != NSNotFound) {
                            NSString *index2Str = [afterFirst substringWithRange:NSMakeRange(1, bracketClose2.location - 1)];
                            colIndex = (NSUInteger)[index2Str integerValue];
                            is2D = YES;
                        }
                    }
                }

                NSDictionary *rhsParsed = [parser parseLine:valueExpr];
                if ([rhsParsed[@"type"] isEqualToString:@"command"]) {
                    NSString *rhsName = rhsParsed[@"name"];
                    NSString *rhsLower = [rhsName lowercaseString];
                    NSDictionary *rhsFuncInfo = funcTable[rhsLower];

                    if (rhsFuncInfo) {

                        NSArray *rawArgs = rhsParsed[@"args"];

                        NSMutableDictionary *frame = [NSMutableDictionary dictionaryWithDictionary:@{
                            @"returnPC": @(pc + 1)
                        }];
                        frame[@"assignVar"] = varName;
                        frame[@"assignIsArray"] = @(isArrayElement);
                        frame[@"assignArrayIndex"] = @(arrayIndex);
                        frame[@"assignIs2D"] = @(is2D);
                        frame[@"assignColIndex"] = @(colIndex);
                        if (arrayName) frame[@"assignArrayName"] = arrayName;
                        [callStack addObject:frame];

                        NSArray *paramNames = rhsFuncInfo[@"params"];
                        for (NSUInteger pi = 0; pi < [paramNames count]; pi++) {
                            NSString *paramName = paramNames[pi];
                            if (pi < [rawArgs count]) {
                                NSString *rawArg = rawArgs[pi];
                                if ([rawArg hasPrefix:@"$"]) {
                                    id varVal = [store valueForName:[rawArg substringFromIndex:1]];
                                    if ([varVal isKindOfClass:[NSArray class]]) {
                                        [store setValue:varVal forName:paramName];
                                    } else {
                                        NSString *evaluated = [ExpressionEvaluator evaluate:rawArg withStore:store];
                                        [store setValue:(evaluated ?: @"") forName:paramName];
                                    }
                                } else {
                                    NSString *evaluated = [ExpressionEvaluator evaluate:rawArg withStore:store];
                                    [store setValue:(evaluated ?: @"") forName:paramName];
                                }
                            } else {
                                [store setValue:@"" forName:paramName];
                            }
                        }

                        pc = [rhsFuncInfo[@"startPC"] unsignedIntegerValue];
                        continue;
                    }

                    id result = [executor executeParsed:rhsParsed withStore:store];
                    if (result) {
                        if (is2D) {
                            [store setArray2DElement:result atRow:arrayIndex col:colIndex forName:arrayName];
                        } else if (isArrayElement) {
                            if ([result isKindOfClass:[NSArray class]]) {
                                NSArray *arr = (NSArray *)result;
                                for (NSUInteger i = 0; i < [arr count]; i++) {
                                    [store setArrayElement:arr[i] atIndex:arrayIndex + i forName:arrayName];
                                }
                            } else {
                                [store setArrayElement:result atIndex:arrayIndex forName:arrayName];
                            }
                        } else {
                            if ([result isKindOfClass:[NSArray class]]) {
                                [store setValue:result forName:varName];
                            } else {
                                [store setValue:result forName:varName];
                            }
                        }
                    }
                } else {
                    NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:store];
                    NSString *value = evaluated;
                    if (!value) {
                        value = valueExpr;
                        if ([value length] >= 2 &&
                            [value characterAtIndex:0] == '"' &&
                            [value characterAtIndex:[value length] - 1] == '"') {
                            value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                        }
                    }

                    if (is2D) {
                        [store setArray2DElement:value atRow:arrayIndex col:colIndex forName:arrayName];
                    } else if (isArrayElement) {
                        [store setArrayElement:value atIndex:arrayIndex forName:arrayName];
                    } else {
                        [store setValue:value forName:varName];
                    }
                }
            } else if ([type isEqualToString:@"bracket_assign"]) {
                NSString *varName = parsed[@"name"];
                NSString *indexExpr = parsed[@"index"];
                NSString *valueExpr = parsed[@"value"];
                NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:store executor:executor];
                NSString *value = evaluated;
                if (!value) {
                    value = valueExpr;
                    if ([value length] >= 2 &&
                        [value characterAtIndex:0] == '"' &&
                        [value characterAtIndex:[value length] - 1] == '"') {
                        value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                    }
                }

                NSString *indexVal = [ExpressionEvaluator evaluate:indexExpr withStore:store executor:executor];

                if ([indexVal length] >= 2 &&
                    [indexVal characterAtIndex:0] == '"' &&
                    [indexVal characterAtIndex:[indexVal length] - 1] == '"') {

                    NSString *key = [indexVal substringWithRange:NSMakeRange(1, [indexVal length] - 2)];
                    [store setMapValue:value forKeyPath:key inMap:varName];
                } else {

                    NSScanner *scanner = [NSScanner scannerWithString:indexVal];
                    NSInteger idx;
                    if ([scanner scanInteger:&idx] && [scanner isAtEnd] && idx >= 0) {

                        if ([store isMapForName:varName]) {
                            [store setMapValue:value forKeyPath:indexVal inMap:varName];
                        } else {
                            [store setArrayElement:value atIndex:(NSUInteger)idx forName:varName];
                        }
                    } else {

                        [store setMapValue:value forKeyPath:indexVal inMap:varName];
                    }
                }
            } else if ([type isEqualToString:@"compound_assignment"]) {
                NSString *varName = parsed[@"name"];
                NSString *op = parsed[@"operator"];
                NSString *valueExpr = parsed[@"value"];

                NSRange bracketOpen = [varName rangeOfString:@"["];
                NSRange bracketClose = [varName rangeOfString:@"]"];
                BOOL isArrayElement = (bracketOpen.location != NSNotFound &&
                                       bracketClose.location != NSNotFound &&
                                       bracketClose.location > bracketOpen.location);

                if ([op isEqualToString:@"&"]) {

                    NSString *current;
                    if (isArrayElement) {
                        NSString *arrayName = [varName substringToIndex:bracketOpen.location];
                        NSString *indexStr = [varName substringWithRange:
                                              NSMakeRange(bracketOpen.location + 1,
                                                          bracketClose.location - bracketOpen.location - 1)];
                        NSUInteger idx = (NSUInteger)[indexStr integerValue];
                        current = [store arrayElementAtIndex:idx forName:arrayName] ?: @"";
                    } else {
                        current = [store resolveVariable:[NSString stringWithFormat:@"$%@", varName]] ?: @"";
                    }

                    NSString *rhsValue = [ExpressionEvaluator evaluate:valueExpr withStore:store];
                    if (!rhsValue) {
                        rhsValue = valueExpr;
                        if ([rhsValue length] >= 2 &&
                            [rhsValue characterAtIndex:0] == '"' &&
                            [rhsValue characterAtIndex:[rhsValue length] - 1] == '"') {
                            rhsValue = [rhsValue substringWithRange:NSMakeRange(1, [rhsValue length] - 2)];
                        }
                    }

                    NSString *result = [NSString stringWithFormat:@"%@%@", current, rhsValue];
                    if (isArrayElement) {
                        NSString *arrayName = [varName substringToIndex:bracketOpen.location];
                        NSString *indexStr = [varName substringWithRange:
                                              NSMakeRange(bracketOpen.location + 1,
                                                          bracketClose.location - bracketOpen.location - 1)];
                        NSUInteger idx = (NSUInteger)[indexStr integerValue];
                        [store setArrayElement:result atIndex:idx forName:arrayName];
                    } else {
                        [store setValue:result forName:varName];
                    }
                } else {

                    NSString *current;
                    if (isArrayElement) {
                        NSString *arrayName = [varName substringToIndex:bracketOpen.location];
                        NSString *indexStr = [varName substringWithRange:
                                              NSMakeRange(bracketOpen.location + 1,
                                                          bracketClose.location - bracketOpen.location - 1)];
                        NSUInteger idx = (NSUInteger)[indexStr integerValue];
                        current = [store arrayElementAtIndex:idx forName:arrayName] ?: @"0";
                    } else {
                        current = [store resolveVariable:[NSString stringWithFormat:@"$%@", varName]] ?: @"0";
                    }

                    NSString *expr = [NSString stringWithFormat:@"%@ %@ %@", current, op, valueExpr];
                    NSString *result = [ExpressionEvaluator evaluate:expr withStore:store];
                    if (!result) result = current;

                    if (isArrayElement) {
                        NSString *arrayName = [varName substringToIndex:bracketOpen.location];
                        NSString *indexStr = [varName substringWithRange:
                                              NSMakeRange(bracketOpen.location + 1,
                                                          bracketClose.location - bracketOpen.location - 1)];
                        NSUInteger idx = (NSUInteger)[indexStr integerValue];
                        [store setArrayElement:result atIndex:idx forName:arrayName];
                    } else {
                        [store setValue:result forName:varName];
                    }
                }
            } else if ([type isEqualToString:@"dim"]) {
                NSString *varName = parsed[@"name"];
                NSUInteger size = [parsed[@"size"] integerValue];
                for (NSUInteger i = 0; i < size; i++) {
                    [store setArrayElement:@"" atIndex:i forName:varName];
                }
            } else if ([type isEqualToString:@"dim_2d"]) {
                NSString *varName = parsed[@"name"];
                NSUInteger rows = [parsed[@"rows"] integerValue];
                NSUInteger cols = [parsed[@"cols"] integerValue];
                for (NSUInteger r = 0; r < rows; r++) {
                    for (NSUInteger c = 0; c < cols; c++) {
                        [store setArray2DElement:@"" atRow:r col:c forName:varName];
                    }
                }
            } else if ([type isEqualToString:@"const"]) {
                NSString *varName = parsed[@"name"];
                NSString *valueExpr = parsed[@"value"];
                NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:store];
                NSString *value = evaluated;
                if (!value) {
                    value = valueExpr;
                    if ([value length] >= 2 &&
                        [value characterAtIndex:0] == '"' &&
                        [value characterAtIndex:[value length] - 1] == '"') {
                        value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                    }
                }
                [store setConst:varName value:value];
            } else if ([type isEqualToString:@"multi_decl"]) {
                NSString *scope = parsed[@"scope"];
                NSArray *assignments = parsed[@"assignments"];
                for (NSDictionary *assign in assignments) {
                    NSString *assignType = assign[@"type"];
                    NSString *name = assign[@"name"];
                    NSString *valueExpr = assign[@"value"];

                    if ([assignType isEqualToString:@"inline_array"]) {
                        NSArray *valExprs = assign[@"values"];
                        NSMutableArray *arr = [NSMutableArray arrayWithCapacity:[valExprs count]];
                        for (NSString *ve in valExprs) {
                            NSString *ev = [ExpressionEvaluator evaluate:ve withStore:store];
                            [arr addObject:(ev ?: ve)];
                        }
                        if ([scope isEqualToString:@"const"]) {
                            [store setConst:name value:arr];
                        } else {
                            [store setValue:arr forName:name];
                        }
                    } else {
                        NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:store];
                        NSString *value = evaluated;
                        if (!value) {
                            value = valueExpr;
                            if ([value length] >= 2 &&
                                [value characterAtIndex:0] == '"' &&
                                [value characterAtIndex:[value length] - 1] == '"') {
                                value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                            }
                        }
                        if ([scope isEqualToString:@"const"]) {
                            [store setConst:name value:value];
                        } else {
                            [store setValue:value forName:name];
                        }
                    }
                }
            } else if ([type isEqualToString:@"enum"]) {
                NSString *stepMode = parsed[@"step_mode"];
                NSInteger currentValue = [parsed[@"start"] integerValue];
                NSInteger step = [parsed[@"step"] integerValue];
                NSArray *vars = parsed[@"vars"];

                for (NSDictionary *varInfo in vars) {
                    NSString *name = varInfo[@"name"];
                    if (varInfo[@"value"]) {
                        currentValue = [varInfo[@"value"] integerValue];
                    }

                    [store setValue:[NSString stringWithFormat:@"%ld", (long)currentValue] forName:name];

                    if ([stepMode isEqualToString:@"multiply"]) {
                        currentValue *= step;
                    } else {
                        currentValue += step;
                    }
                }
            } else if ([type isEqualToString:@"redim"]) {
                NSString *varName = parsed[@"name"];
                NSUInteger newSize = [parsed[@"size"] integerValue];

                id existing = [store valueForName:varName];
                NSMutableArray *arr;
                if ([existing isKindOfClass:[NSArray class]]) {
                    arr = [existing mutableCopy];
                } else {
                    arr = [NSMutableArray new];
                }

                while ([arr count] < newSize) {
                    [arr addObject:@""];
                }
                while ([arr count] > newSize) {
                    [arr removeLastObject];
                }

                [store setValue:arr forName:varName];
            } else if ([type isEqualToString:@"redim_2d"]) {
                NSString *varName = parsed[@"name"];
                NSUInteger newRows = [parsed[@"rows"] integerValue];
                NSUInteger newCols = [parsed[@"cols"] integerValue];

                id existing = [store valueForName:varName];
                NSMutableArray *outerArr;
                if ([existing isKindOfClass:[NSArray class]]) {
                    outerArr = [existing mutableCopy];
                } else {
                    outerArr = [NSMutableArray new];
                }

                while ([outerArr count] < newRows) {
                    [outerArr addObject:[NSMutableArray new]];
                }
                while ([outerArr count] > newRows) {
                    [outerArr removeLastObject];
                }

                for (NSUInteger r = 0; r < newRows; r++) {
                    NSMutableArray *innerArr;
                    id inner = outerArr[r];
                    if ([inner isKindOfClass:[NSArray class]]) {
                        innerArr = [inner mutableCopy];
                    } else {
                        innerArr = [NSMutableArray new];
                    }
                    while ([innerArr count] < newCols) {
                        [innerArr addObject:@""];
                    }
                    while ([innerArr count] > newCols) {
                        [innerArr removeLastObject];
                    }
                    outerArr[r] = innerArr;
                }

                [store setValue:outerArr forName:varName];
            } else if ([type isEqualToString:@"inline_array"]) {
                NSString *varName = parsed[@"name"];
                NSArray *values = parsed[@"values"];
                NSMutableArray *arr = [NSMutableArray arrayWithCapacity:[values count]];
                for (NSString *valExpr in values) {
                    NSString *evaluated = [ExpressionEvaluator evaluate:valExpr withStore:store];
                    [arr addObject:(evaluated ?: valExpr)];
                }
                [store setValue:arr forName:varName];
            } else if ([type isEqualToString:@"map_decl"]) {
                NSString *varName = parsed[@"name"];
                [store declareMapForName:varName];
            } else if ([type isEqualToString:@"func"]) {

                NSNumber *endPc = funcToNext[@(pc)];
                if (endPc) {
                    pc = [endPc unsignedIntegerValue] + 1;
                    continue;
                }
            } else if ([type isEqualToString:@"endfunc"]) {

                if ([callStack count] > 0) {
                    NSDictionary *frame = [callStack lastObject];
                    [callStack removeLastObject];

                    NSString *assignVar = frame[@"assignVar"];
                    if (assignVar) {
                        id retVal = @"";
                        BOOL isArr = [frame[@"assignIsArray"] boolValue];
                        BOOL is2D = [frame[@"assignIs2D"] boolValue];
                        if (is2D) {
                            [store setArray2DElement:retVal
                                              atRow:[frame[@"assignArrayIndex"] unsignedIntegerValue]
                                                col:[frame[@"assignColIndex"] unsignedIntegerValue]
                                            forName:frame[@"assignArrayName"]];
                        } else if (isArr) {
                            [store setArrayElement:retVal
                                           atIndex:[frame[@"assignArrayIndex"] unsignedIntegerValue]
                                           forName:frame[@"assignArrayName"]];
                        } else {
                            [store setValue:retVal forName:assignVar];
                        }
                    }

                    pc = [frame[@"returnPC"] unsignedIntegerValue];
                    continue;
                }
            } else if ([type isEqualToString:@"return"]) {
                NSString *expr = parsed[@"expression"];
                id retVal = @"";
                if (expr && [expr length] > 0) {
                    retVal = [ExpressionEvaluator evaluate:expr withStore:store executor:executor] ?: @"";
                }

                if ([callStack count] > 0) {
                    NSDictionary *frame = [callStack lastObject];
                    [callStack removeLastObject];

                    NSString *assignVar = frame[@"assignVar"];
                    if (assignVar) {
                        BOOL isArr = [frame[@"assignIsArray"] boolValue];
                        BOOL is2D = [frame[@"assignIs2D"] boolValue];
                        if (is2D) {
                            [store setArray2DElement:retVal
                                              atRow:[frame[@"assignArrayIndex"] unsignedIntegerValue]
                                                col:[frame[@"assignColIndex"] unsignedIntegerValue]
                                            forName:frame[@"assignArrayName"]];
                        } else if (isArr) {
                            [store setArrayElement:retVal
                                           atIndex:[frame[@"assignArrayIndex"] unsignedIntegerValue]
                                           forName:frame[@"assignArrayName"]];
                        } else {
                            [store setValue:retVal forName:assignVar];
                        }
                    }

                    pc = [frame[@"returnPC"] unsignedIntegerValue];
                    continue;
                }
            } else if ([type isEqualToString:@"with"]) {
                NSString *expr = parsed[@"expression"];

                [withContextStack addObject:(expr ?: @"")];
            } else if ([type isEqualToString:@"endwith"]) {
                if ([withContextStack count] > 0) {
                    [withContextStack removeLastObject];
                }
            } else if ([type isEqualToString:@"with_dot_assign"]) {
                if ([withContextStack count] > 0) {
                    NSString *base = [withContextStack lastObject];
                    NSString *key = parsed[@"key"];
                    NSString *expr = parsed[@"expression"];
                    NSString *value = [ExpressionEvaluator evaluate:expr withStore:store];
                    if (!value) {
                        value = expr;
                        if ([value length] >= 2 &&
                            [value characterAtIndex:0] == '"' &&
                            [value characterAtIndex:[value length] - 1] == '"') {
                            value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                        }
                    }

                    NSString *baseVarName = [base hasPrefix:@"$"] ? [base substringFromIndex:1] : base;
                    [store setMapValue:value forKeyPath:key inMap:baseVarName];
                }
            } else if ([type isEqualToString:@"with_dot_access"]) {

                if ([withContextStack count] > 0) {
                    NSString *base = [withContextStack lastObject];
                    NSString *key = parsed[@"key"];
                    NSString *baseVarName = [base hasPrefix:@"$"] ? [base substringFromIndex:1] : base;
                    NSString *fullRef = [NSString stringWithFormat:@"$%@.%@", baseVarName, key];
                    [store resolveVariable:fullRef];
                }
            } else if ([type isEqualToString:@"for_in"]) {
                NSString *arrayName = parsed[@"array"];
                NSString *varName = parsed[@"var"];

                id val = [store valueForName:arrayName];
                NSArray *arr;
                if ([val isKindOfClass:[NSArray class]]) {
                    arr = (NSArray *)val;
                } else if (val) {
                    arr = @[val];
                } else {
                    arr = @[];
                }

                if ([arr count] == 0) {

                    pc = [forToNext[@(pc)] unsignedIntegerValue] + 1;
                    continue;
                }

                NSDictionary *ctx = @{
                    @"forPC": @(pc),
                    @"nextPC": forToNext[@(pc)],
                    @"varName": varName,
                    @"array": arr,
                    @"index": @(0)
                };
                [loopStack addObject:ctx];

                [store setValue:arr[0] forName:varName];
            } else if ([type isEqualToString:@"for_to"]) {
                NSString *varName = parsed[@"var"];
                double start = evaluateValueAsDouble(parsed[@"start"], store);
                double stop = evaluateValueAsDouble(parsed[@"stop"], store);
                double step = evaluateValueAsDouble(parsed[@"step"], store);

                [store setValue:formatDouble(start) forName:varName];

                BOOL shouldRun = YES;
                if (step == 0.0) shouldRun = NO;
                else if (step > 0.0 && start > stop) shouldRun = NO;
                else if (step < 0.0 && start < stop) shouldRun = NO;

                if (!shouldRun) {
                    pc = [forToNext[@(pc)] unsignedIntegerValue] + 1;
                    continue;
                }

                NSDictionary *ctx = @{
                    @"type": @"for_to",
                    @"forPC": @(pc),
                    @"nextPC": forToNext[@(pc)],
                    @"varName": varName,
                    @"stop": @(stop),
                    @"step": @(step),
                    @"current": @(start)
                };
                [loopStack addObject:ctx];
            } else if ([type isEqualToString:@"next"]) {
                if ([loopStack count] == 0) {
                    fprintf(stderr, "Error: Next without For at line %lu\n", (unsigned long)pc);
                    return 1;
                }

                NSMutableDictionary *ctx = [[loopStack lastObject] mutableCopy];
                NSString *loopType = ctx[@"type"];

                if ([loopType isEqualToString:@"for_to"]) {

                    double current = [ctx[@"current"] doubleValue];
                    double stop = [ctx[@"stop"] doubleValue];
                    double step = [ctx[@"step"] doubleValue];

                    current += step;
                    BOOL done = (step > 0.0) ? (current > stop + 1e-12) : (current < stop - 1e-12);

                    if (!done) {

                        [loopStack removeLastObject];
                        ctx[@"current"] = @(current);
                        [loopStack addObject:ctx];

                        [store setValue:formatDouble(current) forName:ctx[@"varName"]];
                        pc = [ctx[@"forPC"] unsignedIntegerValue] + 1;
                        continue;
                    }

                    [loopStack removeLastObject];
                } else {

                    NSUInteger newIndex = [ctx[@"index"] integerValue] + 1;
                    NSArray *arr = ctx[@"array"];

                    if (newIndex < [arr count]) {

                        [loopStack removeLastObject];
                        ctx[@"index"] = @(newIndex);
                        [loopStack addObject:ctx];

                        [store setValue:arr[newIndex] forName:ctx[@"varName"]];
                        pc = [ctx[@"forPC"] unsignedIntegerValue] + 1;
                        continue;
                    }

                    [loopStack removeLastObject];
                }
            } else if ([type isEqualToString:@"if"]) {
                NSString *cond = parsed[@"condition"];
                NSString *result = [ExpressionEvaluator evaluate:cond withStore:store];
                BOOL isTrue = (result && [result integerValue] != 0);
                if (!isTrue) {
                    NSNumber *jumpTo = ifFalseJump[@(pc)];
                    if (jumpTo) {
                        pc = [jumpTo unsignedIntegerValue];
                        continue;
                    }
                    jumpTo = ifToEnd[@(pc)];
                    if (jumpTo) {
                        pc = [jumpTo unsignedIntegerValue] + 1;
                        continue;
                    }
                }

                NSNumber *endPc = ifToEnd[@(pc)];
                if (endPc) [takenBranchStack addObject:endPc];
            } else if ([type isEqualToString:@"elseif"]) {

                NSString *cond = parsed[@"condition"];
                NSString *result = [ExpressionEvaluator evaluate:cond withStore:store];
                BOOL isTrue = (result && [result integerValue] != 0);
                if (!isTrue) {
                    NSNumber *jumpTo = ifFalseJump[@(pc)];
                    if (jumpTo) {
                        pc = [jumpTo unsignedIntegerValue];
                        continue;
                    }
                    jumpTo = ifToEnd[@(pc)];
                    if (jumpTo) {
                        pc = [jumpTo unsignedIntegerValue] + 1;
                        continue;
                    }
                }

                NSNumber *endPc = ifToEnd[@(pc)];
                if (endPc) [takenBranchStack addObject:endPc];
            } else if ([type isEqualToString:@"else"]) {

            } else if ([type isEqualToString:@"endif"]) {

            } else if ([type isEqualToString:@"select"]) {

            } else if ([type isEqualToString:@"switch"]) {

                NSString *expr = parsed[@"expression"];
                NSString *result = [ExpressionEvaluator evaluate:expr withStore:store];
                [switchContextStack addObject:(result ?: @"0")];

                NSNumber *firstCase = selectSwitchToFirstCase[@(pc)];
                if (firstCase) {
                    pc = [firstCase unsignedIntegerValue];
                    continue;
                }

                NSNumber *endPc = switchToEndSwitch[@(pc)];
                if (endPc) {
                    [switchContextStack removeLastObject];
                    pc = [endPc unsignedIntegerValue] + 1;
                    continue;
                }
            } else if ([type isEqualToString:@"case"]) {
                NSString *ctx = caseContext[@(pc)];
                if ([ctx isEqualToString:@"select"]) {

                    if (continueCaseActive) {

                        continueCaseActive = NO;
                        NSNumber *endPc = caseToEnd[@(pc)];
                        if (endPc) [takenBranchStack addObject:endPc];
                    } else {
                        NSString *cond = parsed[@"expression"];
                        NSString *result = [ExpressionEvaluator evaluate:cond withStore:store];
                        BOOL isTrue = (result && [result integerValue] != 0);
                        if (!isTrue) {

                            NSNumber *jumpTo = caseToNextCase[@(pc)];
                            if (jumpTo) {
                                pc = [jumpTo unsignedIntegerValue];
                                continue;
                            }
                            NSNumber *endPc = caseToEnd[@(pc)];
                            if (endPc) {
                                pc = [endPc unsignedIntegerValue];
                                continue;
                            }
                        }

                        NSNumber *endPc = caseToEnd[@(pc)];
                        if (endPc) [takenBranchStack addObject:endPc];
                    }
                } else if ([ctx isEqualToString:@"switch"]) {
                    if (continueCaseActive) {

                        continueCaseActive = NO;
                        NSNumber *endPc = caseToEnd[@(pc)];
                        if (endPc) [takenBranchStack addObject:endPc];
                    } else {

                        NSString *switchValue = ([switchContextStack count] > 0) ? [switchContextStack lastObject] : @"0";
                        BOOL matched = NO;

                        NSArray *values = parsed[@"values"];
                        NSString *expression = parsed[@"expression"];

                        if (values) {

                            for (NSDictionary *val in values) {
                                if ([val[@"type"] isEqualToString:@"range"]) {
                                    NSString *fromStr = [ExpressionEvaluator evaluate:val[@"from"] withStore:store];
                                    NSString *toStr = [ExpressionEvaluator evaluate:val[@"to"] withStore:store];
                                    NSInteger fromVal = [fromStr integerValue];
                                    NSInteger toVal = [toStr integerValue];
                                    NSInteger swVal = [switchValue integerValue];
                                    if (swVal >= fromVal && swVal <= toVal) {
                                        matched = YES;
                                        break;
                                    }
                                } else {
                                    NSString *valStr = [ExpressionEvaluator evaluate:val[@"value"] withStore:store];
                                    if ([switchValue caseInsensitiveCompare:(valStr ?: @"")] == NSOrderedSame) {
                                        matched = YES;
                                        break;
                                    }
                                }
                            }
                        } else if (expression) {

                            NSString *valStr = [ExpressionEvaluator evaluate:expression withStore:store];
                            if ([switchValue caseInsensitiveCompare:(valStr ?: @"")] == NSOrderedSame) {
                                matched = YES;
                            }
                        }

                        if (!matched) {

                            NSNumber *jumpTo = caseToNextCase[@(pc)];
                            if (jumpTo) {
                                pc = [jumpTo unsignedIntegerValue];
                                continue;
                            }
                            NSNumber *endPc = caseToEnd[@(pc)];
                            if (endPc) {
                                pc = [endPc unsignedIntegerValue];
                                continue;
                            }
                        }

                        NSNumber *endPc = caseToEnd[@(pc)];
                        if (endPc) [takenBranchStack addObject:endPc];
                    }
                }
            } else if ([type isEqualToString:@"case_else"]) {
                if (continueCaseActive) {

                    continueCaseActive = NO;
                } else {

                    NSNumber *endPc = caseToEnd[@(pc)];
                    if (endPc && [takenBranchStack count] > 0 &&
                        [[takenBranchStack lastObject] unsignedIntegerValue] == [endPc unsignedIntegerValue]) {

                        pc = [endPc unsignedIntegerValue];
                        continue;
                    }
                }

            } else if ([type isEqualToString:@"endselect"]) {

                if ([takenBranchStack count] > 0 &&
                    [[takenBranchStack lastObject] unsignedIntegerValue] == pc) {
                    [takenBranchStack removeLastObject];
                }
            } else if ([type isEqualToString:@"endswitch"]) {

                if ([switchContextStack count] > 0) {
                    [switchContextStack removeLastObject];
                }

                if ([takenBranchStack count] > 0 &&
                    [[takenBranchStack lastObject] unsignedIntegerValue] == pc) {
                    [takenBranchStack removeLastObject];
                }
            } else if ([type isEqualToString:@"while"]) {
                NSString *cond = parsed[@"condition"];
                NSString *result = [ExpressionEvaluator evaluate:cond withStore:store];
                BOOL isTrue = (result && [result integerValue] != 0);
                if (!isTrue) {

                    NSNumber *wendPc = whileToDo[@(pc)];
                    if (wendPc) {
                        pc = [wendPc unsignedIntegerValue] + 1;
                        continue;
                    }
                }

            } else if ([type isEqualToString:@"wend"]) {

                NSNumber *whilePc = wendToDo[@(pc)];
                if (whilePc) {
                    pc = [whilePc unsignedIntegerValue];
                    continue;
                }
            } else if ([type isEqualToString:@"do"]) {

            } else if ([type isEqualToString:@"until"]) {
                NSString *cond = parsed[@"condition"];
                NSString *result = [ExpressionEvaluator evaluate:cond withStore:store];
                BOOL isTrue = (result && [result integerValue] != 0);
                if (!isTrue) {

                    NSNumber *doPc = untilToDo[@(pc)];
                    if (doPc) {
                        pc = [doPc unsignedIntegerValue];
                        continue;
                    }
                }

            } else if ([type isEqualToString:@"exitloop"]) {
                NSInteger level = [parsed[@"level"] integerValue];
                if (level < 1) {
                    fprintf(stderr, "Error: ExitLoop level must be >= 1 at line %lu\n", (unsigned long)pc);
                    return 1;
                }

                NSMutableArray *enclosingLoops = [NSMutableArray array];
                for (NSDictionary *loop in allLoops) {
                    NSUInteger header = [loop[@"header"] unsignedIntegerValue];
                    NSUInteger terminator = [loop[@"terminator"] unsignedIntegerValue];
                    if (header < pc && pc < terminator) {
                        [enclosingLoops addObject:loop];
                    }
                }

                [enclosingLoops sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                    return [b[@"header"] compare:a[@"header"]];
                }];

                if (level > (NSInteger)[enclosingLoops count]) {
                    fprintf(stderr, "Error: ExitLoop level %ld exceeds nesting depth %lu at line %lu\n",
                            (long)level, (unsigned long)[enclosingLoops count], (unsigned long)pc);
                    return 1;
                }

                NSDictionary *targetLoop = enclosingLoops[level - 1];

                for (NSInteger i = 0; i < level; i++) {
                    NSDictionary *loop = enclosingLoops[i];
                    if ([loop[@"type"] isEqualToString:@"for"]) {
                        if ([loopStack count] > 0) {
                            NSDictionary *topCtx = [loopStack lastObject];
                            if ([topCtx[@"forPC"] unsignedIntegerValue] == [loop[@"header"] unsignedIntegerValue]) {
                                [loopStack removeLastObject];
                            }
                        }
                    }
                }

                pc = [targetLoop[@"terminator"] unsignedIntegerValue] + 1;
                continue;
            } else if ([type isEqualToString:@"continueloop"]) {
                NSInteger level = [parsed[@"level"] integerValue];
                if (level < 1) {
                    fprintf(stderr, "Error: ContinueLoop level must be >= 1 at line %lu\n", (unsigned long)pc);
                    return 1;
                }

                NSMutableArray *enclosingLoops = [NSMutableArray array];
                for (NSDictionary *loop in allLoops) {
                    NSUInteger header = [loop[@"header"] unsignedIntegerValue];
                    NSUInteger terminator = [loop[@"terminator"] unsignedIntegerValue];
                    if (header < pc && pc < terminator) {
                        [enclosingLoops addObject:loop];
                    }
                }

                [enclosingLoops sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                    return [b[@"header"] compare:a[@"header"]];
                }];

                if (level > (NSInteger)[enclosingLoops count]) {
                    fprintf(stderr, "Error: ContinueLoop level %ld exceeds nesting depth %lu at line %lu\n",
                            (long)level, (unsigned long)[enclosingLoops count], (unsigned long)pc);
                    return 1;
                }

                NSDictionary *targetLoop = enclosingLoops[level - 1];

                for (NSInteger i = 0; i < level - 1; i++) {
                    NSDictionary *loop = enclosingLoops[i];
                    if ([loop[@"type"] isEqualToString:@"for"]) {
                        if ([loopStack count] > 0) {
                            NSDictionary *topCtx = [loopStack lastObject];
                            if ([topCtx[@"forPC"] unsignedIntegerValue] == [loop[@"header"] unsignedIntegerValue]) {
                                [loopStack removeLastObject];
                            }
                        }
                    }
                }

                pc = [targetLoop[@"terminator"] unsignedIntegerValue];
                continue;
            } else if ([type isEqualToString:@"continuecase"]) {

                continueCaseActive = YES;

                if ([takenBranchStack count] > 0) {
                    [takenBranchStack removeLastObject];
                }
            }

            pc++;
        }

        CancelAllAdlibTimers();
        InvokeExitCallbacks(executor.registry);
    }
    return 0;
}
