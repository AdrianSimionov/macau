#import "commands.h"
#import "commands/CommandRegistry.h"
#import "evaluator.h"

@implementation CommandExecutor {
    CommandRegistry *_registry;
}

@synthesize registry = _registry;

- (instancetype)init {
    self = [super init];
    if (self) {
        _registry = [CommandRegistry new];
        RegisterAllCommands(_registry);
    }
    return self;
}

- (BOOL)executeCommand:(NSDictionary *)command withStore:(VariableStore *)store {
    id result = [self executeParsed:command withStore:store];
    return (result != nil || [command[@"type"] isEqualToString:@"command"]);
}

- (id)executeParsed:(NSDictionary *)parsed withStore:(VariableStore *)store {
    NSString *type = parsed[@"type"];
    if (![type isEqualToString:@"command"]) {
        return nil;
    }

    NSString *name = parsed[@"name"];
    NSArray *args = parsed[@"args"];
    NSString *lower = [name lowercaseString];

    if (_userFunctions) {
        NSDictionary *funcInfo = _userFunctions[lower];
        if (funcInfo) {
            return [self executeUserFunction:name args:args];
        }
    }

    return [_registry executeCommand:name args:args store:store];
}

- (id)executeUserFunction:(NSString *)name args:(NSArray *)args {
    if (!_userFunctions || !_parsedLines || !_store) return nil;

    NSString *lower = [name lowercaseString];
    NSDictionary *funcInfo = _userFunctions[lower];
    if (!funcInfo) return nil;

    NSUInteger startPC = [funcInfo[@"startPC"] unsignedIntegerValue];
    NSUInteger endPC = [funcInfo[@"endPC"] unsignedIntegerValue];
    NSArray *paramNames = funcInfo[@"params"];

    for (NSUInteger i = 0; i < [paramNames count]; i++) {
        NSString *paramName = paramNames[i];
        NSString *paramValue = (i < [args count]) ? args[i] : @"";

        if ([paramValue hasPrefix:@"$"] && [paramValue length] > 1) {
            NSString *varName = [paramValue substringFromIndex:1];
            id resolved = [_store valueForName:varName];
            if ([resolved isKindOfClass:[NSArray class]]) {
                [_store setValue:resolved forName:paramName];
            } else if ([resolved isKindOfClass:[NSString class]]) {
                [_store setValue:resolved forName:paramName];
            } else {
                [_store setValue:paramValue forName:paramName];
            }
        } else {
            [_store setValue:paramValue forName:paramName];
        }
    }

    NSMutableDictionary *miniForToNext = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniNextToFor = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniWhileToDo = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniWendToDo = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniDoToUntil = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniUntilToDo = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniIfFalseJump = [NSMutableDictionary dictionary];
    NSMutableDictionary *miniIfToEnd = [NSMutableDictionary dictionary];

    NSMutableArray *miniForStack = [NSMutableArray array];
    NSMutableArray *miniWhileStack = [NSMutableArray array];
    NSMutableArray *miniDoStack = [NSMutableArray array];

    for (NSUInteger i = startPC; i < endPC; i++) {
        NSString *t = _parsedLines[i][@"type"];
        if ([t isEqualToString:@"for_in"] || [t isEqualToString:@"for_to"]) {
            [miniForStack addObject:@(i)];
        } else if ([t isEqualToString:@"next"]) {
            if ([miniForStack count] > 0) {
                NSNumber *forIdx = [miniForStack lastObject];
                [miniForStack removeLastObject];
                miniForToNext[forIdx] = @(i);
                miniNextToFor[@(i)] = forIdx;
            }
        } else if ([t isEqualToString:@"while"]) {
            [miniWhileStack addObject:@(i)];
        } else if ([t isEqualToString:@"wend"]) {
            if ([miniWhileStack count] > 0) {
                NSNumber *whileIdx = [miniWhileStack lastObject];
                [miniWhileStack removeLastObject];
                miniWhileToDo[whileIdx] = @(i);
                miniWendToDo[@(i)] = whileIdx;
            }
        } else if ([t isEqualToString:@"do"]) {
            [miniDoStack addObject:@(i)];
        } else if ([t isEqualToString:@"until"]) {
            if ([miniDoStack count] > 0) {
                NSNumber *doIdx = [miniDoStack lastObject];
                [miniDoStack removeLastObject];
                miniDoToUntil[doIdx] = @(i);
                miniUntilToDo[@(i)] = doIdx;
            }
        }
    }

    for (NSUInteger i = startPC; i < endPC; i++) {
        NSString *t = _parsedLines[i][@"type"];
        if ([t isEqualToString:@"if"] || [t isEqualToString:@"elseif"] || [t isEqualToString:@"else"]) {
            NSInteger depth = [t isEqualToString:@"if"] ? 0 : 1;
            NSUInteger searchStart = [t isEqualToString:@"if"] ? i : (i + 1);
            for (NSUInteger j = searchStart; j < endPC; j++) {
                NSString *jt = _parsedLines[j][@"type"];
                if ([jt isEqualToString:@"if"]) depth++;
                if ([jt isEqualToString:@"endif"]) {
                    depth--;
                    if (depth == 0) { miniIfToEnd[@(i)] = @(j); break; }
                }
            }
            if (![t isEqualToString:@"else"]) {
                depth = 0;
                for (NSUInteger j = i + 1; j < endPC; j++) {
                    NSString *jt = _parsedLines[j][@"type"];
                    if ([jt isEqualToString:@"if"]) depth++;
                    if (depth == 0 && ([jt isEqualToString:@"elseif"] || [jt isEqualToString:@"else"] || [jt isEqualToString:@"endif"])) {
                        miniIfFalseJump[@(i)] = @(j);
                        break;
                    }
                    if ([jt isEqualToString:@"endif"]) depth--;
                }
            }
        }
    }

    NSString *retVal = @"";
    NSUInteger pc = startPC;
    NSMutableArray *miniLoopStack = [NSMutableArray array];
    NSMutableArray *miniTakenBranch = [NSMutableArray array];

    while (pc < endPC) {
        NSDictionary *line = _parsedLines[pc];
        NSString *lineType = line[@"type"];

        if ([miniTakenBranch count] > 0) {
            NSUInteger targetEnd = [[miniTakenBranch lastObject] unsignedIntegerValue];
            if (pc == targetEnd) {
                [miniTakenBranch removeLastObject];
            } else if ([lineType isEqualToString:@"elseif"] || [lineType isEqualToString:@"else"]) {
                pc = targetEnd;
                continue;
            }
        }

        if ([lineType isEqualToString:@"return"]) {
            NSString *expr = line[@"expression"];
            if (expr && [expr length] > 0) {
                retVal = [ExpressionEvaluator evaluate:expr withStore:_store executor:self] ?: @"";
            }
            return retVal;
        }

        if ([lineType isEqualToString:@"endfunc"]) {
            break;
        }

        if ([lineType isEqualToString:@"assignment"]) {
            NSString *varName = line[@"name"];
            NSString *valueExpr = line[@"value"];
            NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:_store executor:self];
            NSString *value = evaluated;
            if (!value) {
                value = valueExpr;
                if ([value length] >= 2 &&
                    [value characterAtIndex:0] == '"' &&
                    [value characterAtIndex:[value length] - 1] == '"') {
                    value = [value substringWithRange:NSMakeRange(1, [value length] - 2)];
                }
            }
            [_store setValue:value forName:varName];
        } else if ([lineType isEqualToString:@"command"]) {
            NSArray *rawArgs = line[@"args"];
            NSMutableArray *evalArgs = [NSMutableArray arrayWithCapacity:[rawArgs count]];
            for (NSString *arg in rawArgs) {
                NSString *evaluated = [ExpressionEvaluator evaluate:arg withStore:_store executor:self];
                [evalArgs addObject:(evaluated ?: arg)];
            }
            [_registry executeCommand:line[@"name"] args:evalArgs store:_store];
        } else if ([lineType isEqualToString:@"if"]) {
            NSString *cond = line[@"condition"];
            NSString *result = [ExpressionEvaluator evaluate:cond withStore:_store executor:self];
            BOOL isTrue = (result && [result integerValue] != 0);
            if (!isTrue) {
                NSNumber *jumpTo = miniIfFalseJump[@(pc)];
                if (jumpTo) { pc = [jumpTo unsignedIntegerValue]; continue; }
                jumpTo = miniIfToEnd[@(pc)];
                if (jumpTo) { pc = [jumpTo unsignedIntegerValue] + 1; continue; }
            }
            NSNumber *endPc = miniIfToEnd[@(pc)];
            if (endPc) [miniTakenBranch addObject:endPc];
        } else if ([lineType isEqualToString:@"elseif"]) {
            NSString *cond = line[@"condition"];
            NSString *result = [ExpressionEvaluator evaluate:cond withStore:_store executor:self];
            BOOL isTrue = (result && [result integerValue] != 0);
            if (!isTrue) {
                NSNumber *jumpTo = miniIfFalseJump[@(pc)];
                if (jumpTo) { pc = [jumpTo unsignedIntegerValue]; continue; }
                jumpTo = miniIfToEnd[@(pc)];
                if (jumpTo) { pc = [jumpTo unsignedIntegerValue] + 1; continue; }
            }
            NSNumber *endPc = miniIfToEnd[@(pc)];
            if (endPc) [miniTakenBranch addObject:endPc];
        } else if ([lineType isEqualToString:@"else"]) {

        } else if ([lineType isEqualToString:@"endif"]) {

        } else if ([lineType isEqualToString:@"for_to"]) {
            NSString *varName = line[@"var"];
            double start = [[ExpressionEvaluator evaluate:line[@"start"] withStore:_store executor:self] doubleValue];
            double stop = [[ExpressionEvaluator evaluate:line[@"stop"] withStore:_store executor:self] doubleValue];
            double step = [[ExpressionEvaluator evaluate:line[@"step"] withStore:_store executor:self] doubleValue];
            [_store setValue:[NSString stringWithFormat:@"%g", start] forName:varName];
            BOOL shouldRun = YES;
            if (step == 0.0) shouldRun = NO;
            else if (step > 0.0 && start > stop) shouldRun = NO;
            else if (step < 0.0 && start < stop) shouldRun = NO;
            if (!shouldRun) {
                NSNumber *nextPc = miniForToNext[@(pc)];
                if (nextPc) { pc = [nextPc unsignedIntegerValue] + 1; continue; }
            }
            NSDictionary *ctx = @{
                @"type": @"for_to",
                @"forPC": @(pc),
                @"nextPC": miniForToNext[@(pc)] ?: @(endPC),
                @"varName": varName,
                @"stop": @(stop),
                @"step": @(step),
                @"current": @(start)
            };
            [miniLoopStack addObject:ctx];
        } else if ([lineType isEqualToString:@"next"]) {
            if ([miniLoopStack count] > 0) {
                NSMutableDictionary *ctx = [[miniLoopStack lastObject] mutableCopy];
                NSString *loopType = ctx[@"type"];
                if ([loopType isEqualToString:@"for_to"]) {
                    double current = [ctx[@"current"] doubleValue] + [ctx[@"step"] doubleValue];
                    double stop = [ctx[@"stop"] doubleValue];
                    double step = [ctx[@"step"] doubleValue];
                    BOOL done = (step > 0.0) ? (current > stop + 1e-12) : (current < stop - 1e-12);
                    if (!done) {
                        [miniLoopStack removeLastObject];
                        ctx[@"current"] = @(current);
                        [miniLoopStack addObject:ctx];
                        [_store setValue:[NSString stringWithFormat:@"%g", current] forName:ctx[@"varName"]];
                        pc = [ctx[@"forPC"] unsignedIntegerValue] + 1;
                        continue;
                    }
                    [miniLoopStack removeLastObject];
                }
            }
        } else if ([lineType isEqualToString:@"for_in"]) {
            NSString *arrayName = line[@"array"];
            NSString *varName = line[@"var"];
            id val = [_store valueForName:arrayName];
            NSArray *arr;
            if ([val isKindOfClass:[NSArray class]]) arr = (NSArray *)val;
            else if (val) arr = @[val];
            else arr = @[];
            if ([arr count] == 0) {
                NSNumber *nextPc = miniForToNext[@(pc)];
                if (nextPc) { pc = [nextPc unsignedIntegerValue] + 1; continue; }
            }
            NSDictionary *ctx = @{
                @"type": @"for_in",
                @"forPC": @(pc),
                @"nextPC": miniForToNext[@(pc)] ?: @(endPC),
                @"varName": varName,
                @"array": arr,
                @"index": @(0)
            };
            [miniLoopStack addObject:ctx];
            [_store setValue:arr[0] forName:varName];
        } else if ([lineType isEqualToString:@"while"]) {
            NSString *cond = line[@"condition"];
            NSString *result = [ExpressionEvaluator evaluate:cond withStore:_store executor:self];
            BOOL isTrue = (result && [result integerValue] != 0);
            if (!isTrue) {
                NSNumber *wendPc = miniWhileToDo[@(pc)];
                if (wendPc) { pc = [wendPc unsignedIntegerValue] + 1; continue; }
            }
        } else if ([lineType isEqualToString:@"wend"]) {
            NSNumber *whilePc = miniWendToDo[@(pc)];
            if (whilePc) { pc = [whilePc unsignedIntegerValue]; continue; }
        } else if ([lineType isEqualToString:@"do"]) {

        } else if ([lineType isEqualToString:@"until"]) {
            NSString *cond = line[@"condition"];
            NSString *result = [ExpressionEvaluator evaluate:cond withStore:_store executor:self];
            BOOL isTrue = (result && [result integerValue] != 0);
            if (!isTrue) {
                NSNumber *doPc = miniUntilToDo[@(pc)];
                if (doPc) { pc = [doPc unsignedIntegerValue]; continue; }
            }
        } else if ([lineType isEqualToString:@"exitloop"]) {
            NSInteger level = [line[@"level"] integerValue];
            for (NSInteger i = 0; i < level && [miniLoopStack count] > 0; i++) {
                [miniLoopStack removeLastObject];
            }

            break;
        } else if ([lineType isEqualToString:@"continueloop"]) {
            if ([miniLoopStack count] > 0) {
                NSDictionary *ctx = [miniLoopStack lastObject];
                pc = [ctx[@"nextPC"] unsignedIntegerValue];
                continue;
            }
        } else if ([lineType isEqualToString:@"dim"]) {
            NSString *varName = line[@"name"];
            NSUInteger size = [line[@"size"] integerValue];
            for (NSUInteger i = 0; i < size; i++) {
                [_store setArrayElement:@"" atIndex:i forName:varName];
            }
        } else if ([lineType isEqualToString:@"const"]) {
            NSString *varName = line[@"name"];
            NSString *valueExpr = line[@"value"];
            NSString *evaluated = [ExpressionEvaluator evaluate:valueExpr withStore:_store executor:self];
            [_store setConst:varName value:(evaluated ?: valueExpr)];
        }

        pc++;
    }

    return retVal;
}

@end
