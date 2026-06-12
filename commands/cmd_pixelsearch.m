#import "CommandRegistry.h"
#import "cmd_pixelsearch.h"
#import "variables.h"
#import "pixel_utils.h"
#import <AppKit/AppKit.h>

id handlePixelSearch(NSArray *args, VariableStore *store) {

    if ([args count] < 5) return @"";

    NSInteger left   = [args[0] integerValue];
    NSInteger top    = [args[1] integerValue];
    NSInteger right  = [args[2] integerValue];
    NSInteger bottom = [args[3] integerValue];
    NSString *colorStr = [args[4] description];

    NSInteger shadeVariation = ([args count] >= 6) ? [args[5] integerValue] : 0;
    NSInteger step = ([args count] >= 7) ? [args[6] integerValue] : 1;
    if (step < 1) step = 1;

    unsigned int targetR = 0, targetG = 0, targetB = 0;
    NSString *hex = colorStr;
    if ([hex hasPrefix:@"0x"] || [hex hasPrefix:@"0X"]) {
        hex = [hex substringFromIndex:2];
    }
    if ([hex length] >= 6) {
        NSScanner *scanner = [NSScanner scannerWithString:[hex substringToIndex:6]];
        unsigned int rgb;
        if ([scanner scanHexInt:&rgb]) {
            targetR = (rgb >> 16) & 0xFF;
            targetG = (rgb >> 8) & 0xFF;
            targetB = rgb & 0xFF;
        }
    }

    NSInteger width  = right - left + 1;
    NSInteger height = bottom - top + 1;
    if (width <= 0 || height <= 0) return @"";

    CGImageRef regionImage = CaptureScreenRegion(left, top, width, height);
    if (!regionImage) return @"";

    UInt8 *pixels = calloc(width * height * 4, 1);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(
        pixels, width, height, 8, width * 4, colorSpace,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big
    );
    CGColorSpaceRelease(colorSpace);
    CGContextDrawImage(ctx, CGRectMake(0, 0, width, height), regionImage);
    CGContextRelease(ctx);
    CFRelease(regionImage);

    for (NSInteger y = 0; y < height; y += step) {
        for (NSInteger x = 0; x < width; x += step) {
            NSInteger offset = (y * width + x) * 4;
            UInt8 r = pixels[offset];
            UInt8 g = pixels[offset + 1];
            UInt8 b = pixels[offset + 2];

            NSInteger dr = labs((NSInteger)r - (NSInteger)targetR);
            NSInteger dg = labs((NSInteger)g - (NSInteger)targetG);
            NSInteger db = labs((NSInteger)b - (NSInteger)targetB);

            if (dr <= shadeVariation && dg <= shadeVariation && db <= shadeVariation) {
                free(pixels);
                return @[@(left + x), @(top + y)];
            }
        }
    }

    free(pixels);
    return @"";
}

void CmdRegister_PixelSearch(CommandRegistry *registry) {
    [registry registerCommand:@"PixelSearch" handler:^id(NSArray *args, VariableStore *store) {
        return handlePixelSearch(args, store);
    }];
}
