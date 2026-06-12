#ifndef PIXEL_UTILS_H
#define PIXEL_UTILS_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@class NSColor;

NSColor *GetPixelColor(NSInteger x, NSInteger y);

CGImageRef CaptureScreenRegion(NSInteger x, NSInteger y, NSInteger width, NSInteger height);

#endif
