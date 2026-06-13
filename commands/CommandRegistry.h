#ifndef COMMAND_REGISTRY_H
#define COMMAND_REGISTRY_H

#import <Foundation/Foundation.h>

@class VariableStore;

typedef id (^CommandHandler)(NSArray *args, VariableStore *store);

@interface CommandRegistry : NSObject

- (void)registerCommand:(NSString *)name handler:(CommandHandler)handler;

- (id)executeCommand:(NSString *)name args:(NSArray *)args store:(VariableStore *)store;

- (BOOL)hasCommand:(NSString *)name;

@end

void RegisterAllCommands(CommandRegistry *registry);

#endif
