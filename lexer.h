#ifndef LEXER_H
#define LEXER_H
#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, ATokenType) {
    AToken_NUMBER, AToken_STRING, AToken_VARIABLE,
    AToken_FOR, AToken_IN, AToken_TO, AToken_STEP, AToken_NEXT, AToken_DIM,
    AToken_AND, AToken_OR, AToken_NOT, AToken_MOD,
    AToken_IF, AToken_THEN, AToken_ELSE, AToken_ELSEIF, AToken_ENDIF,
    AToken_WHILE, AToken_WEND, AToken_DO, AToken_UNTIL,
    AToken_EXITLOOP, AToken_CONTINUELOOP,
    AToken_SELECT, AToken_CASE, AToken_ENDSELECT, AToken_SWITCH, AToken_ENDSWITCH,
    AToken_LOCAL, AToken_GLOBAL, AToken_STATIC, AToken_CONST, AToken_ENUM, AToken_REDIM,
    AToken_CONTINUECASE,
    AToken_FUNC, AToken_ENDFUNC, AToken_RETURN,
    AToken_WITH, AToken_ENDWITH,
    AToken_PLUS, AToken_MINUS, AToken_MULTIPLY, AToken_DIVIDE, AToken_POWER, AToken_AMP,
    AToken_EQ, AToken_EQEQ, AToken_NE, AToken_LT, AToken_GT, AToken_LTE, AToken_GTE,
    AToken_PLUSEQ, AToken_MINUSEQ, AToken_MULEQ, AToken_DIVEQ, AToken_AMPEQ,
    AToken_LPAREN, AToken_RPAREN, AToken_LBRACKET, AToken_RBRACKET, AToken_COMMA,
    AToken_QUESTION, AToken_COLON, AToken_DOT,
    AToken_TRUE, AToken_FALSE, AToken_DEFAULT, AToken_NULL,
    AToken_NEWLINE, AToken_EOF, AToken_COMMENT, AToken_UNKNOWN,
};

@interface Token : NSObject
@property (nonatomic, assign) ATokenType type;
@property (nonatomic, strong) NSString *value;
@property (nonatomic, assign) NSUInteger line;
@property (nonatomic, assign) NSUInteger column;
+ (instancetype)type:(ATokenType)type value:(NSString *)value line:(NSUInteger)line column:(NSUInteger)column;
- (NSString *)typeName;
@end

@interface Lexer : NSObject
+ (NSArray *)tokenizeSource:(NSString *)source;
+ (NSArray *)tokenizeExpression:(NSString *)expression;
@end
#endif
