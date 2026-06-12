#ifndef EVALUATOR_H
#define EVALUATOR_H

#import <Foundation/Foundation.h>

@class VariableStore;
@class CommandRegistry;
@class CommandExecutor;

@interface ExpressionEvaluator : NSObject

+ (NSString *)evaluate:(NSString *)expression withStore:(VariableStore *)store;

+ (NSString *)evaluate:(NSString *)expression withStore:(VariableStore *)store executor:(CommandExecutor *)executor;

@end

#endif
