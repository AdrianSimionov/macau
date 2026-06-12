#import "lexer.h"

@implementation Token

+ (instancetype)type:(ATokenType)type value:(NSString *)value line:(NSUInteger)line column:(NSUInteger)column {
    Token *t = [[Token alloc] init];
    t.type = type;
    t.value = value;
    t.line = line;
    t.column = column;
    return t;
}

- (NSString *)typeName {
    switch (self.type) {
        case AToken_NUMBER:    return @"NUMBER";
        case AToken_STRING:    return @"STRING";
        case AToken_VARIABLE:  return @"VARIABLE";
        case AToken_FOR:       return @"FOR";
        case AToken_IN:        return @"IN";
        case AToken_TO:        return @"TO";
        case AToken_STEP:      return @"STEP";
        case AToken_NEXT:      return @"NEXT";
        case AToken_DIM:       return @"DIM";
        case AToken_AND:       return @"AND";
        case AToken_OR:        return @"OR";
        case AToken_NOT:       return @"NOT";
        case AToken_MOD:       return @"MOD";
        case AToken_IF:        return @"IF";
        case AToken_THEN:      return @"THEN";
        case AToken_ELSE:      return @"ELSE";
        case AToken_ELSEIF:    return @"ELSEIF";
        case AToken_ENDIF:     return @"ENDIF";
        case AToken_WHILE:     return @"WHILE";
        case AToken_WEND:      return @"WEND";
        case AToken_DO:        return @"DO";
        case AToken_UNTIL:     return @"UNTIL";
        case AToken_EXITLOOP:  return @"EXITLOOP";
        case AToken_CONTINUELOOP: return @"CONTINUELOOP";
        case AToken_SELECT:    return @"SELECT";
        case AToken_CASE:      return @"CASE";
        case AToken_ENDSELECT: return @"ENDSELECT";
        case AToken_SWITCH:    return @"SWITCH";
        case AToken_ENDSWITCH: return @"ENDSWITCH";
        case AToken_LOCAL:     return @"LOCAL";
        case AToken_GLOBAL:    return @"GLOBAL";
        case AToken_STATIC:    return @"STATIC";
        case AToken_CONST:     return @"CONST";
        case AToken_ENUM:      return @"ENUM";
        case AToken_REDIM:     return @"REDIM";
        case AToken_CONTINUECASE: return @"CONTINUECASE";
        case AToken_FUNC:      return @"FUNC";
        case AToken_ENDFUNC:   return @"ENDFUNC";
        case AToken_RETURN:    return @"RETURN";
        case AToken_WITH:      return @"WITH";
        case AToken_ENDWITH:   return @"ENDWITH";
        case AToken_TRUE:      return @"TRUE";
        case AToken_FALSE:     return @"FALSE";
        case AToken_DEFAULT:   return @"DEFAULT";
        case AToken_NULL:      return @"NULL";
        case AToken_PLUS:      return @"PLUS";
        case AToken_MINUS:     return @"MINUS";
        case AToken_MULTIPLY:  return @"MULTIPLY";
        case AToken_DIVIDE:    return @"DIVIDE";
        case AToken_POWER:     return @"POWER";
        case AToken_AMP:       return @"AMP";
        case AToken_EQ:        return @"EQ";
        case AToken_EQEQ:      return @"EQEQ";
        case AToken_NE:        return @"NE";
        case AToken_LT:        return @"LT";
        case AToken_GT:        return @"GT";
        case AToken_LTE:       return @"LTE";
        case AToken_GTE:       return @"GTE";
        case AToken_PLUSEQ:    return @"PLUSEQ";
        case AToken_MINUSEQ:   return @"MINUSEQ";
        case AToken_MULEQ:     return @"MULEQ";
        case AToken_DIVEQ:     return @"DIVEQ";
        case AToken_AMPEQ:     return @"AMPEQ";
        case AToken_LPAREN:    return @"LPAREN";
        case AToken_RPAREN:    return @"RPAREN";
        case AToken_LBRACKET:  return @"LBRACKET";
        case AToken_RBRACKET:  return @"RBRACKET";
        case AToken_COMMA:     return @"COMMA";
        case AToken_QUESTION:  return @"QUESTION";
        case AToken_COLON:     return @"COLON";
        case AToken_DOT:       return @"DOT";
        case AToken_NEWLINE:   return @"NEWLINE";
        case AToken_EOF:       return @"EOF";
        case AToken_COMMENT:   return @"COMMENT";
        case AToken_UNKNOWN:   return @"UNKNOWN";
    }
    return @"UNKNOWN";
}

@end

@implementation Lexer

static NSDictionary *s_keywords = nil;

+ (void)initialize {
    if (self == [Lexer class]) {
        s_keywords = @{
            @"for":  @(AToken_FOR),
            @"in":   @(AToken_IN),
            @"to":   @(AToken_TO),
            @"step": @(AToken_STEP),
            @"next": @(AToken_NEXT),
            @"dim":  @(AToken_DIM),
            @"and":  @(AToken_AND),
            @"or":   @(AToken_OR),
            @"not":  @(AToken_NOT),
            @"mod":  @(AToken_MOD),
            @"if":  @(AToken_IF),
            @"then": @(AToken_THEN),
            @"else": @(AToken_ELSE),
            @"elseif": @(AToken_ELSEIF),
            @"endif": @(AToken_ENDIF),
            @"while": @(AToken_WHILE), @"wend": @(AToken_WEND),
            @"do": @(AToken_DO), @"until": @(AToken_UNTIL),
            @"exitloop": @(AToken_EXITLOOP), @"continueloop": @(AToken_CONTINUELOOP),
            @"select": @(AToken_SELECT), @"case": @(AToken_CASE),
            @"endselect": @(AToken_ENDSELECT),
            @"switch": @(AToken_SWITCH), @"endswitch": @(AToken_ENDSWITCH),
            @"local": @(AToken_LOCAL), @"global": @(AToken_GLOBAL),
            @"static": @(AToken_STATIC), @"const": @(AToken_CONST),
            @"enum": @(AToken_ENUM), @"redim": @(AToken_REDIM),
            @"continuecase": @(AToken_CONTINUECASE),
            @"func": @(AToken_FUNC), @"endfunc": @(AToken_ENDFUNC),
            @"return": @(AToken_RETURN),
            @"with": @(AToken_WITH), @"endwith": @(AToken_ENDWITH),
            @"true": @(AToken_TRUE), @"false": @(AToken_FALSE),
            @"default": @(AToken_DEFAULT), @"null": @(AToken_NULL),
        };
    }
}

+ (BOOL)isIdentChar:(unichar)c {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
           (c >= '0' && c <= '9') || c == '_';
}

+ (BOOL)isDigit:(unichar)c {
    return c >= '0' && c <= '9';
}

+ (BOOL)isLetter:(unichar)c {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

+ (NSArray *)tokenizeSource:(NSString *)source {
    NSMutableArray *tokens = [NSMutableArray array];
    NSUInteger len = [source length];
    NSUInteger line = 1;
    NSUInteger col = 0;
    NSUInteger i = 0;

    while (i < len) {
        unichar c = [source characterAtIndex:i];

        if (c == '\n') {
            [tokens addObject:[Token type:AToken_NEWLINE value:@"\n" line:line column:col]];
            line++;
            col = 0;
            i++;
            continue;
        }

        if (c == ' ' || c == '\t') {
            col++;
            i++;
            continue;
        }

        if (c == '#' && col == 0) {
            NSString *rest = [source substringFromIndex:i];
            NSString *restLower = [rest lowercaseString];
            BOOL isBlockStart = NO;
            NSUInteger directiveLen = 0;
            if ([restLower hasPrefix:@"#cs\n"] || [restLower hasPrefix:@"#cs "] ||
                [restLower isEqualToString:@"#cs"]) {
                isBlockStart = YES;
                directiveLen = 3;
            } else if ([restLower hasPrefix:@"#comments-start\n"] || [restLower hasPrefix:@"#comments-start "] ||
                       [restLower isEqualToString:@"#comments-start"]) {
                isBlockStart = YES;
                directiveLen = 16;
            }
            if (isBlockStart) {
                i += directiveLen;
                col += directiveLen;
                NSInteger depth = 1;
                while (i < len && depth > 0) {
                    while (i < len && [source characterAtIndex:i] != '\n') { i++; }
                    if (i < len) { i++; line++; col = 0; }
                    if (i < len) {
                        NSString *lineRest = [source substringFromIndex:i];
                        NSString *lineLower = [lineRest lowercaseString];
                        if ([lineLower hasPrefix:@"#ce\n"] || [lineLower hasPrefix:@"#ce "] ||
                            [lineLower isEqualToString:@"#ce"]) {
                            depth--;
                            if (depth > 0) { while (i < len && [source characterAtIndex:i] != '\n') { i++; col++; } }
                        } else if ([lineLower hasPrefix:@"#comments-end\n"] || [lineLower hasPrefix:@"#comments-end "] ||
                                   [lineLower isEqualToString:@"#comments-end"]) {
                            depth--;
                            if (depth > 0) { while (i < len && [source characterAtIndex:i] != '\n') { i++; col++; } }
                        } else if ([lineLower hasPrefix:@"#cs\n"] || [lineLower hasPrefix:@"#cs "] ||
                                   [lineLower isEqualToString:@"#cs"]) {
                            depth++;
                            while (i < len && [source characterAtIndex:i] != '\n') { i++; col++; }
                        } else if ([lineLower hasPrefix:@"#comments-start\n"] || [lineLower hasPrefix:@"#comments-start "] ||
                                   [lineLower isEqualToString:@"#comments-start"]) {
                            depth++;
                            while (i < len && [source characterAtIndex:i] != '\n') { i++; col++; }
                        }
                    }
                }
                continue;
            }
        }

        if (c == ';') {
            NSUInteger startCol = col;
            NSUInteger start = i;
            i++;
            col++;
            while (i < len && [source characterAtIndex:i] != '\n') {
                i++;
                col++;
            }
            NSString *val = [source substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_COMMENT value:val line:line column:startCol]];
            continue;
        }

        if (c == '"') {
            NSUInteger startCol = col;
            i++;
            col++;
            NSMutableString *str = [NSMutableString string];
            while (i < len) {
                unichar sc = [source characterAtIndex:i];
                if (sc == '"') {

                    if (i + 1 < len && [source characterAtIndex:i + 1] == '"') {
                        [str appendString:@"\""];
                        i += 2;
                        col += 2;
                    } else {
                        i++;
                        col++;
                        break;
                    }
                } else {
                    [str appendFormat:@"%C", sc];
                    i++;
                    col++;
                }
            }
            [tokens addObject:[Token type:AToken_STRING value:str line:line column:startCol]];
            continue;
        }

        if (c == '\'') {
            NSUInteger startCol = col;
            i++;
            col++;
            NSMutableString *str = [NSMutableString string];
            while (i < len) {
                unichar sc = [source characterAtIndex:i];
                if (sc == '\'') {

                    if (i + 1 < len && [source characterAtIndex:i + 1] == '\'') {
                        [str appendString:@"'"];
                        i += 2;
                        col += 2;
                    } else {
                        i++;
                        col++;
                        break;
                    }
                } else {
                    [str appendFormat:@"%C", sc];
                    i++;
                    col++;
                }
            }
            [tokens addObject:[Token type:AToken_STRING value:str line:line column:startCol]];
            continue;
        }

        if (c == '@') {
            NSUInteger startCol = col;
            NSUInteger start = i;
            i++;
            col++;
            while (i < len && [self isIdentChar:[source characterAtIndex:i]]) {
                i++;
                col++;
            }
            NSString *val = [source substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_VARIABLE value:val line:line column:startCol]];
            continue;
        }

        if (c == '$') {
            NSUInteger startCol = col;
            NSUInteger start = i;
            i++;
            col++;
            while (i < len && [self isIdentChar:[source characterAtIndex:i]]) {
                i++;
                col++;
            }

            if (i < len && [source characterAtIndex:i] == '[' &&
                i + 1 < len && ([self isDigit:[source characterAtIndex:i + 1]] || [source characterAtIndex:i + 1] == ']')) {
                i++;
                col++;
                while (i < len && [self isDigit:[source characterAtIndex:i]]) {
                    i++;
                    col++;
                }
                if (i < len && [source characterAtIndex:i] == ']') {
                    i++;
                    col++;
                }

                if (i < len && [source characterAtIndex:i] == '[' &&
                    i + 1 < len && ([self isDigit:[source characterAtIndex:i + 1]] || [source characterAtIndex:i + 1] == ']')) {
                    i++;
                    col++;
                    while (i < len && [self isDigit:[source characterAtIndex:i]]) {
                        i++;
                        col++;
                    }
                    if (i < len && [source characterAtIndex:i] == ']') {
                        i++;
                        col++;
                    }
                }
            }
            NSString *val = [source substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_VARIABLE value:val line:line column:startCol]];
            continue;
        }

        if ([self isDigit:c]) {
            NSUInteger startCol = col;
            NSUInteger start = i;

            if (c == '0' && i + 1 < len) {
                unichar next = [source characterAtIndex:i + 1];
                if (next == 'x' || next == 'X') {
                    i += 2;
                    col += 2;
                    while (i < len) {
                        unichar hc = [source characterAtIndex:i];
                        if ((hc >= '0' && hc <= '9') || (hc >= 'a' && hc <= 'f') || (hc >= 'A' && hc <= 'F')) {
                            i++;
                            col++;
                        } else {
                            break;
                        }
                    }
                    NSString *hexStr = [source substringWithRange:NSMakeRange(start + 2, i - start - 2)];
                    unsigned long long hexVal = strtoull([hexStr UTF8String], NULL, 16);
                    NSString *val = [NSString stringWithFormat:@"%llu", hexVal];
                    [tokens addObject:[Token type:AToken_NUMBER value:val line:line column:startCol]];
                    continue;
                }
            }

            while (i < len && [self isDigit:[source characterAtIndex:i]]) {
                i++;
                col++;
            }

            if (i < len && [source characterAtIndex:i] == '.') {
                i++;
                col++;
                while (i < len && [self isDigit:[source characterAtIndex:i]]) {
                    i++;
                    col++;
                }
            }

            if (i < len && ([source characterAtIndex:i] == 'e' || [source characterAtIndex:i] == 'E')) {
                i++;
                col++;
                if (i < len && ([source characterAtIndex:i] == '+' || [source characterAtIndex:i] == '-')) {
                    i++;
                    col++;
                }
                while (i < len && [self isDigit:[source characterAtIndex:i]]) {
                    i++;
                    col++;
                }
            }
            NSString *val = [source substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_NUMBER value:val line:line column:startCol]];
            continue;
        }

        if ([self isLetter:c]) {
            NSUInteger startCol = col;
            NSUInteger start = i;
            while (i < len && [self isIdentChar:[source characterAtIndex:i]]) {
                i++;
                col++;
            }
            NSString *word = [source substringWithRange:NSMakeRange(start, i - start)];
            NSString *lower = [word lowercaseString];
            NSNumber *kwType = s_keywords[lower];
            if (kwType) {
                [tokens addObject:[Token type:[kwType integerValue] value:word line:line column:startCol]];
            } else {
                [tokens addObject:[Token type:AToken_UNKNOWN value:word line:line column:startCol]];
            }
            continue;
        }

        if (i + 1 < len) {
            unichar next = [source characterAtIndex:i + 1];
            if (c == '=' && next == '=') {
                [tokens addObject:[Token type:AToken_EQEQ value:@"==" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '<' && next == '>') {
                [tokens addObject:[Token type:AToken_NE value:@"<>" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '<' && next == '=') {
                [tokens addObject:[Token type:AToken_LTE value:@"<=" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '>' && next == '=') {
                [tokens addObject:[Token type:AToken_GTE value:@">=" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '+' && next == '=') {
                [tokens addObject:[Token type:AToken_PLUSEQ value:@"+=" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '-' && next == '=') {
                [tokens addObject:[Token type:AToken_MINUSEQ value:@"-=" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '*' && next == '=') {
                [tokens addObject:[Token type:AToken_MULEQ value:@"*=" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '/' && next == '=') {
                [tokens addObject:[Token type:AToken_DIVEQ value:@"/=" line:line column:col]];
                i += 2; col += 2; continue;
            }
            if (c == '&' && next == '=') {
                [tokens addObject:[Token type:AToken_AMPEQ value:@"&=" line:line column:col]];
                i += 2; col += 2; continue;
            }
        }

        switch (c) {
            case '.':
                [tokens addObject:[Token type:AToken_DOT value:@"." line:line column:col]];
                i++; col++; continue;
            case '=':
                [tokens addObject:[Token type:AToken_EQ value:@"=" line:line column:col]];
                i++; col++; continue;
            case '<':
                [tokens addObject:[Token type:AToken_LT value:@"<" line:line column:col]];
                i++; col++; continue;
            case '>':
                [tokens addObject:[Token type:AToken_GT value:@">" line:line column:col]];
                i++; col++; continue;
            case '+':
                [tokens addObject:[Token type:AToken_PLUS value:@"+" line:line column:col]];
                i++; col++; continue;
            case '-':
                [tokens addObject:[Token type:AToken_MINUS value:@"-" line:line column:col]];
                i++; col++; continue;
            case '*':
                [tokens addObject:[Token type:AToken_MULTIPLY value:@"*" line:line column:col]];
                i++; col++; continue;
            case '/':
                [tokens addObject:[Token type:AToken_DIVIDE value:@"/" line:line column:col]];
                i++; col++; continue;
            case '^':
                [tokens addObject:[Token type:AToken_POWER value:@"^" line:line column:col]];
                i++; col++; continue;
            case '&':
                [tokens addObject:[Token type:AToken_AMP value:@"&" line:line column:col]];
                i++; col++; continue;
            case '(':
                [tokens addObject:[Token type:AToken_LPAREN value:@"(" line:line column:col]];
                i++; col++; continue;
            case ')':
                [tokens addObject:[Token type:AToken_RPAREN value:@")" line:line column:col]];
                i++; col++; continue;
            case '[':
                [tokens addObject:[Token type:AToken_LBRACKET value:@"[" line:line column:col]];
                i++; col++; continue;
            case ']':
                [tokens addObject:[Token type:AToken_RBRACKET value:@"]" line:line column:col]];
                i++; col++; continue;
            case ',':
                [tokens addObject:[Token type:AToken_COMMA value:@"," line:line column:col]];
                i++; col++; continue;
            case '?':
                [tokens addObject:[Token type:AToken_QUESTION value:@"?" line:line column:col]];
                i++; col++; continue;
            case ':':
                [tokens addObject:[Token type:AToken_COLON value:@":" line:line column:col]];
                i++; col++; continue;
            default:
                break;
        }

        NSString *unknownVal = [NSString stringWithFormat:@"%C", c];
        [tokens addObject:[Token type:AToken_UNKNOWN value:unknownVal line:line column:col]];
        i++;
        col++;
    }

    [tokens addObject:[Token type:AToken_EOF value:@"" line:line column:col]];
    return tokens;
}

+ (NSArray *)tokenizeExpression:(NSString *)expression {
    NSMutableArray *tokens = [NSMutableArray array];
    NSUInteger len = [expression length];
    NSUInteger i = 0;

    while (i < len) {
        unichar c = [expression characterAtIndex:i];

        if (c == '\n') {
            i++;
            continue;
        }

        if (c == ' ' || c == '\t') {
            i++;
            continue;
        }

        if (c == ';') {
            NSUInteger start = i;
            i++;
            while (i < len && [expression characterAtIndex:i] != '\n') {
                i++;
            }
            NSString *val = [expression substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_COMMENT value:val line:1 column:0]];
            continue;
        }

        if (c == '"') {
            i++;
            NSMutableString *str = [NSMutableString string];
            while (i < len) {
                unichar sc = [expression characterAtIndex:i];
                if (sc == '"') {
                    if (i + 1 < len && [expression characterAtIndex:i + 1] == '"') {
                        [str appendString:@"\""];
                        i += 2;
                    } else {
                        i++;
                        break;
                    }
                } else {
                    [str appendFormat:@"%C", sc];
                    i++;
                }
            }
            [tokens addObject:[Token type:AToken_STRING value:str line:1 column:0]];
            continue;
        }

        if (c == '\'') {
            i++;
            NSMutableString *str = [NSMutableString string];
            while (i < len) {
                unichar sc = [expression characterAtIndex:i];
                if (sc == '\'') {
                    if (i + 1 < len && [expression characterAtIndex:i + 1] == '\'') {
                        [str appendString:@"'"];
                        i += 2;
                    } else {
                        i++;
                        break;
                    }
                } else {
                    [str appendFormat:@"%C", sc];
                    i++;
                }
            }
            [tokens addObject:[Token type:AToken_STRING value:str line:1 column:0]];
            continue;
        }

        if (c == '@') {
            NSUInteger start = i;
            i++;
            while (i < len && [self isIdentChar:[expression characterAtIndex:i]]) {
                i++;
            }
            NSString *val = [expression substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_VARIABLE value:val line:1 column:0]];
            continue;
        }

        if (c == '$') {
            NSUInteger start = i;
            i++;
            while (i < len && [self isIdentChar:[expression characterAtIndex:i]]) {
                i++;
            }
            if (i < len && [expression characterAtIndex:i] == '[' &&
                i + 1 < len && ([self isDigit:[expression characterAtIndex:i + 1]] || [expression characterAtIndex:i + 1] == ']')) {
                i++;
                while (i < len && [self isDigit:[expression characterAtIndex:i]]) {
                    i++;
                }
                if (i < len && [expression characterAtIndex:i] == ']') {
                    i++;
                }

                if (i < len && [expression characterAtIndex:i] == '[' &&
                    i + 1 < len && ([self isDigit:[expression characterAtIndex:i + 1]] || [expression characterAtIndex:i + 1] == ']')) {
                    i++;
                    while (i < len && [self isDigit:[expression characterAtIndex:i]]) {
                        i++;
                    }
                    if (i < len && [expression characterAtIndex:i] == ']') {
                        i++;
                    }
                }
            }
            NSString *val = [expression substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_VARIABLE value:val line:1 column:0]];
            continue;
        }

        if ([self isDigit:c]) {
            NSUInteger start = i;

            if (c == '0' && i + 1 < len) {
                unichar next = [expression characterAtIndex:i + 1];
                if (next == 'x' || next == 'X') {
                    i += 2;
                    while (i < len) {
                        unichar hc = [expression characterAtIndex:i];
                        if ((hc >= '0' && hc <= '9') || (hc >= 'a' && hc <= 'f') || (hc >= 'A' && hc <= 'F')) {
                            i++;
                        } else {
                            break;
                        }
                    }
                    NSString *hexStr = [expression substringWithRange:NSMakeRange(start + 2, i - start - 2)];
                    unsigned long long hexVal = strtoull([hexStr UTF8String], NULL, 16);
                    NSString *val = [NSString stringWithFormat:@"%llu", hexVal];
                    [tokens addObject:[Token type:AToken_NUMBER value:val line:1 column:0]];
                    continue;
                }
            }

            while (i < len && [self isDigit:[expression characterAtIndex:i]]) {
                i++;
            }

            if (i < len && [expression characterAtIndex:i] == '.') {
                i++;
                while (i < len && [self isDigit:[expression characterAtIndex:i]]) {
                    i++;
                }
            }

            if (i < len && ([expression characterAtIndex:i] == 'e' || [expression characterAtIndex:i] == 'E')) {
                i++;
                if (i < len && ([expression characterAtIndex:i] == '+' || [expression characterAtIndex:i] == '-')) {
                    i++;
                }
                while (i < len && [self isDigit:[expression characterAtIndex:i]]) {
                    i++;
                }
            }
            NSString *val = [expression substringWithRange:NSMakeRange(start, i - start)];
            [tokens addObject:[Token type:AToken_NUMBER value:val line:1 column:0]];
            continue;
        }

        if ([self isLetter:c]) {
            NSUInteger start = i;
            while (i < len && [self isIdentChar:[expression characterAtIndex:i]]) {
                i++;
            }
            NSString *word = [expression substringWithRange:NSMakeRange(start, i - start)];
            NSString *lower = [word lowercaseString];
            NSNumber *kwType = s_keywords[lower];
            if (kwType) {
                [tokens addObject:[Token type:[kwType integerValue] value:word line:1 column:0]];
            } else {
                [tokens addObject:[Token type:AToken_UNKNOWN value:word line:1 column:0]];
            }
            continue;
        }

        if (i + 1 < len) {
            unichar next = [expression characterAtIndex:i + 1];
            if (c == '=' && next == '=') {
                [tokens addObject:[Token type:AToken_EQEQ value:@"==" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '<' && next == '>') {
                [tokens addObject:[Token type:AToken_NE value:@"<>" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '<' && next == '=') {
                [tokens addObject:[Token type:AToken_LTE value:@"<=" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '>' && next == '=') {
                [tokens addObject:[Token type:AToken_GTE value:@">=" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '+' && next == '=') {
                [tokens addObject:[Token type:AToken_PLUSEQ value:@"+=" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '-' && next == '=') {
                [tokens addObject:[Token type:AToken_MINUSEQ value:@"-=" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '*' && next == '=') {
                [tokens addObject:[Token type:AToken_MULEQ value:@"*=" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '/' && next == '=') {
                [tokens addObject:[Token type:AToken_DIVEQ value:@"/=" line:1 column:0]];
                i += 2; continue;
            }
            if (c == '&' && next == '=') {
                [tokens addObject:[Token type:AToken_AMPEQ value:@"&=" line:1 column:0]];
                i += 2; continue;
            }
        }

        switch (c) {
            case '.':
                [tokens addObject:[Token type:AToken_DOT value:@"." line:1 column:0]];
                i++; continue;
            case '=':
                [tokens addObject:[Token type:AToken_EQ value:@"=" line:1 column:0]];
                i++; continue;
            case '<':
                [tokens addObject:[Token type:AToken_LT value:@"<" line:1 column:0]];
                i++; continue;
            case '>':
                [tokens addObject:[Token type:AToken_GT value:@">" line:1 column:0]];
                i++; continue;
            case '+':
                [tokens addObject:[Token type:AToken_PLUS value:@"+" line:1 column:0]];
                i++; continue;
            case '-':
                [tokens addObject:[Token type:AToken_MINUS value:@"-" line:1 column:0]];
                i++; continue;
            case '*':
                [tokens addObject:[Token type:AToken_MULTIPLY value:@"*" line:1 column:0]];
                i++; continue;
            case '/':
                [tokens addObject:[Token type:AToken_DIVIDE value:@"/" line:1 column:0]];
                i++; continue;
            case '^':
                [tokens addObject:[Token type:AToken_POWER value:@"^" line:1 column:0]];
                i++; continue;
            case '&':
                [tokens addObject:[Token type:AToken_AMP value:@"&" line:1 column:0]];
                i++; continue;
            case '(':
                [tokens addObject:[Token type:AToken_LPAREN value:@"(" line:1 column:0]];
                i++; continue;
            case ')':
                [tokens addObject:[Token type:AToken_RPAREN value:@")" line:1 column:0]];
                i++; continue;
            case '[':
                [tokens addObject:[Token type:AToken_LBRACKET value:@"[" line:1 column:0]];
                i++; continue;
            case ']':
                [tokens addObject:[Token type:AToken_RBRACKET value:@"]" line:1 column:0]];
                i++; continue;
            case ',':
                [tokens addObject:[Token type:AToken_COMMA value:@"," line:1 column:0]];
                i++; continue;
            case '?':
                [tokens addObject:[Token type:AToken_QUESTION value:@"?" line:1 column:0]];
                i++; continue;
            case ':':
                [tokens addObject:[Token type:AToken_COLON value:@":" line:1 column:0]];
                i++; continue;
            default:
                break;
        }

        NSString *unknownVal = [NSString stringWithFormat:@"%C", c];
        [tokens addObject:[Token type:AToken_UNKNOWN value:unknownVal line:1 column:0]];
        i++;
    }

    return tokens;
}

@end
