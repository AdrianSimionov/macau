#ifndef VARIABLES_H
#define VARIABLES_H

#import <Foundation/Foundation.h>

@class CommandExecutor;

@interface VariableStore : NSObject

@property (nonatomic, assign) NSInteger errorValue;
@property (nonatomic, assign) NSInteger extendedValue;

@property (nonatomic, strong) NSString *scriptDir;
@property (nonatomic, strong) NSString *scriptName;

@property (nonatomic, weak) CommandExecutor *commandExecutor;

- (void)setValue:(id)value forName:(NSString *)name;

- (id)valueForName:(NSString *)name;

- (void)setArrayElement:(NSString *)value atIndex:(NSUInteger)index forName:(NSString *)name;

- (NSString *)arrayElementAtIndex:(NSUInteger)index forName:(NSString *)name;

- (NSString *)resolveVariable:(NSString *)ref;

- (void)setConst:(NSString *)name value:(id)value;

- (BOOL)isConst:(NSString *)name;

- (void)setArray2DElement:(id)value atRow:(NSUInteger)row col:(NSUInteger)col forName:(NSString *)name;

- (NSString *)array2DElementAtRow:(NSUInteger)row col:(NSUInteger)col forName:(NSString *)name;

- (NSString *)macroValue:(NSString *)name;

- (NSInteger)arraySizeForName:(NSString *)name;

- (void)declareMapForName:(NSString *)name;

- (void)setMapValue:(id)value forKeyPath:(NSString *)keyPath inMap:(NSString *)mapName;

- (id)mapValueForKeyPath:(NSString *)keyPath inMap:(NSString *)mapName;

- (BOOL)isMapForName:(NSString *)name;

@end

#endif
