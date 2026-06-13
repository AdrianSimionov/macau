#import "CommandRegistry.h"
#import "variables.h"
#import <string.h>

static NSString *stripQuotes(NSString *s) {
    if ([s length] >= 2 &&
        [s characterAtIndex:0] == '"' &&
        [s characterAtIndex:[s length] - 1] == '"') {
        return [s substringWithRange:NSMakeRange(1, [s length] - 2)];
    }
    return s;
}

static NSString *resolveArgValue(NSString *arg, VariableStore *store) {
    if (!arg) return @"";
    NSString *s = stripQuotes(arg);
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

static NSString *hexStringFromData(NSData *data) {
    const unsigned char *bytes = [data bytes];
    NSMutableString *hex = [NSMutableString stringWithString:@"0x"];
    for (NSUInteger i = 0; i < [data length]; i++) {
        [hex appendFormat:@"%02X", bytes[i]];
    }
    return hex;
}

static NSData *dataFromHexString(NSString *hex) {
    NSString *clean = stripQuotes(hex);
    if ([clean hasPrefix:@"0x"] || [clean hasPrefix:@"0X"]) {
        clean = [clean substringFromIndex:2];
    }

    clean = [clean stringByReplacingOccurrencesOfString:@" " withString:@""];
    if ([clean length] % 2 != 0) {
        clean = [@"0" stringByAppendingString:clean];
    }
    NSMutableData *data = [NSMutableData dataWithCapacity:[clean length] / 2];
    for (NSUInteger i = 0; i < [clean length]; i += 2) {
        unsigned int byte;
        NSScanner *scanner = [NSScanner scannerWithString:[clean substringWithRange:NSMakeRange(i, 2)]];
        [scanner scanHexInt:&byte];
        unsigned char b = (unsigned char)byte;
        [data appendBytes:&b length:1];
    }
    return data;
}

void CmdRegister_BinaryFuncs(CommandRegistry *registry) {

    [registry registerCommand:@"binary" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0x";
        NSString *input = resolveArgValue(args[0], store);

        if ([input hasPrefix:@"0x"] || [input hasPrefix:@"0X"]) {
            return input;
        }

        NSData *data = [input dataUsingEncoding:NSUTF8StringEncoding];
        return hexStringFromData(data);
    }];

    [registry registerCommand:@"binarytostring" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"";
        NSString *hex = resolveArgValue(args[0], store);
        NSData *data = dataFromHexString(hex);
        return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    }];

    [registry registerCommand:@"stringtobinary" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0x";
        NSString *input = resolveArgValue(args[0], store);
        NSInteger flag = ([args count] >= 2) ? [args[1] integerValue] : 1;
        NSStringEncoding encoding;
        switch (flag) {
            case 2:  encoding = NSUTF16LittleEndianStringEncoding; break;
            case 3:  encoding = NSUTF16BigEndianStringEncoding; break;
            case 4:  encoding = NSUTF32StringEncoding; break;
            default: encoding = NSUTF8StringEncoding; break;
        }
        NSData *data = [input dataUsingEncoding:encoding];
        if (!data) return @"0x";
        return hexStringFromData(data);
    }];

    [registry registerCommand:@"binarylen" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0";
        NSString *hex = stripQuotes(args[0]);
        if (![hex hasPrefix:@"0x"] && ![hex hasPrefix:@"0X"]) return @"0";
        NSString *clean = [hex substringFromIndex:2];
        clean = [clean stringByReplacingOccurrencesOfString:@" " withString:@""];
        return [NSString stringWithFormat:@"%lu", (unsigned long)([clean length] / 2)];
    }];

    [registry registerCommand:@"binarymid" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0x";
        NSString *hex = resolveArgValue(args[0], store);
        NSData *data = dataFromHexString(hex);
        NSInteger start = [args[1] integerValue] - 1;
        NSInteger count = ([args count] >= 3) ? [args[2] integerValue] : (NSInteger)[data length] - start;
        if (start < 0) start = 0;
        if (count < 0) count = 0;
        if (start >= (NSInteger)[data length]) return @"0x";
        if (start + count > (NSInteger)[data length]) count = (NSInteger)[data length] - start;
        NSRange range = NSMakeRange((NSUInteger)start, (NSUInteger)count);
        NSData *sub = [data subdataWithRange:range];
        return hexStringFromData(sub);
    }];

    [registry registerCommand:@"binarycompare" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0";
        NSData *d1 = dataFromHexString(resolveArgValue(args[0], store));
        NSData *d2 = dataFromHexString(resolveArgValue(args[1], store));
        NSUInteger len1 = [d1 length];
        NSUInteger len2 = [d2 length];
        NSUInteger minLen = MIN(len1, len2);
        int cmp = memcmp([d1 bytes], [d2 bytes], minLen);
        if (cmp != 0) return [NSString stringWithFormat:@"%d", cmp > 0 ? 1 : -1];
        if (len1 == len2) return @"0";
        return [NSString stringWithFormat:@"%d", len1 > len2 ? 1 : -1];
    }];

    [registry registerCommand:@"binaryand" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0x";
        NSData *d1 = dataFromHexString(resolveArgValue(args[0], store));
        NSData *d2 = dataFromHexString(resolveArgValue(args[1], store));
        NSUInteger len = MIN([d1 length], [d2 length]);
        const unsigned char *b1 = [d1 bytes];
        const unsigned char *b2 = [d2 bytes];
        NSMutableData *result = [NSMutableData dataWithLength:len];
        unsigned char *out = [result mutableBytes];
        for (NSUInteger i = 0; i < len; i++) {
            out[i] = b1[i] & b2[i];
        }
        return hexStringFromData(result);
    }];

    [registry registerCommand:@"binaryor" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0x";
        NSData *d1 = dataFromHexString(resolveArgValue(args[0], store));
        NSData *d2 = dataFromHexString(resolveArgValue(args[1], store));
        NSUInteger len = MAX([d1 length], [d2 length]);
        NSMutableData *result = [NSMutableData dataWithLength:len];
        unsigned char *out = [result mutableBytes];
        const unsigned char *b1 = [d1 bytes];
        const unsigned char *b2 = [d2 bytes];
        for (NSUInteger i = 0; i < len; i++) {
            unsigned char c1 = (i < [d1 length]) ? b1[i] : 0;
            unsigned char c2 = (i < [d2 length]) ? b2[i] : 0;
            out[i] = c1 | c2;
        }
        return hexStringFromData(result);
    }];

    [registry registerCommand:@"binaryxor" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 2) return @"0x";
        NSData *d1 = dataFromHexString(resolveArgValue(args[0], store));
        NSData *d2 = dataFromHexString(resolveArgValue(args[1], store));
        NSUInteger len = MAX([d1 length], [d2 length]);
        NSMutableData *result = [NSMutableData dataWithLength:len];
        unsigned char *out = [result mutableBytes];
        const unsigned char *b1 = [d1 bytes];
        const unsigned char *b2 = [d2 bytes];
        for (NSUInteger i = 0; i < len; i++) {
            unsigned char c1 = (i < [d1 length]) ? b1[i] : 0;
            unsigned char c2 = (i < [d2 length]) ? b2[i] : 0;
            out[i] = c1 ^ c2;
        }
        return hexStringFromData(result);
    }];

    [registry registerCommand:@"binarynot" handler:^id(NSArray *args, VariableStore *store) {
        if ([args count] < 1) return @"0x";
        NSData *data = dataFromHexString(resolveArgValue(args[0], store));
        NSUInteger len = [data length];
        const unsigned char *bytes = [data bytes];
        NSMutableData *result = [NSMutableData dataWithLength:len];
        unsigned char *out = [result mutableBytes];
        for (NSUInteger i = 0; i < len; i++) {
            out[i] = ~bytes[i];
        }
        return hexStringFromData(result);
    }];
}
