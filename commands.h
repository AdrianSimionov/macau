#ifndef COMMANDS_H
#define COMMANDS_H

#import <Foundation/Foundation.h>
#import "variables.h"

@class CommandRegistry;

@interface CommandExecutor : NSObject

@property (nonatomic, readonly) CommandRegistry *registry;

@property (nonatomic, strong) NSDictionary *userFunctions;

@property (nonatomic, strong) NSArray *parsedLines;

@property (nonatomic, weak) VariableStore *store;

- (id)executeUserFunction:(NSString *)name args:(NSArray *)args;

- (BOOL)executeCommand:(NSDictionary *)command withStore:(VariableStore *)store;

- (id)executeParsed:(NSDictionary *)parsed withStore:(VariableStore *)store;

@end

#endif
