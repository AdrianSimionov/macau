#import "CommandRegistry.h"
#import "variables.h"

@implementation CommandRegistry {
    NSMutableDictionary *_handlers;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _handlers = [NSMutableDictionary new];
    }
    return self;
}

- (void)registerCommand:(NSString *)name handler:(CommandHandler)handler {
    _handlers[[name lowercaseString]] = [handler copy];
}

- (id)executeCommand:(NSString *)name args:(NSArray *)args store:(VariableStore *)store {
    CommandHandler handler = _handlers[[name lowercaseString]];
    if (!handler) {
        fprintf(stderr, "Unknown command: %s\n", [name UTF8String]);
        return nil;
    }
    return handler(args, store);
}

- (BOOL)hasCommand:(NSString *)name {
    return _handlers[[name lowercaseString]] != nil;
}

@end

extern void CmdRegister_MouseGetPos(CommandRegistry *registry);
extern void CmdRegister_Sleep(CommandRegistry *registry);
extern void CmdRegister_ConsoleWrite(CommandRegistry *registry);
extern void CmdRegister_MouseMove(CommandRegistry *registry);
extern void CmdRegister_MouseClick(CommandRegistry *registry);
extern void CmdRegister_Send(CommandRegistry *registry);
extern void CmdRegister_MouseDown(CommandRegistry *registry);
extern void CmdRegister_MouseUp(CommandRegistry *registry);
extern void CmdRegister_MouseClickDrag(CommandRegistry *registry);
extern void CmdRegister_MouseGetCursor(CommandRegistry *registry);
extern void CmdRegister_MouseWheel(CommandRegistry *registry);
extern void CmdRegister_PixelGetColor(CommandRegistry *registry);
extern void CmdRegister_PixelSearch(CommandRegistry *registry);
extern void CmdRegister_PixelChecksum(CommandRegistry *registry);
extern void CmdRegister_StringFuncs(CommandRegistry *registry);
extern void CmdRegister_MathFuncs(CommandRegistry *registry);
extern void CmdRegister_TypeFuncs(CommandRegistry *registry);
extern void CmdRegister_ProcessFuncs(CommandRegistry *registry);
extern void CmdRegister_FileFuncs(CommandRegistry *registry);
extern void CmdRegister_ClipboardFuncs(CommandRegistry *registry);
extern void CmdRegister_WindowFuncs(CommandRegistry *registry);
extern void CmdRegister_CallbackFuncs(CommandRegistry *registry);
extern void CmdRegister_MiscFuncs(CommandRegistry *registry);
extern void CmdRegister_BinaryFuncs(CommandRegistry *registry);
extern void CmdRegister_ExtraFuncs(CommandRegistry *registry);

void RegisterAllCommands(CommandRegistry *registry) {
    CmdRegister_MouseGetPos(registry);
    CmdRegister_Sleep(registry);
    CmdRegister_ConsoleWrite(registry);
    CmdRegister_MouseMove(registry);
    CmdRegister_MouseClick(registry);
    CmdRegister_Send(registry);
    CmdRegister_MouseDown(registry);
    CmdRegister_MouseUp(registry);
    CmdRegister_MouseClickDrag(registry);
    CmdRegister_MouseGetCursor(registry);
    CmdRegister_MouseWheel(registry);
    CmdRegister_PixelGetColor(registry);
    CmdRegister_PixelSearch(registry);
    CmdRegister_PixelChecksum(registry);
    CmdRegister_StringFuncs(registry);
    CmdRegister_MathFuncs(registry);
    CmdRegister_TypeFuncs(registry);
    CmdRegister_ProcessFuncs(registry);
    CmdRegister_FileFuncs(registry);
    CmdRegister_ClipboardFuncs(registry);
    CmdRegister_WindowFuncs(registry);
    CmdRegister_CallbackFuncs(registry);
    CmdRegister_MiscFuncs(registry);
    CmdRegister_BinaryFuncs(registry);
    CmdRegister_ExtraFuncs(registry);
}
