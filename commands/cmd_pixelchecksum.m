#import "CommandRegistry.h"
#import "cmd_pixelchecksum.h"
#import "variables.h"
#import "pixel_utils.h"
#import <AppKit/AppKit.h>

id handlePixelChecksum(NSArray *args, VariableStore *store) {

    if ([args count] < 4) return @"0";

    NSInteger left   = [args[0] integerValue];
    NSInteger top    = [args[1] integerValue];
    NSInteger right  = [args[2] integerValue];
    NSInteger bottom = [args[3] integerValue];
    NSInteger step = ([args count] >= 5) ? [args[4] integerValue] : 1;
    if (step < 1) step = 1;

    NSInteger width  = right - left + 1;
    NSInteger height = bottom - top + 1;
    if (width <= 0 || height <= 0) return @"0";

    CGImageRef regionImage = CaptureScreenRegion(left, top, width, height);
    if (!regionImage) return @"0";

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

    uint32_t a = 1, b = 0;
    const uint32_t MOD = 65521;

    for (NSInteger y = 0; y < height; y += step) {
        for (NSInteger x = 0; x < width; x += step) {
            NSInteger offset = (y * width + x) * 4;
            a = (a + pixels[offset])     % MOD;
            b = (b + a)                  % MOD;
            a = (a + pixels[offset + 1]) % MOD;
            b = (b + a)                  % MOD;
            a = (a + pixels[offset + 2]) % MOD;
            b = (b + a)                  % MOD;
        }
    }

    free(pixels);

    uint32_t checksum = (b << 16) | a;
    return [NSString stringWithFormat:@"%u", checksum];
}

void CmdRegister_PixelChecksum(CommandRegistry *registry) {
    [registry registerCommand:@"PixelChecksum" handler:^id(NSArray *args, VariableStore *store) {
        return handlePixelChecksum(args, store);
    }];
}
