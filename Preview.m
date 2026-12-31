#define main appMain
#import "Pad.m"
#undef main
int main() {
    @autoreleasepool {
        [NSApplication sharedApplication];
        names = @[
            @"Esc", @"←", @"→", @"↑", @"↓", @"⌫ 删除", @"Y", @"N", @"空格", @"语音", @"↵ 回车", @"−", @"1:1",
            @"+", @"↘", @"选择", @"全选", @"复制", @"粘贴"
        ];
        for (int mode = 0; mode < 3; mode++) {
            PadRect bounds = pad_rect(-3, mode);
            Pad *v = [[Pad alloc] initWithFrame:NSMakeRect(0, 0, bounds.w, bounds.h)];
            [v setValue:@(-1) forKey:@"down"];
            [v setValue:@(1.0) forKey:@"scale"];
            [v setValue:@YES forKey:@"lastPermission"];
            [v setValue:@(mode == 2) forKey:@"commute"];
            [v setValue:@(mode == 1) forKey:@"mini"];
            NSBitmapImageRep *rep = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
            [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
            [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
                writeToFile:@[ @"preview.png", @"mini.png", @"commute.png" ][mode]
                 atomically:YES];
        }
    }
}
