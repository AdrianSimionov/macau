#import "CommandRegistry.h"
#import "variables.h"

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

static id handleStringLen(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    return [NSString stringWithFormat:@"%lu", (unsigned long)[s length]];
}

static id handleStringMid(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"";
    NSString *s = resolveArg(args[0], store);
    NSInteger start = [resolveArg(args[1], store) integerValue];
    NSUInteger len = [s length];

    if (start < 1) start = 1;
    if ((NSUInteger)start > len) return @"";

    NSUInteger startIndex = (NSUInteger)(start - 1);

    if ([args count] >= 3) {
        NSInteger count = [resolveArg(args[2], store) integerValue];
        if (count < 0) count = 0;
        NSUInteger remaining = len - startIndex;
        NSUInteger take = ((NSUInteger)count < remaining) ? (NSUInteger)count : remaining;
        return [s substringWithRange:NSMakeRange(startIndex, take)];
    }

    return [s substringFromIndex:startIndex];
}

static id handleStringLeft(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"";
    NSString *s = resolveArg(args[0], store);
    NSInteger count = [resolveArg(args[1], store) integerValue];
    if (count < 0) count = 0;
    NSUInteger len = [s length];
    NSUInteger take = ((NSUInteger)count < len) ? (NSUInteger)count : len;
    return [s substringToIndex:take];
}

static id handleStringRight(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"";
    NSString *s = resolveArg(args[0], store);
    NSInteger count = [resolveArg(args[1], store) integerValue];
    if (count < 0) count = 0;
    NSUInteger len = [s length];
    NSUInteger take = ((NSUInteger)count < len) ? (NSUInteger)count : len;
    return [s substringFromIndex:len - take];
}

static id handleStringUpper(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    return [resolveArg(args[0], store) uppercaseString];
}

static id handleStringLower(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    return [resolveArg(args[0], store) lowercaseString];
}

static id handleStringReplace(NSArray *args, VariableStore *store) {
    if ([args count] < 3) {
        return ([args count] >= 1) ? resolveArg(args[0], store) : @"";
    }
    NSString *source = resolveArg(args[0], store);
    NSString *search = resolveArg(args[1], store);
    NSString *replacement = resolveArg(args[2], store);

    NSInteger count = 0;
    NSInteger casesense = 0;

    if ([args count] >= 4) {
        count = [resolveArg(args[3], store) integerValue];
    }
    if ([args count] >= 5) {
        casesense = [resolveArg(args[4], store) integerValue];
    }

    NSStringCompareOptions opts = 0;
    if (casesense == 0 || casesense == 2) {
        opts |= NSCaseInsensitiveSearch;
    }

    NSMutableString *result = [source mutableCopy];

    if (count == 0) {

        [result replaceOccurrencesOfString:search
                                withString:replacement
                                   options:opts
                                     range:NSMakeRange(0, [result length])];
    } else {

        NSInteger replaced = 0;
        NSUInteger searchLen = [search length];
        if (searchLen == 0) return result;

        NSRange searchRange = NSMakeRange(0, [result length]);
        while (replaced < count && searchRange.location < [result length]) {
            NSRange found = [result rangeOfString:search options:opts range:searchRange];
            if (found.location == NSNotFound) break;
            [result replaceCharactersInRange:found withString:replacement];
            replaced++;

            NSUInteger newLoc = found.location + [replacement length];
            searchRange = NSMakeRange(newLoc, [result length] - newLoc);
        }
    }

    return result;
}

static id handleStringInStr(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *source = resolveArg(args[0], store);
    NSString *substring = resolveArg(args[1], store);

    NSInteger casesense = 0;
    NSInteger occurrence = 1;

    if ([args count] >= 3) {
        casesense = [resolveArg(args[2], store) integerValue];
    }
    if ([args count] >= 4) {
        occurrence = [resolveArg(args[3], store) integerValue];
    }
    if (occurrence < 1) occurrence = 1;

    NSStringCompareOptions opts = 0;
    if (casesense == 0) {
        opts |= NSCaseInsensitiveSearch;
    }

    NSUInteger subLen = [substring length];
    if (subLen == 0 || [source length] == 0) return @"0";

    NSInteger found_count = 0;
    NSRange searchRange = NSMakeRange(0, [source length]);

    while (searchRange.location < [source length]) {
        NSRange found = [source rangeOfString:substring options:opts range:searchRange];
        if (found.location == NSNotFound) break;
        found_count++;
        if (found_count == occurrence) {

            return [NSString stringWithFormat:@"%lu", (unsigned long)(found.location + 1)];
        }

        NSUInteger newLoc = found.location + subLen;
        searchRange = NSMakeRange(newLoc, [source length] - newLoc);
    }

    return @"0";
}

static id handleStringSplit(NSArray *args, VariableStore *store) {
    if ([args count] < 2) {
        if ([args count] >= 1) return @[resolveArg(args[0], store)];
        return @[];
    }
    NSString *source = resolveArg(args[0], store);
    NSString *delimiter = resolveArg(args[1], store);

    if ([delimiter length] == 0) return @[source];

    NSArray *parts = [source componentsSeparatedByString:delimiter];
    return parts;
}

static id handleStringStripWS(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return ([args count] >= 1) ? resolveArg(args[0], store) : @"";
    NSString *s = resolveArg(args[0], store);
    NSInteger flag = [resolveArg(args[1], store) integerValue];

    NSMutableString *result = [s mutableCopy];

    if (flag == 4) {

        [result replaceOccurrencesOfString:@" " withString:@"" options:0 range:NSMakeRange(0, [result length])];
        return result;
    }

    NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];

    if (flag == 1 || flag == 3) {

        NSUInteger i = 0;
        while (i < [result length] && [ws characterIsMember:[result characterAtIndex:i]]) i++;
        if (i > 0) [result deleteCharactersInRange:NSMakeRange(0, i)];
    }

    if (flag == 2 || flag == 3) {

        NSInteger i = (NSInteger)[result length] - 1;
        while (i >= 0 && [ws characterIsMember:[result characterAtIndex:(NSUInteger)i]]) i--;
        if (i < (NSInteger)[result length] - 1) {
            [result deleteCharactersInRange:NSMakeRange((NSUInteger)(i + 1), [result length] - (NSUInteger)(i + 1))];
        }
    }

    return result;
}

static id handleStringTrimLeft(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return ([args count] >= 1) ? resolveArg(args[0], store) : @"";
    NSString *s = resolveArg(args[0], store);
    NSInteger count = [resolveArg(args[1], store) integerValue];
    if (count < 0) count = 0;
    NSUInteger len = [s length];
    NSUInteger trim = ((NSUInteger)count < len) ? (NSUInteger)count : len;
    return [s substringFromIndex:trim];
}

static id handleStringTrimRight(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return ([args count] >= 1) ? resolveArg(args[0], store) : @"";
    NSString *s = resolveArg(args[0], store);
    NSInteger count = [resolveArg(args[1], store) integerValue];
    if (count < 0) count = 0;
    NSUInteger len = [s length];
    NSUInteger trim = ((NSUInteger)count < len) ? (NSUInteger)count : len;
    return [s substringToIndex:len - trim];
}

static id handleStringCompare(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *s1 = resolveArg(args[0], store);
    NSString *s2 = resolveArg(args[1], store);

    NSInteger casesense = 0;
    if ([args count] >= 3) {
        casesense = [resolveArg(args[2], store) integerValue];
    }

    NSComparisonResult result;
    if (casesense == 1) {
        result = [s1 compare:s2];
    } else {
        result = [s1 caseInsensitiveCompare:s2];
    }

    if (result == NSOrderedSame) return @"0";
    if (result == NSOrderedAscending) return @"-1";
    return @"1";
}

static id handleStringReverse(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *s = resolveArg(args[0], store);
    NSUInteger len = [s length];
    if (len == 0) return @"";

    NSMutableString *reversed = [NSMutableString stringWithCapacity:len];
    for (NSInteger i = (NSInteger)len - 1; i >= 0; i--) {
        [reversed appendFormat:@"%C", [s characterAtIndex:(NSUInteger)i]];
    }
    return reversed;
}

static NSString *expandRegexTemplate(NSString *tmpl, NSString *source, NSTextCheckingResult *match) {
    NSMutableString *result = [NSMutableString string];
    NSUInteger len = [tmpl length];
    NSUInteger i = 0;
    while (i < len) {
        unichar c = [tmpl characterAtIndex:i];
        if (c == '$' && i + 1 < len) {
            unichar next = [tmpl characterAtIndex:i + 1];
            if (next >= '0' && next <= '9') {
                NSUInteger group = next - '0';
                if (group < match.numberOfRanges) {
                    NSRange r = [match rangeAtIndex:group];
                    if (r.location != NSNotFound) {
                        [result appendString:[source substringWithRange:r]];
                    }
                }
                i += 2;
                continue;
            } else if (next == '$') {
                [result appendString:@"$"];
                i += 2;
                continue;
            }
        }
        [result appendFormat:@"%C", c];
        i++;
    }
    return result;
}

static id handleStringFormat(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *fmt = resolveArg(args[0], store);

    NSMutableArray *strArgs = [NSMutableArray array];
    for (NSUInteger ai = 1; ai < [args count]; ai++) {
        [strArgs addObject:resolveArg(args[ai], store)];
    }

    NSMutableString *result = [NSMutableString string];
    NSUInteger len = [fmt length];
    NSUInteger i = 0;
    NSUInteger argIdx = 0;

    while (i < len) {
        unichar c = [fmt characterAtIndex:i];

        if (c != '%') {
            [result appendFormat:@"%C", c];
            i++;
            continue;
        }

        i++;
        if (i >= len) break;

        c = [fmt characterAtIndex:i];
        if (c == '%') {
            [result appendString:@"%"];
            i++;
            continue;
        }

        NSMutableString *spec = [NSMutableString string];

        while (i < len) {
            c = [fmt characterAtIndex:i];
            if (c == '-' || c == '+' || c == ' ' || c == '0' || c == '#') {
                [spec appendFormat:@"%C", c];
                i++;
            } else break;
        }

        while (i < len) {
            c = [fmt characterAtIndex:i];
            if (c >= '0' && c <= '9') {
                [spec appendFormat:@"%C", c];
                i++;
            } else break;
        }

        if (i < len && [fmt characterAtIndex:i] == '.') {
            [spec appendString:@"."];
            i++;
            while (i < len) {
                c = [fmt characterAtIndex:i];
                if (c >= '0' && c <= '9') {
                    [spec appendFormat:@"%C", c];
                    i++;
                } else break;
            }
        }

        while (i < len) {
            c = [fmt characterAtIndex:i];
            if (c == 'h' || c == 'l' || c == 'L' || c == 'q' ||
                c == 'j' || c == 'z' || c == 't') {
                i++;
            } else break;
        }

        if (i >= len) break;
        c = [fmt characterAtIndex:i];
        i++;

        NSString *argStr = (argIdx < [strArgs count]) ? strArgs[argIdx] : @"0";
        argIdx++;

        NSString *piece;
        switch (c) {
            case 'd': case 'i': {
                long val = [argStr integerValue];
                NSString *nsFmt = [NSString stringWithFormat:@"%%%@ld", spec];
                piece = [NSString stringWithFormat:nsFmt, val];
                break;
            }
            case 'u': case 'x': case 'X': case 'o': {
                unsigned long val = (unsigned long)[argStr integerValue];
                NSString *nsFmt = [NSString stringWithFormat:@"%%%@l%C", spec, c];
                piece = [NSString stringWithFormat:nsFmt, val];
                break;
            }
            case 'f': case 'F': {
                double val = [argStr doubleValue];
                NSString *nsFmt = [NSString stringWithFormat:@"%%%@f", spec];
                piece = [NSString stringWithFormat:nsFmt, val];
                break;
            }
            case 'e': case 'E': case 'g': case 'G': case 'a': case 'A': {
                double val = [argStr doubleValue];
                NSString *nsFmt = [NSString stringWithFormat:@"%%%@%C", spec, c];
                piece = [NSString stringWithFormat:nsFmt, val];
                break;
            }
            case 's': {
                NSString *argVal = argStr;

                BOOL leftAlign = NO;
                NSString *numPart = spec;
                if ([numPart hasPrefix:@"-"]) {
                    leftAlign = YES;
                    numPart = [numPart substringFromIndex:1];
                }

                NSRange dotPos = [numPart rangeOfString:@"."];
                if (dotPos.location != NSNotFound) {
                    NSString *precStr = [numPart substringFromIndex:dotPos.location + 1];
                    NSInteger prec = [precStr integerValue];
                    if (prec >= 0 && prec < (NSInteger)[argVal length]) {
                        argVal = [argVal substringToIndex:prec];
                    }
                    numPart = [numPart substringToIndex:dotPos.location];
                }
                NSInteger width = [numPart integerValue];

                if (width > 0 && (NSInteger)[argVal length] < width) {
                    NSInteger pad = width - [argVal length];
                    NSMutableString *padded = [NSMutableString string];
                    if (leftAlign) {
                        [padded appendString:argVal];
                        for (NSInteger p = 0; p < pad; p++) [padded appendString:@" "];
                    } else {
                        for (NSInteger p = 0; p < pad; p++) [padded appendString:@" "];
                        [padded appendString:argVal];
                    }
                    piece = padded;
                } else {
                    piece = argVal;
                }
                break;
            }
            case 'c': {
                unichar ch = (unichar)[argStr integerValue];
                NSString *nsFmt = [NSString stringWithFormat:@"%%%@C", spec];
                piece = [NSString stringWithFormat:nsFmt, ch];
                break;
            }
            default:
                piece = [NSString stringWithFormat:@"%%%@%C", spec, c];
                break;
        }

        [result appendString:piece];
    }

    return result;
}

static id handleStringRegExp(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    NSString *source = resolveArg(args[0], store);
    NSString *pattern = resolveArg(args[1], store);

    NSInteger flag = 0;
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    NSInteger count = 0;
    if ([args count] >= 4) {
        count = [resolveArg(args[3], store) integerValue];
    }

    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
        options:NSRegularExpressionCaseInsensitive error:&error];
    if (!regex) return (flag == 0) ? @"0" : @[];

    NSArray *matches = [regex matchesInString:source options:0
        range:NSMakeRange(0, [source length])];

    if (flag == 0) {
        return ([matches count] > 0) ? @"1" : @"0";
    }

    NSMutableArray *results = [NSMutableArray array];
    for (NSTextCheckingResult *match in matches) {
        if (count > 0 && (NSInteger)[results count] >= count) break;
        [results addObject:[source substringWithRange:match.range]];
    }
    return results;
}

static id handleStringRegExpReplace(NSArray *args, VariableStore *store) {
    if ([args count] < 3) {
        return ([args count] >= 1) ? resolveArg(args[0], store) : @"";
    }
    NSString *source = resolveArg(args[0], store);
    NSString *pattern = resolveArg(args[1], store);
    NSString *replacement = resolveArg(args[2], store);

    NSInteger count = 0;
    if ([args count] >= 4) {
        count = [resolveArg(args[3], store) integerValue];
    }

    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
        options:0 error:&error];
    if (!regex) return source;

    if (count == 0) {
        return [regex stringByReplacingMatchesInString:source
            options:0 range:NSMakeRange(0, [source length]) withTemplate:replacement];
    }

    NSArray *matches = [regex matchesInString:source options:0
        range:NSMakeRange(0, [source length])];
    NSMutableString *result = [NSMutableString string];
    NSUInteger lastEnd = 0;
    NSInteger replaced = 0;

    for (NSTextCheckingResult *match in matches) {
        if (replaced >= count) break;
        [result appendString:[source substringWithRange:
            NSMakeRange(lastEnd, match.range.location - lastEnd)]];
        [result appendString:expandRegexTemplate(replacement, source, match)];
        lastEnd = match.range.location + match.range.length;
        replaced++;
    }
    [result appendString:[source substringFromIndex:lastEnd]];
    return result;
}

static id handleStringIsInt(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSUInteger start = 0;
    unichar first = [s characterAtIndex:0];
    if (first == '-' || first == '+') {
        start = 1;
        if ([s length] == 1) return @"0";
    }

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    for (NSUInteger i = start; i < [s length]; i++) {
        if (![digits characterIsMember:[s characterAtIndex:i]]) return @"0";
    }
    return @"1";
}

static id handleStringIsFloat(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    if ([s rangeOfString:@"."].location == NSNotFound &&
        [s rangeOfString:@"e" options:NSCaseInsensitiveSearch].location == NSNotFound) {
        return @"0";
    }

    NSScanner *scanner = [NSScanner scannerWithString:s];
    double val;
    if ([scanner scanDouble:&val] && [scanner isAtEnd]) {
        return @"1";
    }
    return @"0";
}

static id handleStringIsAlpha(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSCharacterSet *alpha = [NSCharacterSet letterCharacterSet];
    for (NSUInteger i = 0; i < [s length]; i++) {
        if (![alpha characterIsMember:[s characterAtIndex:i]]) return @"0";
    }
    return @"1";
}

static id handleStringIsDigit(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    for (NSUInteger i = 0; i < [s length]; i++) {
        if (![digits characterIsMember:[s characterAtIndex:i]]) return @"0";
    }
    return @"1";
}

static id handleStringIsLower(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    BOOL hasLetter = NO;
    for (NSUInteger i = 0; i < [s length]; i++) {
        unichar c = [s characterAtIndex:i];
        if ([[NSCharacterSet letterCharacterSet] characterIsMember:c]) {
            hasLetter = YES;
            if ([[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:c]) return @"0";
        }
    }
    return hasLetter ? @"1" : @"0";
}

static id handleStringIsUpper(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    BOOL hasLetter = NO;
    for (NSUInteger i = 0; i < [s length]; i++) {
        unichar c = [s characterAtIndex:i];
        if ([[NSCharacterSet letterCharacterSet] characterIsMember:c]) {
            hasLetter = YES;
            if ([[NSCharacterSet lowercaseLetterCharacterSet] characterIsMember:c]) return @"0";
        }
    }
    return hasLetter ? @"1" : @"0";
}

static id handleStringIsSpace(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
    for (NSUInteger i = 0; i < [s length]; i++) {
        if (![ws characterIsMember:[s characterAtIndex:i]]) return @"0";
    }
    return @"1";
}

static id handleStringIsAlNum(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSCharacterSet *alnum = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger i = 0; i < [s length]; i++) {
        if (![alnum characterIsMember:[s characterAtIndex:i]]) return @"0";
    }
    return @"1";
}

static id handleStringIsASCII(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    for (NSUInteger i = 0; i < [s length]; i++) {
        if ([s characterAtIndex:i] > 127) return @"0";
    }
    return @"1";
}

static id handleStringAddCR(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *s = resolveArg(args[0], store);
    NSUInteger len = [s length];
    if (len == 0) return @"";

    NSMutableString *result = [NSMutableString stringWithCapacity:len];
    NSUInteger i = 0;
    while (i < len) {
        unichar c = [s characterAtIndex:i];

        if (c == '\\' && i + 1 < len && [s characterAtIndex:i + 1] == 'n') {

            NSUInteger resultLen = [result length];
            if (resultLen >= 2 &&
                [result characterAtIndex:resultLen - 2] == '\\' &&
                [result characterAtIndex:resultLen - 1] == 'r') {

                [result appendFormat:@"\\n"];
                i += 2;
            } else {

                [result appendFormat:@"\\r\\n"];
                i += 2;
            }
        } else {
            [result appendFormat:@"%C", c];
            i++;
        }
    }
    return result;
}

static id handleStringIsXDigit(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *s = resolveArg(args[0], store);
    if ([s length] == 0) return @"0";

    NSCharacterSet *hexDigits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEFabcdef"];
    for (NSUInteger i = 0; i < [s length]; i++) {
        if (![hexDigits characterIsMember:[s characterAtIndex:i]]) return @"0";
    }
    return @"1";
}

static id handleStringStripCR(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *s = resolveArg(args[0], store);
    return [s stringByReplacingOccurrencesOfString:@"\r" withString:@""];
}

void CmdRegister_StringFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"StringLen" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringLen(args, store);
    }];
    [registry registerCommand:@"StringMid" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringMid(args, store);
    }];
    [registry registerCommand:@"StringLeft" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringLeft(args, store);
    }];
    [registry registerCommand:@"StringRight" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringRight(args, store);
    }];
    [registry registerCommand:@"StringUpper" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringUpper(args, store);
    }];
    [registry registerCommand:@"StringLower" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringLower(args, store);
    }];
    [registry registerCommand:@"StringReplace" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringReplace(args, store);
    }];
    [registry registerCommand:@"StringInStr" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringInStr(args, store);
    }];
    [registry registerCommand:@"StringSplit" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringSplit(args, store);
    }];
    [registry registerCommand:@"StringStripWS" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringStripWS(args, store);
    }];
    [registry registerCommand:@"StringTrimLeft" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringTrimLeft(args, store);
    }];
    [registry registerCommand:@"StringTrimRight" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringTrimRight(args, store);
    }];
    [registry registerCommand:@"StringCompare" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringCompare(args, store);
    }];
    [registry registerCommand:@"StringReverse" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringReverse(args, store);
    }];
    [registry registerCommand:@"StringFormat" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringFormat(args, store);
    }];
    [registry registerCommand:@"StringRegExp" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringRegExp(args, store);
    }];
    [registry registerCommand:@"StringRegExpReplace" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringRegExpReplace(args, store);
    }];
    [registry registerCommand:@"StringIsInt" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsInt(args, store);
    }];
    [registry registerCommand:@"StringIsFloat" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsFloat(args, store);
    }];
    [registry registerCommand:@"StringIsAlpha" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsAlpha(args, store);
    }];
    [registry registerCommand:@"StringIsDigit" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsDigit(args, store);
    }];
    [registry registerCommand:@"StringIsLower" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsLower(args, store);
    }];
    [registry registerCommand:@"StringIsUpper" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsUpper(args, store);
    }];
    [registry registerCommand:@"StringIsSpace" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsSpace(args, store);
    }];
    [registry registerCommand:@"StringIsAlNum" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsAlNum(args, store);
    }];
    [registry registerCommand:@"StringIsASCII" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsASCII(args, store);
    }];
    [registry registerCommand:@"StringAddCR" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringAddCR(args, store);
    }];
    [registry registerCommand:@"StringIsXDigit" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringIsXDigit(args, store);
    }];
    [registry registerCommand:@"StringStripCR" handler:^id(NSArray *args, VariableStore *store) {
        return handleStringStripCR(args, store);
    }];
}
