#import "CommandRegistry.h"
#import "cmd_pixelgetcolor.h"
#import "variables.h"
#import "pixel_utils.h"
#import <AppKit/AppKit.h>

id handlePixelGetColor(NSArray *args, VariableStore *store) {
    if ([args count] < 2) return @"0";

    NSInteger x = [args[0] integerValue];
    NSInteger y = [args[1] integerValue];

    NSColor *color = GetPixelColor(x, y);
    if (!color) return @"0";

    NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];
    if (!rgb) return @"0";

    CGFloat r, g, b, a;
    [rgb getRed:&r green:&g blue:&b alpha:&a];

    UInt8 ri = (UInt8)(r * 255);
    UInt8 gi = (UInt8)(g * 255);
    UInt8 bi = (UInt8)(b * 255);

    return [NSString stringWithFormat:@"0x%02X%02X%02X", ri, gi, bi];
}

void CmdRegister_PixelGetColor(CommandRegistry *registry) {
    [registry registerCommand:@"PixelGetColor" handler:^id(NSArray *args, VariableStore *store) {
        return handlePixelGetColor(args, store);
    }];
}
