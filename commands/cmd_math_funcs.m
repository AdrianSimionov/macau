#import "CommandRegistry.h"
#import "variables.h"
#import <math.h>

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

static double parseDouble(NSString *s) {
    if (!s || [s length] == 0) return 0.0;

    s = [[s componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
         componentsJoinedByString:@""];
    if ([s length] == 0) return 0.0;

    if ([s length] > 2 && [s characterAtIndex:0] == '0' &&
        ([s characterAtIndex:1] == 'x' || [s characterAtIndex:1] == 'X')) {
        NSScanner *scanner = [NSScanner scannerWithString:s];
        unsigned int hexVal = 0;
        if ([scanner scanHexInt:&hexVal]) {
            return (double)hexVal;
        }
        return 0.0;
    }

    return [s doubleValue];
}

static NSString *formatDouble(double val) {

    double rounded = round(val);
    if (fabs(val - rounded) < 1e-10 && fabs(val) < 1e15) {
        return [NSString stringWithFormat:@"%lld", (long long)rounded];
    }

    return [NSString stringWithFormat:@"%.15g", val];
}

static NSString *formatInteger(double val) {
    return [NSString stringWithFormat:@"%lld", (long long)val];
}

static id handleAbs(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatDouble(fabs(val));
}

static id handleACos(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    if (val < -1.0 || val > 1.0) return @"0";
    return formatDouble(acos(val));
}

static id handleASin(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    if (val < -1.0 || val > 1.0) return @"0";
    return formatDouble(asin(val));
}

static id handleATan(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatDouble(atan(val));
}

static id handleCos(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatDouble(cos(val));
}

static id handleSin(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatDouble(sin(val));
}

static id handleTan(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatDouble(tan(val));
}

static id handleExp(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatDouble(exp(val));
}

static id handleLog(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    if (val <= 0.0) return @"0";
    return formatDouble(log(val));
}

static id handleFloor(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatInteger(floor(val));
}

static id handleCeiling(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    return formatInteger(ceil(val));
}

static id handleRound(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));

    NSInteger places = 0;
    if ([args count] >= 2) {
        places = [resolveArg(args[1], store) integerValue];
    }

    if (places == 0) {
        return formatInteger(round(val));
    }

    double factor = pow(10.0, (double)places);
    double rounded = round(val * factor) / factor;

    if (places > 0) {
        return [NSString stringWithFormat:@"%.*f", (int)places, rounded];
    }

    return formatInteger(rounded);
}

static id handleInt(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *argStr = resolveArg(args[0], store);

    NSInteger flag = 0;
    if ([args count] >= 2) {
        flag = [resolveArg(args[1], store) integerValue];
    }

    double val = parseDouble(argStr);
    long long intVal = (long long)val;

    if (flag == 1) {

        int32_t v32 = (int32_t)intVal;
        return [NSString stringWithFormat:@"%d", v32];
    } else if (flag == 2) {

        return [NSString stringWithFormat:@"%lld", intVal];
    } else {

        if (intVal >= INT32_MIN && intVal <= INT32_MAX) {
            return [NSString stringWithFormat:@"%d", (int32_t)intVal];
        }
        return [NSString stringWithFormat:@"%lld", intVal];
    }
}

static id handleSqrt(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    double val = parseDouble(resolveArg(args[0], store));
    if (val < 0.0) return @"0";
    return formatDouble(sqrt(val));
}

static id handleBitAND(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    uint32_t result = (uint32_t)[resolveArg(args[0], store) integerValue];
    NSUInteger count = [args count];
    if (count > 255) count = 255;
    for (NSUInteger i = 1; i < count; i++) {
        result &= (uint32_t)[resolveArg(args[i], store) integerValue];
    }

    int32_t signedResult = (int32_t)result;
    return [NSString stringWithFormat:@"%d", signedResult];
}

static id handleBitOR(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    uint32_t result = (uint32_t)[resolveArg(args[0], store) integerValue];
    NSUInteger count = [args count];
    if (count > 255) count = 255;
    for (NSUInteger i = 1; i < count; i++) {
        result |= (uint32_t)[resolveArg(args[i], store) integerValue];
    }
    int32_t signedResult = (int32_t)result;
    return [NSString stringWithFormat:@"%d", signedResult];
}

static id handleBitXOR(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    uint32_t result = (uint32_t)[resolveArg(args[0], store) integerValue];
    NSUInteger count = [args count];
    if (count > 255) count = 255;
    for (NSUInteger i = 1; i < count; i++) {
        result ^= (uint32_t)[resolveArg(args[i], store) integerValue];
    }
    int32_t signedResult = (int32_t)result;
    return [NSString stringWithFormat:@"%d", signedResult];
}

static id handleBitNOT(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"-1";
    uint32_t val = (uint32_t)[resolveArg(args[0], store) integerValue];
    int32_t result = (int32_t)(~val);
    return [NSString stringWithFormat:@"%d", result];
}

static id handleBitShift(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";
    int32_t val = (int32_t)[resolveArg(args[0], store) integerValue];
    NSInteger shift = [resolveArg(args[1], store) integerValue];

    uint32_t uval = (uint32_t)val;
    if (shift > 0) {

        if (shift >= 32) return @"0";
        return [NSString stringWithFormat:@"%d", (int32_t)(uval >> shift)];
    } else if (shift < 0) {

        NSInteger absShift = -shift;
        if (absShift >= 32) return @"0";
        return [NSString stringWithFormat:@"%d", (int32_t)(uval << absShift)];
    }
    return [NSString stringWithFormat:@"%d", val];
}

static id handleBitRotate(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    uint32_t val = (uint32_t)[resolveArg(args[0], store) integerValue];

    NSInteger shift = 1;
    if ([args count] >= 2) {
        shift = [resolveArg(args[1], store) integerValue];
    }

    NSString *size = @"W";
    if ([args count] >= 3) {
        size = [resolveArg(args[2], store) uppercaseString];
    }

    int bits;
    uint32_t mask;
    if ([size isEqualToString:@"B"]) {
        bits = 8;
        mask = 0xFF;
    } else if ([size isEqualToString:@"D"]) {
        bits = 32;
        mask = 0xFFFFFFFF;
    } else {

        bits = 16;
        mask = 0xFFFF;
    }

    val &= mask;

    int normalizedShift = (int)(shift % bits);
    if (normalizedShift < 0) normalizedShift += bits;

    uint32_t result = ((val << normalizedShift) | (val >> (bits - normalizedShift))) & mask;

    int32_t signedResult;
    if (bits < 32) {

        if (result & (1u << (bits - 1))) {
            signedResult = (int32_t)(result | ~mask);
        } else {
            signedResult = (int32_t)result;
        }
    } else {
        signedResult = (int32_t)result;
    }
    return [NSString stringWithFormat:@"%d", signedResult];
}

static id handleRandom(NSArray *args, VariableStore *store) {
    double min = 0.0;
    double max = 1.0;
    NSInteger flag = 0;

    if ([args count] == 1) {

        max = parseDouble(resolveArg(args[0], store));
    } else if ([args count] >= 2) {

        min = parseDouble(resolveArg(args[0], store));
        max = parseDouble(resolveArg(args[1], store));
    }
    if ([args count] >= 3) {
        flag = [resolveArg(args[2], store) integerValue];
    }

    if (min > max) {
        double tmp = min;
        min = max;
        max = tmp;
    }

    double r = drand48();
    double result = min + r * (max - min);

    if (flag == 1) {

        long long intResult = (long long)floor(result);

        if ((double)intResult < min) intResult = (long long)min;
        if ((double)intResult > max) intResult = (long long)max;
        return [NSString stringWithFormat:@"%lld", intResult];
    }

    return formatDouble(result);
}

static id handleSRandom(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    long seed = (long)[resolveArg(args[0], store) integerValue];
    srand48(seed);
    return @"";
}

static id handleNumber(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *argStr = resolveArg(args[0], store);

    NSInteger flag = 0;
    if ([args count] >= 2) {
        flag = [resolveArg(args[1], store) integerValue];
    }

    double val = parseDouble(argStr);

    if (flag == 1) {

        int32_t v32 = (int32_t)(long long)val;
        return [NSString stringWithFormat:@"%d", v32];
    } else if (flag == 2) {

        long long v64 = (long long)val;
        return [NSString stringWithFormat:@"%lld", v64];
    } else if (flag == 3) {

        return formatDouble(val);
    }

    if (val == (double)(long long)val && fabs(val) < 1e15) {
        long long intVal = (long long)val;
        if (intVal >= INT32_MIN && intVal <= INT32_MAX) {
            return [NSString stringWithFormat:@"%d", (int32_t)intVal];
        }
        return [NSString stringWithFormat:@"%lld", intVal];
    }
    return formatDouble(val);
}

void CmdRegister_MathFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"Abs" handler:^id(NSArray *args, VariableStore *store) {
        return handleAbs(args, store);
    }];
    [registry registerCommand:@"ACos" handler:^id(NSArray *args, VariableStore *store) {
        return handleACos(args, store);
    }];
    [registry registerCommand:@"ASin" handler:^id(NSArray *args, VariableStore *store) {
        return handleASin(args, store);
    }];
    [registry registerCommand:@"ATan" handler:^id(NSArray *args, VariableStore *store) {
        return handleATan(args, store);
    }];
    [registry registerCommand:@"Cos" handler:^id(NSArray *args, VariableStore *store) {
        return handleCos(args, store);
    }];
    [registry registerCommand:@"Sin" handler:^id(NSArray *args, VariableStore *store) {
        return handleSin(args, store);
    }];
    [registry registerCommand:@"Tan" handler:^id(NSArray *args, VariableStore *store) {
        return handleTan(args, store);
    }];
    [registry registerCommand:@"Exp" handler:^id(NSArray *args, VariableStore *store) {
        return handleExp(args, store);
    }];
    [registry registerCommand:@"Log" handler:^id(NSArray *args, VariableStore *store) {
        return handleLog(args, store);
    }];
    [registry registerCommand:@"Floor" handler:^id(NSArray *args, VariableStore *store) {
        return handleFloor(args, store);
    }];
    [registry registerCommand:@"Ceiling" handler:^id(NSArray *args, VariableStore *store) {
        return handleCeiling(args, store);
    }];
    [registry registerCommand:@"Round" handler:^id(NSArray *args, VariableStore *store) {
        return handleRound(args, store);
    }];
    [registry registerCommand:@"Int" handler:^id(NSArray *args, VariableStore *store) {
        return handleInt(args, store);
    }];
    [registry registerCommand:@"Sqrt" handler:^id(NSArray *args, VariableStore *store) {
        return handleSqrt(args, store);
    }];
    [registry registerCommand:@"BitAND" handler:^id(NSArray *args, VariableStore *store) {
        return handleBitAND(args, store);
    }];
    [registry registerCommand:@"BitOR" handler:^id(NSArray *args, VariableStore *store) {
        return handleBitOR(args, store);
    }];
    [registry registerCommand:@"BitXOR" handler:^id(NSArray *args, VariableStore *store) {
        return handleBitXOR(args, store);
    }];
    [registry registerCommand:@"BitNOT" handler:^id(NSArray *args, VariableStore *store) {
        return handleBitNOT(args, store);
    }];
    [registry registerCommand:@"BitShift" handler:^id(NSArray *args, VariableStore *store) {
        return handleBitShift(args, store);
    }];
    [registry registerCommand:@"BitRotate" handler:^id(NSArray *args, VariableStore *store) {
        return handleBitRotate(args, store);
    }];
    [registry registerCommand:@"Random" handler:^id(NSArray *args, VariableStore *store) {
        return handleRandom(args, store);
    }];
    [registry registerCommand:@"SRandom" handler:^id(NSArray *args, VariableStore *store) {
        return handleSRandom(args, store);
    }];
    [registry registerCommand:@"Number" handler:^id(NSArray *args, VariableStore *store) {
        return handleNumber(args, store);
    }];
}
