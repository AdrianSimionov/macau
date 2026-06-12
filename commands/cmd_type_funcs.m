#import "CommandRegistry.h"
#import "variables.h"
#import "evaluator.h"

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

 static NSString *extractVarName(NSString *arg) {
    if (!arg) return nil;

    if ([arg length] >= 2 &&
        [arg characterAtIndex:0] == '"' &&
        [arg characterAtIndex:[arg length] - 1] == '"') {
        return nil;
    }
    if ([arg hasPrefix:@"$"] && [arg length] > 1) {
        return [arg substringFromIndex:1];
    }

    if ([arg length] > 0) {
        unichar first = [arg characterAtIndex:0];
        if ((first >= 'a' && first <= 'z') || (first >= 'A' && first <= 'Z') || first == '_') {

            BOOL isIdent = YES;
            for (NSUInteger i = 0; i < [arg length]; i++) {
                unichar c = [arg characterAtIndex:i];
                if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                      (c >= '0' && c <= '9') || c == '_')) {
                    isIdent = NO;
                    break;
                }
            }
            if (isIdent) return arg;
        }
    }
    return nil;
}

static id rawValue(NSString *arg, VariableStore *store) {
    NSString *varName = extractVarName(arg);
    if (varName) {
        return [store valueForName:varName];
    }
    return nil;
}

static id handleIsArray(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    id val = rawValue(args[0], store);
    return [val isKindOfClass:[NSArray class]] ? @"1" : @"0";
}

static id handleIsInt(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    s = [s stringByReplacingOccurrencesOfString:@" " withString:@""];

    NSScanner *scanner = [NSScanner scannerWithString:s];
    double val;
    if (![scanner scanDouble:&val] || ![scanner isAtEnd]) return @"0";

    return (floor(val) == val) ? @"1" : @"0";
}

static id handleIsFloat(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    if ([s rangeOfString:@"."].location == NSNotFound) return @"0";

    NSScanner *scanner = [NSScanner scannerWithString:s];
    double val;
    if (![scanner scanDouble:&val] || ![scanner isAtEnd]) return @"0";

    return (floor(val) != val) ? @"1" : @"0";
}

static id handleIsString(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSScanner *scanner = [NSScanner scannerWithString:s];
    double val;
    if ([scanner scanDouble:&val] && [scanner isAtEnd]) return @"0";

    NSString *lower = [s lowercaseString];
    if ([lower isEqualToString:@"true"] || [lower isEqualToString:@"false"]) return @"0";

    return @"1";
}

static id handleIsNumber(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSScanner *scanner = [NSScanner scannerWithString:s];
    double val;
    if ([scanner scanDouble:&val] && [scanner isAtEnd]) return @"1";
    return @"0";
}

static id handleIsBool(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    NSString *lower = [s lowercaseString];
    return ([lower isEqualToString:@"true"] || [lower isEqualToString:@"false"]) ? @"1" : @"0";
}

static id handleVarGetType(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"String";

    NSString *varName = extractVarName(args[0]);
    id val;
    if (varName) {
        val = [store valueForName:varName];
    } else {
        val = resolveArg(args[0], store);
    }

    if ([val isKindOfClass:[NSArray class]]) return @"Array";
    if ([val isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)val;
        if ([s length] == 0) return @"String";

        if ([s rangeOfString:@"."].location == NSNotFound) {
            NSScanner *scanner = [NSScanner scannerWithString:s];
            long long intVal;
            if ([scanner scanLongLong:&intVal] && [scanner isAtEnd]) {
                return (intVal > 2147483647LL || intVal < -2147483648LL) ? @"Int64" : @"Int32";
            }
        }

        NSScanner *scanner = [NSScanner scannerWithString:s];
        double doubleVal;
        if ([scanner scanDouble:&doubleVal] && [scanner isAtEnd]) {
            return @"Double";
        }

        return @"String";
    }
    return @"String";
}

static id handleAsc(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";
    return [NSString stringWithFormat:@"%d", (int)[s characterAtIndex:0]];
}

static id handleAscW(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";
    return [NSString stringWithFormat:@"%d", (int)[s characterAtIndex:0]];
}

static id handleChr(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSInteger code = [resolveArg(args[0], store) integerValue];
    if (code < 0 || code > 255) return @"";
    char c = (char)code;
    return [[NSString alloc] initWithBytes:&c length:1 encoding:NSASCIIStringEncoding] ?: @"";
}

static id handleChrW(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSInteger code = [resolveArg(args[0], store) integerValue];
    if (code < 0 || code > 65535) return @"";
    return [NSString stringWithFormat:@"%C", (unichar)code];
}

static id handleStringToASCIIArray(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @[];
    NSString *s = resolveArg(args[0], store);
    NSUInteger len = [s length];
    if (len == 0) return @[];

    NSInteger start = 0;
    NSInteger end = (NSInteger)len - 1;

    if ([args count] >= 2) {
        start = [resolveArg(args[1], store) integerValue];
    }
    if ([args count] >= 3) {
        end = [resolveArg(args[2], store) integerValue];
    }

    if (start < 0) start = 0;
    if (end >= (NSInteger)len) end = (NSInteger)len - 1;
    if (start > end) return @[];

    NSMutableArray *result = [NSMutableArray array];
    for (NSInteger i = start; i <= end; i++) {
        [result addObject:[NSString stringWithFormat:@"%d", (int)[s characterAtIndex:(NSUInteger)i]]];
    }
    return result;
}

static id handleStringFromASCIIArray(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *varName = extractVarName(args[0]);
    NSArray *arr;
    if (varName) {
        id val = [store valueForName:varName];
        if ([val isKindOfClass:[NSArray class]]) {
            arr = (NSArray *)val;
        } else {
            return @"";
        }
    } else {
        return @"";
    }

    NSUInteger len = [arr count];
    if (len == 0) return @"";

    NSInteger start = 0;
    NSInteger end = (NSInteger)len - 1;

    if ([args count] >= 2) {
        start = [resolveArg(args[1], store) integerValue];
    }
    if ([args count] >= 3) {
        end = [resolveArg(args[2], store) integerValue];
    }

    if (start < 0) start = 0;
    if (end >= (NSInteger)len) end = (NSInteger)len - 1;
    if (start > end) return @"";

    NSMutableString *result = [NSMutableString string];
    for (NSInteger i = start; i <= end; i++) {
        id elem = arr[(NSUInteger)i];
        NSInteger code = 0;
        if ([elem isKindOfClass:[NSString class]]) {
            code = [(NSString *)elem integerValue];
        } else if ([elem isKindOfClass:[NSNumber class]]) {
            code = [(NSNumber *)elem integerValue];
        }
        if (code > 0 && code <= 65535) {
            [result appendFormat:@"%C", (unichar)code];
        }
    }
    return result;
}

static id handleString(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";

    NSString *varName = extractVarName(args[0]);
    if (varName) {
        id val = [store valueForName:varName];
        if ([val isKindOfClass:[NSArray class]]) {
            NSArray *arr = (NSArray *)val;
            if ([arr count] > 0 && [arr[0] isKindOfClass:[NSString class]]) {
                return arr[0];
            }
            return @"";
        }
    }

    NSString *s = resolveArg(args[0], store);
    if (!s || [s length] == 0) return @"";

    NSString *lower = [s lowercaseString];
    if ([lower isEqualToString:@"true"] || [lower isEqualToString:@"false"]) {
        return s;
    }

    NSString *trimmed = [s stringByReplacingOccurrencesOfString:@" " withString:@""];
    NSScanner *scanner = [NSScanner scannerWithString:trimmed];
    double val;
    if ([scanner scanDouble:&val] && [scanner isAtEnd]) {
        return [NSString stringWithFormat:@"%g", val];
    }

    return s;
}

static id handleHex(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *s = resolveArg(args[0], store);
    if (!s || [s length] == 0) return @"";

    NSScanner *scanner = [NSScanner scannerWithString:s];
    long long val;
    if (![scanner scanLongLong:&val] || ![scanner isAtEnd]) return @"";

    unsigned int unsignedVal = (unsigned int)val;

    int minLen = 0;
    if ([args count] >= 2) {
        NSInteger len = [resolveArg(args[1], store) integerValue];
        if (len > 0 && len <= 8) {
            minLen = (int)len;
        }
    }

    if (minLen > 0) {
        return [NSString stringWithFormat:@"%0*X", minLen, unsignedVal];
    }
    return [NSString stringWithFormat:@"%X", unsignedVal];
}

static id handleDec(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if (!s || [s length] == 0) return @"0";

    if ([s length] > 2 && ([s hasPrefix:@"0x"] || [s hasPrefix:@"0X"])) {
        s = [s substringFromIndex:2];
    }
    if ([s length] == 0) return @"0";

    char *endptr;
    const char *cstr = [s UTF8String];
    unsigned long long val = strtoull(cstr, &endptr, 16);

    if (endptr == cstr || *endptr != '\0') return @"0";

    return [NSString stringWithFormat:@"%llu", val];
}

static id handleUBound(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"-1";
    NSString *varName = extractVarName(args[0]);
    if (!varName) return @"-1";

    NSInteger size = [store arraySizeForName:varName];
    if (size < 0) return @"-1";

    if ([args count] >= 2) {
        NSInteger dim = [resolveArg(args[1], store) integerValue];
        if (dim == 1) return [NSString stringWithFormat:@"%ld", (long)size];

        if (dim == 2) {
            id val = [store valueForName:varName];
            if ([val isKindOfClass:[NSArray class]] && [(NSArray *)val count] > 0) {
                id inner = ((NSArray *)val)[0];
                if ([inner isKindOfClass:[NSArray class]]) {
                    return [NSString stringWithFormat:@"%lu", (unsigned long)[(NSArray *)inner count]];
                }
            }
            return @"0";
        }
        return @"0";
    }

    return [NSString stringWithFormat:@"%ld", (long)size];
}

static id handleIsDeclared(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *varName = resolveArg(args[0], store);
    if (!varName || [varName length] == 0) return @"0";

    if ([varName hasPrefix:@"$"]) {
        varName = [varName substringFromIndex:1];
    }

    id val = [store valueForName:varName];
    return (val != nil) ? @"1" : @"0";
}

static id handleEval(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *varName = resolveArg(args[0], store);
    if (!varName || [varName length] == 0) return @"0";

    NSString *ref = varName;
    if (![ref hasPrefix:@"$"] && ![ref hasPrefix:@"@"]) {
        ref = [NSString stringWithFormat:@"$%@", varName];
    }

    NSString *resolved = [store resolveVariable:ref];
    return resolved ?: @"0";
}

static id handleAssign(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *varName = resolveArg(args[0], store);
    if (!varName || [varName length] == 0) return @"0";

    if ([varName hasPrefix:@"$"]) {
        varName = [varName substringFromIndex:1];
    }

    NSString *value = resolveArg(args[1], store);
    [store setValue:(value ?: @"") forName:varName];
    return @"1";
}

static id handleExecute(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *expr = args[0];
    if (!expr) return @"0";

    if ([expr length] >= 2 &&
        [expr characterAtIndex:0] == '"' &&
        [expr characterAtIndex:[expr length] - 1] == '"') {
        expr = [expr substringWithRange:NSMakeRange(1, [expr length] - 2)];
    }

    if ([expr length] == 0) return @"0";

    NSString *result = [ExpressionEvaluator evaluate:expr withStore:store];
    return result ?: @"0";
}

static id handleSetError(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSInteger code = [resolveArg(args[0], store) integerValue];
    [store setErrorValue:code];
    return @"0";
}

static id handleSetExtended(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSInteger code = [resolveArg(args[0], store) integerValue];
    [store setExtendedValue:code];
    return @"0";
}

void CmdRegister_TypeFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"IsArray" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsArray(args, store);
    }];
    [registry registerCommand:@"IsInt" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsInt(args, store);
    }];
    [registry registerCommand:@"IsFloat" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsFloat(args, store);
    }];
    [registry registerCommand:@"IsString" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsString(args, store);
    }];
    [registry registerCommand:@"IsNumber" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsNumber(args, store);
    }];
    [registry registerCommand:@"IsBool" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsBool(args, store);
    }];
    [registry registerCommand:@"VarGetType" handler:^id(NSArray *args, VariableStore *store) {
        return handleVarGetType(args, store);
    }];
    [registry registerCommand:@"Asc" handler:^id(NSArray *args, VariableStore *store) {
        return handleAsc(args, store);
    }];
    [registry registerCommand:@"AscW" handler:^id(NSArray *args, VariableStore *store) {
        return handleAscW(args, store);
    }];
    [registry registerCommand:@"Chr" handler:^id(NSArray *args, VariableStore *store) {
        return handleChr(args, store);
    }];
    [registry registerCommand:@"ChrW" handler:^id(NSArray *args, VariableStore *store) {
        return handleChrW(args, store);
    }];
    [registry registerCommand:@"StringToASCIIArray" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringToASCIIArray(args, store);
    }];
    [registry registerCommand:@"StringFromASCIIArray" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringFromASCIIArray(args, store);
    }];
    [registry registerCommand:@"String" handler:^id(NSArray *args, VariableStore *store) {
        return handleString(args, store);
    }];
    [registry registerCommand:@"Hex" handler:^id(NSArray *args, VariableStore *store) {
        return handleHex(args, store);
    }];
    [registry registerCommand:@"Dec" handler:^id(NSArray *args, VariableStore *store) {
        return handleDec(args, store);
    }];
    [registry registerCommand:@"UBound" handler:^id(NSArray *args, VariableStore *store) {
        return handleUBound(args, store);
    }];
    [registry registerCommand:@"IsDeclared" handler:^id(NSArray *args, VariableStore *store) {
        return handleIsDeclared(args, store);
    }];
    [registry registerCommand:@"Eval" handler:^id(NSArray *args, VariableStore *store) {
        return handleEval(args, store);
    }];
    [registry registerCommand:@"Assign" handler:^id(NSArray *args, VariableStore *store) {
        return handleAssign(args, store);
    }];
    [registry registerCommand:@"Execute" handler:^id(NSArray *args, VariableStore *store) {
        return handleExecute(args, store);
    }];
    [registry registerCommand:@"SetError" handler:^id(NSArray *args, VariableStore *store) {
        return handleSetError(args, store);
    }];
    [registry registerCommand:@"SetExtended" handler:^id(NSArray *args, VariableStore *store) {
        return handleSetExtended(args, store);
    }];

    [registry registerCommand:@"Call" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return nil;
        NSString *funcName = resolveArg(args[0], store);
        if (!funcName || [funcName length] == 0) return nil;
        NSMutableArray *params = [NSMutableArray array];
        for (NSUInteger i = 1; i < [args count]; i++) {
            [params addObject:resolveArg(args[i], store) ?: @""];
        }
        return [registry executeCommand:funcName args:params store:store];
    }];
}
