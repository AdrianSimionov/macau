#ifndef PARSER_H
#define PARSER_H

#import <Foundation/Foundation.h>

@interface ScriptParser : NSObject

- (NSDictionary *)parseLine:(NSString *)line;

- (NSDictionary *)parseLineTokens:(NSArray *)tokens;

@end

#endif
