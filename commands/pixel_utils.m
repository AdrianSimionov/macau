#import "pixel_utils.h"
#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

static CGImageRef CaptureRegionSync(NSInteger x, NSInteger y, NSInteger width, NSInteger height) {
    __block CGImageRef result = NULL;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);

    [SCScreenshotManager captureImageInRect:CGRectMake(x, y, width, height)
                          completionHandler:^(CGImageRef image, NSError *error) {
        if (image) result = CGImageRetain(image);
        dispatch_semaphore_signal(sem);
    }];

    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
    return result;
}

NSColor *GetPixelColor(NSInteger x, NSInteger y) {
    CGImageRef image = CaptureRegionSync(x, y, 1, 1);
    if (!image) return nil;

    UInt8 pixel[4] = {0};
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(
        pixel, 1, 1, 8, 4, colorSpace,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big
    );
    CGColorSpaceRelease(colorSpace);

    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), image);
    CGContextRelease(ctx);
    CFRelease(image);

    return [NSColor colorWithCalibratedRed:pixel[0] / 255.0
                                     green:pixel[1] / 255.0
                                      blue:pixel[2] / 255.0
                                     alpha:pixel[3] / 255.0];
}

CGImageRef CaptureScreenRegion(NSInteger x, NSInteger y, NSInteger width, NSInteger height) {
    return CaptureRegionSync(x, y, width, height);
}
