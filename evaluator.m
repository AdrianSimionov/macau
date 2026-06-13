#import "evaluator.h"
#import "variables.h"
#import "lexer.h"
#import "commands.h"

@implementation ExpressionEvaluator

+ (NSString *)evaluate:(NSString *)expression withStore:(VariableStore *)store {
    CommandExecutor *exec = store.commandExecutor;
    return [self evaluate:expression withStore:store executor:exec];
}

+ (NSString *)evaluate:(NSString *)expression withStore:(VariableStore *)store executor:(CommandExecutor *)executor {
    if (!expression || [expression length] == 0) return nil;

    NSString *trimmed = [expression stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceCharacterSet]];

    if ([trimmed length] == 0) return trimmed;

    if ([trimmed rangeOfString:@"$"].location == NSNotFound &&
        [trimmed rangeOfString:@"+"].location == NSNotFound &&
        [trimmed rangeOfString:@"-"].location == NSNotFound &&
        [trimmed rangeOfString:@"*"].location == NSNotFound &&
        [trimmed rangeOfString:@"/"].location == NSNotFound &&
        [trimmed rangeOfString:@"^"].location == NSNotFound &&
        [trimmed rangeOfString:@"&"].location == NSNotFound &&
        [trimmed rangeOfString:@"="].location == NSNotFound &&
        [trimmed rangeOfString:@"<"].location == NSNotFound &&
        [trimmed rangeOfString:@">"].location == NSNotFound &&
        [trimmed rangeOfString:@"("].location == NSNotFound &&
        [trimmed rangeOfString:@"?"].location == NSNotFound &&
        [trimmed rangeOfString:@":"].location == NSNotFound &&
        [trimmed rangeOfString:@"\""].location == NSNotFound) {
        NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
        BOOL isNumber = ([trimmed length] > 0);
        for (NSUInteger i = 0; i < [trimmed length]; i++) {
            if (![digits characterIsMember:[trimmed characterAtIndex:i]]) {
                isNumber = NO;
                break;
            }
        }
        if (isNumber) return trimmed;
    }

    NSArray *tokens = [Lexer tokenizeExpression:trimmed];
    if (!tokens || [tokens count] == 0) return trimmed;

    for (Token *tok in tokens) {
        if (tok.type == AToken_PLUSEQ || tok.type == AToken_MINUSEQ ||
            tok.type == AToken_MULEQ || tok.type == AToken_DIVEQ ||
            tok.type == AToken_AMPEQ) return nil;
    }

    NSUInteger pos = 0;
    NSString *result = [self parseTernary:tokens pos:&pos store:store executor:executor];

    return result ?: trimmed;
}

+ (NSString *)parseTernary:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *condition = [self parseOr:tokens pos:pos store:store executor:executor];
    if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_QUESTION) {
        (*pos)++;
        NSString *trueBranch = [self parseOr:tokens pos:pos store:store executor:executor];
        if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_COLON) {
            (*pos)++;
        }
        NSString *falseBranch = [self parseOr:tokens pos:pos store:store executor:executor];
        return ([condition integerValue] != 0) ? trueBranch : falseBranch;
    }
    return condition;
}

+ (NSString *)parseOr:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *left = [self parseAnd:tokens pos:pos store:store executor:executor];
    while (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_OR) {
        (*pos)++;
        if ([left integerValue] != 0) {
            [self parseAnd:tokens pos:pos store:store executor:executor];
            return @"1";
        }
        NSString *right = [self parseAnd:tokens pos:pos store:store executor:executor];
        left = ([left integerValue] || [right integerValue]) ? @"1" : @"0";
    }
    return left;
}

+ (NSString *)parseAnd:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *left = [self parseNot:tokens pos:pos store:store executor:executor];
    while (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_AND) {
        (*pos)++;
        if ([left integerValue] == 0) {
            [self parseNot:tokens pos:pos store:store executor:executor];
            return @"0";
        }
        NSString *right = [self parseNot:tokens pos:pos store:store executor:executor];
        left = ([left integerValue] && [right integerValue]) ? @"1" : @"0";
    }
    return left;
}

+ (NSString *)parseNot:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_NOT) {
        (*pos)++;
        NSString *operand = [self parseNot:tokens pos:pos store:store executor:executor];
        return ([operand integerValue] == 0) ? @"1" : @"0";
    }
    return [self parseComparison:tokens pos:pos store:store executor:executor];
}

+ (NSString *)parseComparison:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *left = [self parseConcat:tokens pos:pos store:store executor:executor];
    if (*pos < [tokens count]) {
        ATokenType type = ((Token *)tokens[*pos]).type;
        if (type == AToken_EQEQ || type == AToken_EQ || type == AToken_NE ||
            type == AToken_LT || type == AToken_GT || type == AToken_LTE || type == AToken_GTE) {
            ATokenType op = type;
            (*pos)++;
            NSString *right = [self parseConcat:tokens pos:pos store:store executor:executor];
            if (op == AToken_EQEQ) return [left isEqualToString:right] ? @"1" : @"0";
            if (op == AToken_EQ) return ([left caseInsensitiveCompare:right] == NSOrderedSame) ? @"1" : @"0";
            if (op == AToken_NE) return ([left caseInsensitiveCompare:right] != NSOrderedSame) ? @"1" : @"0";
            if (op == AToken_LT) return ([left doubleValue] < [right doubleValue]) ? @"1" : @"0";
            if (op == AToken_GT) return ([left doubleValue] > [right doubleValue]) ? @"1" : @"0";
            if (op == AToken_LTE) return ([left doubleValue] <= [right doubleValue]) ? @"1" : @"0";
            if (op == AToken_GTE) return ([left doubleValue] >= [right doubleValue]) ? @"1" : @"0";
        }
    }
    return left;
}

+ (NSString *)parseConcat:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *left = [self parseAdd:tokens pos:pos store:store executor:executor];
    while (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_AMP) {
        (*pos)++;
        NSString *right = [self parseAdd:tokens pos:pos store:store executor:executor];
        left = [NSString stringWithFormat:@"%@%@", left ?: @"", right ?: @""];
    }
    return left;
}

+ (NSString *)parseAdd:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *left = [self parseMul:tokens pos:pos store:store executor:executor];
    while (*pos < [tokens count] &&
           (((Token *)tokens[*pos]).type == AToken_PLUS || ((Token *)tokens[*pos]).type == AToken_MINUS)) {
        ATokenType op = ((Token *)tokens[*pos]).type;
        (*pos)++;
        NSString *right = [self parseMul:tokens pos:pos store:store executor:executor];
        double l = [left doubleValue];
        double r = [right doubleValue];
        double result = (op == AToken_PLUS) ? (l + r) : (l - r);
        left = (result == (double)(long long)result) ? [NSString stringWithFormat:@"%lld", (long long)result] : [NSString stringWithFormat:@"%g", result];
    }
    return left;
}

+ (NSString *)parseMul:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *left = [self parsePow:tokens pos:pos store:store executor:executor];
    while (*pos < [tokens count]) {
        ATokenType t = ((Token *)tokens[*pos]).type;
        if (t != AToken_MULTIPLY && t != AToken_DIVIDE && t != AToken_MOD) break;
        ATokenType op = t;
        (*pos)++;
        NSString *right = [self parsePow:tokens pos:pos store:store executor:executor];
        double l = [left doubleValue];
        double r = [right doubleValue];
        double result = 0.0;
        if (op == AToken_MULTIPLY) {
            result = l * r;
        } else if (op == AToken_DIVIDE) {
            result = (r != 0.0) ? (l / r) : 0.0;
        } else {
            result = (r != 0.0) ? fmod(l, r) : 0.0;
        }
        left = (result == (double)(long long)result) ? [NSString stringWithFormat:@"%lld", (long long)result] : [NSString stringWithFormat:@"%g", result];
    }
    return left;
}

+ (NSString *)parsePow:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    NSString *base = [self parseUnary:tokens pos:pos store:store executor:executor];
    if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_POWER) {
        (*pos)++;
        NSString *exponent = [self parsePow:tokens pos:pos store:store executor:executor];
        double b = [base doubleValue];
        double e = [exponent doubleValue];
        double result = pow(b, e);
        return (result == (double)(long long)result) ? [NSString stringWithFormat:@"%lld", (long long)result] : [NSString stringWithFormat:@"%g", result];
    }
    return base;
}

+ (NSString *)parseUnary:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {

    if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_MINUS) {
        (*pos)++;
        NSString *operand = [self parsePrimary:tokens pos:pos store:store executor:executor];
        double val = [operand doubleValue];
        if (val == (double)(long long)val && val != 0.0) {
            return [NSString stringWithFormat:@"%lld", (long long)(-val)];
        }
        return [NSString stringWithFormat:@"%g", -val];
    }

    if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_PLUS) {
        (*pos)++;
    }
    return [self parsePrimary:tokens pos:pos store:store executor:executor];
}

+ (NSString *)parsePrimary:(NSArray *)tokens pos:(NSUInteger *)pos store:(VariableStore *)store executor:(CommandExecutor *)executor {
    if (*pos >= [tokens count]) return @"0";

    Token *tok = tokens[*pos];

    if (tok.type == AToken_NUMBER) {
        (*pos)++;
        double d = [tok.value doubleValue];
        if (d == (double)(long long)d) {
            return [NSString stringWithFormat:@"%lld", (long long)d];
        }
        return tok.value;
    }
    if (tok.type == AToken_STRING) {
        (*pos)++;
        return tok.value;
    }
    if (tok.type == AToken_TRUE) {
        (*pos)++;
        return @"1";
    }
    if (tok.type == AToken_FALSE) {
        (*pos)++;
        return @"0";
    }
    if (tok.type == AToken_DEFAULT) {
        (*pos)++;
        return @"0";
    }
    if (tok.type == AToken_NULL) {
        (*pos)++;
        return @"";
    }
    if (tok.type == AToken_VARIABLE) {
        (*pos)++;
        NSString *varName = tok.value;

        if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_LBRACKET) {
            (*pos)++;
            NSString *indexExpr = [self parseOr:tokens pos:pos store:store executor:executor];
            if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_RBRACKET) {
                (*pos)++;
            }
            NSString *baseName = [varName substringFromIndex:1];

            if ([indexExpr length] >= 2 &&
                [indexExpr characterAtIndex:0] == '"' &&
                [indexExpr characterAtIndex:[indexExpr length] - 1] == '"') {
                NSString *key = [indexExpr substringWithRange:NSMakeRange(1, [indexExpr length] - 2)];
                id mapVal = [store mapValueForKeyPath:key inMap:baseName];
                if (mapVal) {
                    if ([mapVal isKindOfClass:[NSString class]]) return mapVal;
                    if ([mapVal isKindOfClass:[NSNumber class]]) return [mapVal stringValue];
                }
                return @"";
            }

            NSInteger idx = [indexExpr integerValue];
            NSString *elem = [store arrayElementAtIndex:(NSUInteger)idx forName:baseName];
            if (elem) return elem;

            id mapVal = [store mapValueForKeyPath:indexExpr inMap:baseName];
            if (mapVal) {
                if ([mapVal isKindOfClass:[NSString class]]) return mapVal;
                if ([mapVal isKindOfClass:[NSNumber class]]) return [mapVal stringValue];
            }
            return @"0";
        }

        if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_DOT) {
            NSMutableString *fullRef = [NSMutableString stringWithString:varName];
            while (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_DOT) {
                (*pos)++;
                if (*pos < [tokens count]) {
                    Token *keyTok = (Token *)tokens[*pos];
                    if (keyTok.type == AToken_UNKNOWN || keyTok.type == AToken_VARIABLE) {
                        [fullRef appendFormat:@".%@", keyTok.value];
                        (*pos)++;
                    }
                }
            }
            NSString *resolved = [store resolveVariable:fullRef];
            return resolved ?: @"0";
        }

        NSString *resolved = [store resolveVariable:varName];
        return resolved ?: @"0";
    }
    if (tok.type == AToken_LPAREN) {
        (*pos)++;
        NSString *result = [self parseTernary:tokens pos:pos store:store executor:executor];
        if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_RPAREN) {
            (*pos)++;
        }
        return result;
    }
    if (tok.type == AToken_NOT) {
        (*pos)++;
        NSString *operand = [self parsePrimary:tokens pos:pos store:store executor:executor];
        return ([operand integerValue] == 0) ? @"1" : @"0";
    }

    if (tok.type == AToken_UNKNOWN && *pos + 1 < [tokens count] &&
        ((Token *)tokens[*pos + 1]).type == AToken_LPAREN) {
        NSString *funcName = tok.value;
        (*pos)++;
        (*pos)++;

        NSMutableArray *args = [NSMutableArray array];
        NSMutableArray *currentArg = [NSMutableArray array];
        NSInteger parenDepth = 1;
        while (*pos < [tokens count] && parenDepth > 0) {
            Token *argTok = tokens[*pos];
            if (argTok.type == AToken_LPAREN) {
                parenDepth++;
                [currentArg addObject:argTok];
            } else if (argTok.type == AToken_RPAREN) {
                parenDepth--;
                if (parenDepth == 0) break;
                [currentArg addObject:argTok];
            } else if (argTok.type == AToken_COMMA && parenDepth == 1) {
                if ([currentArg count] > 0) {

                    if ([currentArg count] == 1 && ((Token *)currentArg[0]).type == AToken_VARIABLE) {
                        [args addObject:((Token *)currentArg[0]).value];
                    } else {
                        NSString *argStr = [self _reconstructExpression:currentArg];
                        NSString *evaluated = [self evaluate:argStr withStore:store executor:executor];
                        [args addObject:(evaluated ?: argStr)];
                    }
                }
                currentArg = [NSMutableArray array];
            } else {
                [currentArg addObject:argTok];
            }
            (*pos)++;
        }

        if (*pos < [tokens count] && ((Token *)tokens[*pos]).type == AToken_RPAREN) {
            (*pos)++;
        }

        if ([currentArg count] > 0) {
            if ([currentArg count] == 1 && ((Token *)currentArg[0]).type == AToken_VARIABLE) {
                [args addObject:((Token *)currentArg[0]).value];
            } else {
                NSString *argStr = [self _reconstructExpression:currentArg];
                NSString *evaluated = [self evaluate:argStr withStore:store executor:executor];
                [args addObject:(evaluated ?: argStr)];
            }
        }

        if (executor) {
            NSDictionary *cmdParsed = @{
                @"type": @"command",
                @"name": funcName,
                @"args": args
            };
            id result = [executor executeParsed:cmdParsed withStore:store];
            if (result) {
                if ([result isKindOfClass:[NSString class]]) return result;
                if ([result isKindOfClass:[NSArray class]]) {
                    NSArray *arr = (NSArray *)result;
                    if ([arr count] > 0 && [arr[0] isKindOfClass:[NSString class]]) {
                        return arr[0];
                    }
                }
                return [result description];
            }
        }

        return @"0";
    }

    return @"0";
}

+ (NSString *)_reconstructExpression:(NSArray *)tokens {
    NSMutableString *result = [NSMutableString string];
    for (NSUInteger i = 0; i < [tokens count]; i++) {
        Token *tok = tokens[i];
        if (i > 0) [result appendString:@" "];
        if (tok.type == AToken_STRING) {
            [result appendFormat:@"\"%@\"", tok.value];
        } else {
            [result appendString:tok.value];
        }
    }
    return result;
}

@end
