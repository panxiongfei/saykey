#import <Cocoa/Cocoa.h>
#include "Core.h"
@interface Baseline : NSObject {
    BOOL mini;
}
@end
@implementation Baseline
- (NSRect)key:(int)i {
    if (i == 19)
        return NSMakeRect(mini ? 134 : 500, 1, 56, 44);
    if (i == 20)
        return NSMakeRect(384, 1, 56, 44);
    if (i == 14)
        return NSMakeRect(mini ? 68 : 442, 1, mini ? 64 : 56, 44);
    if (i >= 15)
        return NSMakeRect(12 + 138 * (i - 15), 123, 130, 64);
    if (i >= 11)
        return NSMakeRect(i == 11 ? 216 : i == 12 ? 262 : 336, 1, i == 12 ? 74 : 46, 44);
    if (i < 5)
        return NSMakeRect(12 + 110 * i, 195, i == 4 ? 104 : 102, 68);
    if (i == 5)
        return NSMakeRect(244, 47, 88, 68);
    double x[] = {12, 84, 156, 340, 460}, w[] = {64, 64, 80, 112, 96};
    return NSMakeRect(x[i - 6], 47, w[i - 6], 68);
}
- (int)hitPoint:(NSPoint)p {
    for (int i = 0; i < 21; i++)
        if (NSPointInRect(p, [self key:i]))
            return i;
    return p.y < 47 ? -2 : -1;
}
@end
int main() {
    @autoreleasepool {
        Baseline *b = [Baseline new];
        for (int k = 0; k < 6; k++) {
            long sum = 0;
            double t = NSProcessInfo.processInfo.systemUptime;
            for (int i = 0; i < 1000000; i++) {
                NSPoint p = NSMakePoint(i % 568, (i * 7) % 275);
                sum += k % 2 ? pad_hit(p.x, p.y, false) : [b hitPoint:p];
            }
            printf("%s %.2f ms (%ld)\n", k % 2 ? "Rust" : "ObjC",
                   (NSProcessInfo.processInfo.systemUptime - t) * 1000, sum);
        }
    }
}
