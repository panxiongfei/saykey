#define main padMain
#import "Pad.m"
#undef main
@interface Bar : Pad
@end
@implementation Bar
- (void)press:(int)i {
    NSRect r = [self key:i];
    NSPoint pt = [self convertPoint:NSMakePoint(NSMidX(r), NSMidY(r)) toView:nil];
    NSEvent *e = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp
                                    location:pt
                               modifierFlags:0
                                   timestamp:0
                                windowNumber:panel.windowNumber
                                     context:nil
                                 eventNumber:1
                                  clickCount:1
                                    pressure:0];
    assert([self hit:e] == i);
    down = i;
    [self mouseUp:e];
}
- (void)test {
    prefs = [[NSUserDefaults alloc] initWithSuiteName:@"org.saykey.PadTestOnly"];
    panel = [[FloatPanel alloc]
        initWithContentRect:NSMakeRect(30, 30, 568, 275)
                  styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless
                    backing:NSBackingStoreBuffered
                      defer:NO];
    panel.alphaValue = 0;
    panel.ignoresMouseEvents = YES;
    panel.contentView = self;
    [panel orderFrontRegardless];
    for (NSNumber *n in @[ @0.8, @1.2, @2 ]) {
        scale = n.doubleValue;
        [self place:NSMakePoint(20, 30)];
        for (int i = 0; i < 21; i++)
            assert(NSContainsRect(self.bounds, [self key:i]));
        down = -2;
        start = NSEvent.mouseLocation;
        origin = panel.frame.origin;
        [self mouseDragged:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDragged
                                              location:NSZeroPoint
                                         modifierFlags:0
                                             timestamp:0
                                          windowNumber:panel.windowNumber
                                               context:nil
                                           eventNumber:1
                                            clickCount:1
                                              pressure:0]];
        assert(down == -2);
        down = -1;
        [self press:14];
        assert(mini && fabs(self.bounds.size.width - 202) < .1);
        [self press:14];
        assert(!mini && fabs(self.bounds.size.width - 568) < .1);
        [self press:14];
        [self press:19];
        assert(!panel.visible);
        [self toggle:nil];
        assert(panel.visible && !mini);
        [self press:19];
        assert(!panel.visible);
        [self applicationShouldHandleReopen:NSApp hasVisibleWindows:NO];
        assert(panel.visible);
        [self changeMode:nil];
        assert(commute && fabs(self.bounds.size.width - 424) < .1);
        [self press:14];
        assert(mini);
        [self press:14];
        assert(commute && !mini);
        [self press:19];
        assert(!panel.visible);
        [self toggle:nil];
        assert(panel.visible && commute);
        [self press:21];
        assert(!commute && fabs(self.bounds.size.width - 568) < .1);
        [self press:12];
        assert(scale == 1);
    }
    NSLog(@"PASS toolbar");
}
@end
int main() {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [[Bar new] test];
    }
}
