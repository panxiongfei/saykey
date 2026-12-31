// Draw an original icon at each pixel density using only AppKit.
#import <Cocoa/Cocoa.h>
static NSColor *color(int n) {
    return [NSColor colorWithSRGBRed:(n >> 16) / 255.
                               green:((n >> 8) & 255) / 255.
                                blue:(n & 255) / 255.
                               alpha:1];
}
static void tile(double x, double y, double w, double h, double radius, int a, int b) {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x, y, w, h)
                                                         xRadius:radius
                                                         yRadius:radius];
    [[[NSGradient alloc] initWithStartingColor:color(a) endingColor:color(b)] drawInBezierPath:path angle:90];
}
static void render(int size, NSString *file) {
    NSBitmapImageRep *image = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil
                                                                      pixelsWide:size
                                                                      pixelsHigh:size
                                                                   bitsPerSample:8
                                                                 samplesPerPixel:4
                                                                        hasAlpha:YES
                                                                        isPlanar:NO
                                                                  colorSpaceName:NSDeviceRGBColorSpace
                                                                     bytesPerRow:0
                                                                    bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:image];
    NSAffineTransform *scale = [NSAffineTransform transform];
    [scale scaleBy:size / 1024.];
    [scale concat];
    tile(98, 98, 828, 828, 185, 0x101c30, 0x31455d);
    tile(190, 272, 644, 480, 98, 0x142739, 0x132336);
    for (int j = 0; j < 2; j++)
        for (int i = 0; i < 2; i++)
            tile(222 + i * 454, 449 + j * 143, 126, 124, 28, 0x96b7df, 0xeaf6ff);
    tile(222, 308, 580, 106, 27, 0x8bb7ef, 0xc4dfff);
    tile(370, 449, 284, 267, 53, 0x30c4ac, 0x9df9dc);
    double heights[] = {48, 112, 177, 86, 49};
    for (int i = 0; i < 5; i++)
        tile(420 + i * 40, 583 - heights[i] / 2, 24, heights[i], 12, 0x0e2d3b, 0x142f4c);
    [NSGraphicsContext restoreGraphicsState];
    if (![[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file
                                                                                   atomically:YES])
        exit(2);
}
int main() {
    @autoreleasepool {
        for (NSNumber *side in @[ @16, @32, @128, @256, @512 ])
            for (int factor = 1; factor <= 2; factor++) {
                render(side.intValue * factor,
                       [NSString stringWithFormat:@"target/Pad.iconset/icon_%@x%@%@.png", side, side,
                                                  factor == 2 ? @"@2x" : @""]);
            }
    }
}
