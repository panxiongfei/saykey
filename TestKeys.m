#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
static int count, expected;
static CGEventFlags flags;
static void capture(CGEventRef ev) {
    assert(CGEventGetType(ev) == (count % 2 ? kCGEventKeyUp : kCGEventKeyDown));
    assert(CGEventGetIntegerValueField(ev, kCGKeyboardEventKeycode) == expected);
    assert(CGEventGetFlags(ev) == flags);
    if (expected == 16 || expected == 45 || expected == 51) {
        UniChar c = 0;
        UniCharCount n = 0;
        CGEventKeyboardGetUnicodeString(ev, 1, &n, &c);
        assert(n == 1 && c == (expected == 16 ? 'y' : expected == 45 ? 'n' : 127));
    }
    count++;
}
#define CGEventPost(t, e) capture(e)
#define CGEventPostToPid(p, e) capture(e)
#define CGPreflightPostEventAccess() true
#define IsSecureEventInputEnabled() false
#define CGEventSourceFlagsState(s) 0
#define main padMain
#import "Pad.m"
#undef main
@interface KeyProbe : Pad
@end
@implementation KeyProbe
- (void)check {
    target = front();
    assert(target > 1);
    int keys[] = {53, 123, 124, 126, 125, 51, 16, 45, 49, -1, 36, -1, -1, -1, -1, -1, 0, 8, 9};
    for (int i = 0; i < 19; i++) {
        NSRect r = [self key:i];
        assert(NSContainsRect(NSMakeRect(0, 0, 568, 275), r));
        if (keys[i] < 0)
            continue;
        expected = keys[i];
        flags = i >= 16 ? kCGEventFlagMaskCommand : 0;
        count = 0;
        [self sendKey:i];
        assert(count == 2);
    }
    [self sendKey:15];
    flags = kCGEventFlagMaskShift;
    expected = 123;
    count = 0;
    [self sendKey:1];
    assert(count == 2);
    NSLog(@"PASS keys and layout");
}
@end
int main() {
    @autoreleasepool {
        [[KeyProbe new] check];
    }
}
