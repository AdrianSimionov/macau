#import "parser.h"
#import "lexer.h"

@implementation ScriptParser

- (NSDictionary *)parseLine:(NSString *)line {
    if (!line) line = @"";
    NSArray *tokens = [Lexer tokenizeExpression:line];
    return [self parseLineTokens:tokens];
}

- (NSString *)reconstructExpression:(NSArray *)tokens {
    NSMutableString *result = [NSMutableString string];
    for (NSUInteger i = 0; i < [tokens count]; i++) {
        Token *tok = tokens[i];

        if (i > 0) {
            Token *prev = tokens[i - 1];
            if (tok.type == AToken_LBRACKET || tok.type == AToken_RBRACKET) {

            } else if (prev.type == AToken_LBRACKET) {

            } else {
                [result appendString:@" "];
            }
        }
        if (tok.type == AToken_STRING) {
            [result appendFormat:@"\"%@\"", tok.value];
        } else {
            [result appendString:tok.value];
        }
    }
    return result;
}

- (NSString *)_processArgTokens:(NSArray *)argTokens {
    Token *single = (Token *)argTokens[0];
    if ([argTokens count] == 1 && single.type == AToken_STRING) {
        return [NSString stringWithFormat:@"\"%@\"", single.value];
    }
    return [self reconstructExpression:argTokens];
}

- (NSDictionary *)parseLineTokens:(NSArray *)tokens {
    if ([tokens count] == 0) return @{ @"type": @"empty" };

    Token *first = (Token *)tokens[0];

    if (first.type == AToken_COMMENT) return @{ @"type": @"comment" };

    if (first.type == AToken_NEXT) return @{ @"type": @"next" };

    if (first.type == AToken_EXITLOOP) {
        NSInteger level = 1;
        if ([tokens count] >= 2) {
            Token *arg = (Token *)tokens[1];
            if (arg.type == AToken_NUMBER) {
                level = [arg.value integerValue];
            }
        }
        return @{ @"type": @"exitloop", @"level": @(level) };
    }

    if (first.type == AToken_CONTINUELOOP) {
        NSInteger level = 1;
        if ([tokens count] >= 2) {
            Token *arg = (Token *)tokens[1];
            if (arg.type == AToken_NUMBER) {
                level = [arg.value integerValue];
            }
        }
        return @{ @"type": @"continueloop", @"level": @(level) };
    }

    if (first.type == AToken_CONTINUECASE) {
        return @{ @"type": @"continuecase" };
    }

    if (first.type == AToken_FUNC && [tokens count] >= 2) {
        Token *nameTok = (Token *)tokens[1];
        if (nameTok.type == AToken_UNKNOWN || nameTok.type == AToken_VARIABLE) {
            NSString *funcName = nameTok.value;
            NSMutableArray *params = [NSMutableArray array];

            if ([tokens count] >= 3 && ((Token *)tokens[2]).type == AToken_LPAREN) {

                NSMutableArray *current = [NSMutableArray array];
                for (NSUInteger i = 3; i < [tokens count]; i++) {
                    Token *t = (Token *)tokens[i];
                    if (t.type == AToken_RPAREN) break;
                    if (t.type == AToken_COMMA) {
                        if ([current count] > 0) {
                            Token *param = (Token *)current[0];
                            if (param.type == AToken_VARIABLE) {
                                [params addObject:[param.value substringFromIndex:1]];
                            }
                        }
                        current = [NSMutableArray array];
                    } else {
                        [current addObject:t];
                    }
                }
                if ([current count] > 0) {
                    Token *param = (Token *)current[0];
                    if (param.type == AToken_VARIABLE) {
                        [params addObject:[param.value substringFromIndex:1]];
                    }
                }
            }
            return @{ @"type": @"func", @"name": funcName, @"params": params };
        }
    }

    if (first.type == AToken_ENDFUNC) {
        return @{ @"type": @"endfunc" };
    }

    if (first.type == AToken_RETURN) {
        if ([tokens count] > 1) {
            NSArray *exprTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
            NSString *expression = [self reconstructExpression:exprTokens];
            return @{ @"type": @"return", @"expression": expression };
        }
        return @{ @"type": @"return", @"expression": @"" };
    }

    if (first.type == AToken_WITH && [tokens count] > 1) {
        NSArray *exprTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
        NSString *expression = [self reconstructExpression:exprTokens];
        return @{ @"type": @"with", @"expression": expression };
    }

    if (first.type == AToken_ENDWITH) {
        return @{ @"type": @"endwith" };
    }

    if (first.type == AToken_DOT && [tokens count] >= 2) {
        Token *keyTok = (Token *)tokens[1];
        if (keyTok.type == AToken_UNKNOWN || keyTok.type == AToken_VARIABLE) {
            NSString *key = keyTok.value;
            if ([tokens count] >= 4 && ((Token *)tokens[2]).type == AToken_EQ) {
                NSArray *exprTokens = [tokens subarrayWithRange:NSMakeRange(3, [tokens count] - 3)];
                NSString *expression = [self reconstructExpression:exprTokens];
                return @{ @"type": @"with_dot_assign", @"key": key, @"expression": expression };
            }

            return @{ @"type": @"with_dot_access", @"key": key };
        }
    }

    if (first.type == AToken_IF) {

        NSUInteger thenIdx = NSNotFound;
        for (NSUInteger i = 1; i < [tokens count]; i++) {
            if (((Token *)tokens[i]).type == AToken_THEN) { thenIdx = i; break; }
        }

        if (thenIdx != NSNotFound && thenIdx >= 2) {
            NSArray *condTokens = [tokens subarrayWithRange:NSMakeRange(1, thenIdx - 1)];
            NSString *condition = [self reconstructExpression:condTokens];

            if (thenIdx == [tokens count] - 1) {

                return @{ @"type": @"if", @"condition": condition };
            } else {

                NSArray *stmtTokens = [tokens subarrayWithRange:NSMakeRange(thenIdx + 1, [tokens count] - thenIdx - 1)];
                NSDictionary *stmt = [self parseLineTokens:stmtTokens];
                return @{ @"type": @"if_inline", @"condition": condition, @"statement": stmt };
            }
        }
    }
    if (first.type == AToken_ELSEIF) {
        Token *last = (Token *)tokens[[tokens count] - 1];
        if (last.type == AToken_THEN && [tokens count] > 2) {
            NSArray *condTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 2)];
            NSString *condition = [self reconstructExpression:condTokens];
            return @{ @"type": @"elseif", @"condition": condition };
        }
    }
    if (first.type == AToken_ELSE && [tokens count] == 1) {
        return @{ @"type": @"else" };
    }
    if (first.type == AToken_ENDIF && [tokens count] == 1) {
        return @{ @"type": @"endif" };
    }

    if (first.type == AToken_SELECT && [tokens count] == 1) {
        return @{ @"type": @"select" };
    }

    if (first.type == AToken_ENDSELECT && [tokens count] == 1) {
        return @{ @"type": @"endselect" };
    }

    if (first.type == AToken_SWITCH && [tokens count] > 1) {
        NSArray *exprTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
        NSString *expression = [self reconstructExpression:exprTokens];
        return @{ @"type": @"switch", @"expression": expression };
    }

    if (first.type == AToken_ENDSWITCH && [tokens count] == 1) {
        return @{ @"type": @"endswitch" };
    }

    if (first.type == AToken_CASE && [tokens count] >= 2 && ((Token *)tokens[1]).type == AToken_ELSE) {
        return @{ @"type": @"case_else" };
    }

    if (first.type == AToken_CASE && [tokens count] > 1) {
        NSArray *caseTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];

        NSMutableArray *criteria = [NSMutableArray array];
        NSMutableArray *current = [NSMutableArray array];
        for (Token *tok in caseTokens) {
            if (tok.type == AToken_COMMA) {
                if ([current count] > 0) {
                    [criteria addObject:[current copy]];
                }
                current = [NSMutableArray array];
            } else {
                [current addObject:tok];
            }
        }
        if ([current count] > 0) {
            [criteria addObject:[current copy]];
        }

        BOOL hasRange = NO;
        for (NSArray *crit in criteria) {
            for (Token *tok in crit) {
                if (tok.type == AToken_TO) { hasRange = YES; break; }
            }
            if (hasRange) break;
        }

        if ([criteria count] == 1 && !hasRange) {

            NSString *expression = [self reconstructExpression:criteria[0]];
            return @{ @"type": @"case", @"expression": expression };
        }

        NSMutableArray *values = [NSMutableArray array];
        for (NSArray *crit in criteria) {

            NSUInteger toIdx = NSNotFound;
            for (NSUInteger i = 0; i < [crit count]; i++) {
                if (((Token *)crit[i]).type == AToken_TO) { toIdx = i; break; }
            }
            if (toIdx != NSNotFound) {
                NSArray *fromToks = [crit subarrayWithRange:NSMakeRange(0, toIdx)];
                NSArray *toToks = [crit subarrayWithRange:NSMakeRange(toIdx + 1, [crit count] - toIdx - 1)];
                NSString *from = [self reconstructExpression:fromToks];
                NSString *to = [self reconstructExpression:toToks];
                [values addObject:@{ @"type": @"range", @"from": from, @"to": to }];
            } else {
                NSString *val = [self reconstructExpression:crit];
                [values addObject:@{ @"type": @"value", @"value": val }];
            }
        }
        return @{ @"type": @"case", @"values": values };
    }

    if (first.type == AToken_WHILE) {
        NSArray *condTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
        NSString *condition = [self reconstructExpression:condTokens];
        return @{ @"type": @"while", @"condition": condition };
    }

    if (first.type == AToken_WEND) {
        return @{ @"type": @"wend" };
    }

    if (first.type == AToken_DO) {
        return @{ @"type": @"do" };
    }

    if (first.type == AToken_UNTIL) {
        NSArray *condTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
        NSString *condition = [self reconstructExpression:condTokens];
        return @{ @"type": @"until", @"condition": condition };
    }

    if (first.type == AToken_FOR) {
        Token *tok1 = (Token *)tokens[1];
        Token *tok2 = (Token *)tokens[2];
        if ([tokens count] >= 4 && tok1.type == AToken_VARIABLE) {
            if (tok2.type == AToken_IN) {
                Token *tok3 = (Token *)tokens[3];
                NSString *var = [tok1.value substringFromIndex:1];
                NSString *arr = [tok3.value substringFromIndex:1];
                return @{ @"type": @"for_in", @"var": var, @"array": arr };
            }
            if (tok2.type == AToken_EQ) {
                NSString *var = [tok1.value substringFromIndex:1];

                NSUInteger toIdx = NSNotFound;
                for (NSUInteger i = 3; i < [tokens count]; i++) {
                    if (((Token *)tokens[i]).type == AToken_TO) { toIdx = i; break; }
                }
                if (toIdx != NSNotFound) {
                    NSArray *startToks = [tokens subarrayWithRange:NSMakeRange(3, toIdx - 3)];
                    NSString *start = [self reconstructExpression:startToks];

                    NSUInteger stepIdx = NSNotFound;
                    for (NSUInteger i = toIdx + 1; i < [tokens count]; i++) {
                        if (((Token *)tokens[i]).type == AToken_STEP) { stepIdx = i; break; }
                    }

                    NSString *stop;
                    NSString *step = @"1";

                    if (stepIdx != NSNotFound) {
                        NSArray *stopToks = [tokens subarrayWithRange:NSMakeRange(toIdx + 1, stepIdx - toIdx - 1)];
                        stop = [self reconstructExpression:stopToks];
                        NSArray *stepToks = [tokens subarrayWithRange:NSMakeRange(stepIdx + 1, [tokens count] - stepIdx - 1)];
                        step = [self reconstructExpression:stepToks];
                    } else {
                        NSArray *stopToks = [tokens subarrayWithRange:NSMakeRange(toIdx + 1, [tokens count] - toIdx - 1)];
                        stop = [self reconstructExpression:stopToks];
                    }

                    return @{
                        @"type": @"for_to",
                        @"var": var,
                        @"start": start,
                        @"stop": stop,
                        @"step": step
                    };
                }
            }
        }
        return @{ @"type": @"unknown" };
    }

    if (first.type == AToken_DIM) {
        Token *tok1 = (Token *)tokens[1];
        if ([tokens count] >= 2 && tok1.type == AToken_VARIABLE) {
            NSString *varRef = tok1.value;
            if ([varRef length] > 1 && [varRef characterAtIndex:0] == '$') {
                NSRange bracketOpen = [varRef rangeOfString:@"["];
                NSRange bracketClose = [varRef rangeOfString:@"]"];
                if (bracketOpen.location != NSNotFound && bracketClose.location != NSNotFound &&
                    bracketClose.location > bracketOpen.location) {
                    NSString *name = [varRef substringWithRange:NSMakeRange(1, bracketOpen.location - 1)];
                    NSString *sizeStr = [varRef substringWithRange:
                                         NSMakeRange(bracketOpen.location + 1,
                                                     bracketClose.location - bracketOpen.location - 1)];
                    NSUInteger size = (NSUInteger)[sizeStr integerValue];

                    NSString *afterFirst = [varRef substringFromIndex:bracketClose.location + 1];
                    if ([afterFirst length] > 0 && [afterFirst characterAtIndex:0] == '[') {
                        NSRange bracketClose2 = [afterFirst rangeOfString:@"]"];
                        if (bracketClose2.location != NSNotFound) {
                            NSString *size2Str = [afterFirst substringWithRange:NSMakeRange(1, bracketClose2.location - 1)];
                            NSUInteger size2 = (NSUInteger)[size2Str integerValue];
                            return @{ @"type": @"dim_2d", @"name": name, @"rows": @(size), @"cols": @(size2) };
                        }
                    }

                    return @{ @"type": @"dim", @"name": name, @"size": @(size) };
                }
            }
        }
        return @{ @"type": @"unknown" };
    }

    if (first.type == AToken_LOCAL || first.type == AToken_GLOBAL || first.type == AToken_STATIC) {
        NSArray *declTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
        NSArray *declarations = [self splitByComma:declTokens];

        if ([declarations count] == 1) {
            return [self parseSingleDeclaration:declarations[0]];
        }

        NSMutableArray *assignments = [NSMutableArray array];
        for (NSArray *decl in declarations) {
            [assignments addObject:[self parseSingleDeclaration:decl]];
        }
        return @{ @"type": @"multi_decl", @"scope": [first.value lowercaseString], @"assignments": assignments };
    }

    if (first.type == AToken_CONST) {
        NSArray *declTokens = [tokens subarrayWithRange:NSMakeRange(1, [tokens count] - 1)];
        NSArray *declarations = [self splitByComma:declTokens];

        if ([declarations count] == 1) {
            return [self parseSingleConstDeclaration:declarations[0]];
        }

        NSMutableArray *assignments = [NSMutableArray array];
        for (NSArray *decl in declarations) {
            [assignments addObject:[self parseSingleConstDeclaration:decl]];
        }
        return @{ @"type": @"multi_decl", @"scope": @"const", @"assignments": assignments };
    }

    if (first.type == AToken_ENUM) {
        return [self parseEnumDeclaration:tokens];
    }

    if (first.type == AToken_REDIM) {
        if ([tokens count] < 2) return @{ @"type": @"unknown" };
        Token *varTok = (Token *)tokens[1];
        if (varTok.type == AToken_VARIABLE) {
            NSString *varRef = varTok.value;
            if ([varRef length] > 1 && [varRef characterAtIndex:0] == '$') {
                NSRange bracketOpen = [varRef rangeOfString:@"["];
                NSRange bracketClose = [varRef rangeOfString:@"]"];
                if (bracketOpen.location != NSNotFound && bracketClose.location != NSNotFound &&
                    bracketClose.location > bracketOpen.location) {
                    NSString *name = [varRef substringWithRange:NSMakeRange(1, bracketOpen.location - 1)];
                    NSString *sizeStr = [varRef substringWithRange:
                                         NSMakeRange(bracketOpen.location + 1,
                                                     bracketClose.location - bracketOpen.location - 1)];
                    NSUInteger size = (NSUInteger)[sizeStr integerValue];

                    NSString *afterFirst = [varRef substringFromIndex:bracketClose.location + 1];
                    if ([afterFirst length] > 0 && [afterFirst characterAtIndex:0] == '[') {
                        NSRange bracketClose2 = [afterFirst rangeOfString:@"]"];
                        if (bracketClose2.location != NSNotFound) {
                            NSString *size2Str = [afterFirst substringWithRange:NSMakeRange(1, bracketClose2.location - 1)];
                            NSUInteger size2 = (NSUInteger)[size2Str integerValue];
                            return @{ @"type": @"redim_2d", @"name": name, @"rows": @(size), @"cols": @(size2) };
                        }
                    }

                    return @{ @"type": @"redim", @"name": name, @"size": @(size) };
                }
            }
        }
        return @{ @"type": @"unknown" };
    }

    if (first.type == AToken_VARIABLE && [tokens count] >= 2) {
        Token *op = (Token *)tokens[1];

        if (op.type == AToken_DOT && [tokens count] >= 3) {
            NSString *baseVar = [first.value substringFromIndex:1];
            Token *keyTok = (Token *)tokens[2];
            if ((keyTok.type == AToken_UNKNOWN || keyTok.type == AToken_VARIABLE) && [tokens count] >= 4) {
                Token *dotOp = (Token *)tokens[3];
                if (dotOp.type == AToken_EQ) {
                    NSString *varName = [NSString stringWithFormat:@"%@.%@", baseVar, keyTok.value];
                    NSArray *rhsTokens = [tokens subarrayWithRange:NSMakeRange(4, [tokens count] - 4)];
                    NSString *value = [self reconstructExpression:rhsTokens];
                    return @{ @"type": @"assignment", @"name": varName, @"value": value };
                }
            }
        }

        if (op.type == AToken_LBRACKET) {

            NSInteger bracketDepth = 1;
            NSUInteger closeIdx = NSNotFound;
            for (NSUInteger i = 2; i < [tokens count]; i++) {
                ATokenType t = ((Token *)tokens[i]).type;
                if (t == AToken_LBRACKET) bracketDepth++;
                if (t == AToken_RBRACKET) {
                    bracketDepth--;
                    if (bracketDepth == 0) { closeIdx = i; break; }
                }
            }
            if (closeIdx != NSNotFound && closeIdx + 1 < [tokens count] &&
                ((Token *)tokens[closeIdx + 1]).type == AToken_EQ) {
                NSString *baseVar = [first.value substringFromIndex:1];
                NSArray *indexTokens = [tokens subarrayWithRange:NSMakeRange(2, closeIdx - 2)];
                NSString *indexExpr = [self reconstructExpression:indexTokens];
                NSArray *rhsTokens = [tokens subarrayWithRange:NSMakeRange(closeIdx + 2, [tokens count] - closeIdx - 2)];
                NSString *value = [self reconstructExpression:rhsTokens];
                return @{
                    @"type": @"bracket_assign",
                    @"name": baseVar,
                    @"index": indexExpr,
                    @"value": value
                };
            }
        }

        if (op.type == AToken_EQ) {
            NSString *varName = [first.value substringFromIndex:1];
            NSArray *rhsTokens = [tokens subarrayWithRange:NSMakeRange(2, [tokens count] - 2)];

            if ([rhsTokens count] == 2 &&
                ((Token *)rhsTokens[0]).type == AToken_LBRACKET &&
                ((Token *)rhsTokens[1]).type == AToken_RBRACKET) {
                return @{ @"type": @"map_decl", @"name": varName };
            }

            if ([rhsTokens count] > 0 && ((Token *)rhsTokens[0]).type == AToken_LBRACKET) {
                NSInteger bracketDepth = 0;
                NSUInteger rBracketIdx = NSNotFound;
                for (NSUInteger i = 0; i < [rhsTokens count]; i++) {
                    if (((Token *)rhsTokens[i]).type == AToken_LBRACKET) bracketDepth++;
                    if (((Token *)rhsTokens[i]).type == AToken_RBRACKET) {
                        bracketDepth--;
                        if (bracketDepth == 0) { rBracketIdx = i; break; }
                    }
                }
                if (rBracketIdx != NSNotFound && rBracketIdx > 1) {
                    NSArray *innerTokens = [rhsTokens subarrayWithRange:NSMakeRange(1, rBracketIdx - 1)];
                    NSArray *valueGroups = [self splitByComma:innerTokens];
                    NSMutableArray *values = [NSMutableArray array];
                    for (NSArray *group in valueGroups) {
                        [values addObject:[self reconstructExpression:group]];
                    }
                    return @{ @"type": @"inline_array", @"name": varName, @"values": values };
                }
            }

            NSString *value = [self reconstructExpression:rhsTokens];
            return @{ @"type": @"assignment", @"name": varName, @"value": value };
        }

        if (op.type == AToken_PLUSEQ || op.type == AToken_MINUSEQ ||
            op.type == AToken_MULEQ || op.type == AToken_DIVEQ ||
            op.type == AToken_AMPEQ) {
            NSString *varName = [first.value substringFromIndex:1];
            NSString *compoundOp;
            switch (op.type) {
                case AToken_PLUSEQ: compoundOp = @"+"; break;
                case AToken_MINUSEQ: compoundOp = @"-"; break;
                case AToken_MULEQ: compoundOp = @"*"; break;
                case AToken_DIVEQ: compoundOp = @"/"; break;
                case AToken_AMPEQ: compoundOp = @"&"; break;
                default: compoundOp = @"+"; break;
            }
            NSArray *rhsTokens = [tokens subarrayWithRange:NSMakeRange(2, [tokens count] - 2)];
            NSString *value = [self reconstructExpression:rhsTokens];
            return @{
                @"type": @"compound_assignment",
                @"name": varName,
                @"operator": compoundOp,
                @"value": value
            };
        }
    }

    if (first.type == AToken_UNKNOWN && [tokens count] >= 2 && ((Token *)tokens[1]).type == AToken_LPAREN) {
        NSString *funcName = first.value;

        NSUInteger depth = 0;
        NSUInteger rparenIdx = NSNotFound;
        for (NSUInteger i = 1; i < [tokens count]; i++) {
            ATokenType t = ((Token *)tokens[i]).type;
            if (t == AToken_LPAREN) depth++;
            else if (t == AToken_RPAREN) {
                depth--;
                if (depth == 0) { rparenIdx = i; break; }
            }
        }

        if (rparenIdx != NSNotFound) {
            NSArray *innerTokens = (rparenIdx > 2) ?
                [tokens subarrayWithRange:NSMakeRange(2, rparenIdx - 2)] : @[];

            NSMutableArray *args = [NSMutableArray array];
            NSMutableArray *currentArg = [NSMutableArray array];
            NSUInteger parenDepth = 0;
            for (Token *tok in innerTokens) {
                if (tok.type == AToken_COMMA && parenDepth == 0) {
                    if ([currentArg count] > 0) {
                        [args addObject:[self _processArgTokens:currentArg]];
                    }
                    currentArg = [NSMutableArray array];
                } else {
                    if (tok.type == AToken_LPAREN) parenDepth++;
                    else if (tok.type == AToken_RPAREN) parenDepth--;
                    [currentArg addObject:tok];
                }
            }
            if ([currentArg count] > 0) {
                [args addObject:[self _processArgTokens:currentArg]];
            }

            return @{ @"type": @"command", @"name": funcName, @"args": args };
        }

        return @{ @"type": @"command", @"name": funcName, @"args": @[] };
    }

    return @{ @"type": @"unknown" };
}

- (NSArray *)splitByComma:(NSArray *)tokens {
    NSMutableArray *result = [NSMutableArray array];
    NSMutableArray *current = [NSMutableArray array];
    NSInteger bracketDepth = 0;

    for (Token *tok in tokens) {
        if (tok.type == AToken_COMMA && bracketDepth == 0) {
            if ([current count] > 0) {
                [result addObject:[current copy]];
            }
            current = [NSMutableArray array];
        } else {
            if (tok.type == AToken_LBRACKET) bracketDepth++;
            if (tok.type == AToken_RBRACKET) bracketDepth--;
            [current addObject:tok];
        }
    }
    if ([current count] > 0) {
        [result addObject:[current copy]];
    }

    return result;
}

- (NSDictionary *)parseSingleDeclaration:(NSArray *)tokens {
    if ([tokens count] == 0) return @{ @"type": @"empty" };

    Token *first = (Token *)tokens[0];
    if (first.type == AToken_VARIABLE) {
        NSString *varRef = first.value;
        NSString *varName;
        BOOL isMapDecl = NO;

        if ([varRef hasSuffix:@"[]"]) {
            varName = [varRef substringWithRange:NSMakeRange(1, [varRef length] - 3)];
            isMapDecl = YES;
        } else {
            varName = [varRef substringFromIndex:1];
        }

        if (isMapDecl && [tokens count] == 1) {
            return @{ @"type": @"map_decl", @"name": varName };
        }

        if ([tokens count] >= 3 && ((Token *)tokens[1]).type == AToken_EQ) {
            NSArray *rhsTokens = [tokens subarrayWithRange:NSMakeRange(2, [tokens count] - 2)];

            if ([rhsTokens count] == 2 &&
                ((Token *)rhsTokens[0]).type == AToken_LBRACKET &&
                ((Token *)rhsTokens[1]).type == AToken_RBRACKET) {
                return @{ @"type": @"map_decl", @"name": varName };
            }

            if ([rhsTokens count] > 0 && ((Token *)rhsTokens[0]).type == AToken_LBRACKET) {
                NSInteger bracketDepth = 0;
                NSUInteger rBracketIdx = NSNotFound;
                for (NSUInteger i = 0; i < [rhsTokens count]; i++) {
                    if (((Token *)rhsTokens[i]).type == AToken_LBRACKET) bracketDepth++;
                    if (((Token *)rhsTokens[i]).type == AToken_RBRACKET) {
                        bracketDepth--;
                        if (bracketDepth == 0) { rBracketIdx = i; break; }
                    }
                }
                if (rBracketIdx != NSNotFound && rBracketIdx > 1) {
                    NSArray *innerTokens = [rhsTokens subarrayWithRange:NSMakeRange(1, rBracketIdx - 1)];
                    NSArray *valueGroups = [self splitByComma:innerTokens];
                    NSMutableArray *values = [NSMutableArray array];
                    for (NSArray *group in valueGroups) {
                        [values addObject:[self reconstructExpression:group]];
                    }
                    return @{ @"type": @"inline_array", @"name": varName, @"values": values };
                }
            }

            NSString *value = [self reconstructExpression:rhsTokens];
            return @{ @"type": @"assignment", @"name": varName, @"value": value };
        }

        return @{ @"type": @"assignment", @"name": varName, @"value": @"" };
    }

    return @{ @"type": @"unknown" };
}

- (NSDictionary *)parseSingleConstDeclaration:(NSArray *)tokens {
    if ([tokens count] == 0) return @{ @"type": @"empty" };

    Token *first = (Token *)tokens[0];
    if (first.type == AToken_VARIABLE) {
        NSString *varName = [first.value substringFromIndex:1];

        if ([tokens count] >= 3 && ((Token *)tokens[1]).type == AToken_EQ) {
            NSArray *rhsTokens = [tokens subarrayWithRange:NSMakeRange(2, [tokens count] - 2)];
            NSString *value = [self reconstructExpression:rhsTokens];
            return @{ @"type": @"const", @"name": varName, @"value": value };
        }

        return @{ @"type": @"const", @"name": varName, @"value": @"" };
    }

    return @{ @"type": @"unknown" };
}

- (NSDictionary *)parseEnumDeclaration:(NSArray *)tokens {
    NSUInteger pos = 1;
    NSString *startVal = @"0";
    NSString *stepVal = @"1";
    NSString *stepMode = @"add";

    if (pos < [tokens count] && ((Token *)tokens[pos]).type == AToken_STEP) {
        pos++;

        if (pos < [tokens count] && ((Token *)tokens[pos]).type == AToken_MULTIPLY) {
            stepMode = @"multiply";
            pos++;
            startVal = @"1";
        }

        if (pos < [tokens count] && ((Token *)tokens[pos]).type == AToken_NUMBER) {
            stepVal = ((Token *)tokens[pos]).value;
            pos++;
        }
    }

    NSArray *varTokens = [tokens subarrayWithRange:NSMakeRange(pos, [tokens count] - pos)];
    NSArray *varGroups = [self splitByComma:varTokens];

    NSMutableArray *vars = [NSMutableArray array];
    for (NSArray *group in varGroups) {
        if ([group count] >= 1) {
            Token *varTok = (Token *)group[0];
            if (varTok.type == AToken_VARIABLE) {
                NSString *name = [varTok.value substringFromIndex:1];
                if ([group count] >= 3 && ((Token *)group[1]).type == AToken_EQ) {
                    NSString *val = [self reconstructExpression:[group subarrayWithRange:NSMakeRange(2, [group count] - 2)]];
                    [vars addObject:@{ @"name": name, @"value": val }];
                } else {
                    [vars addObject:@{ @"name": name }];
                }
            }
        }
    }

    return @{
        @"type": @"enum",
        @"start": startVal,
        @"step": stepVal,
        @"step_mode": stepMode,
        @"vars": vars
    };
}

@end
