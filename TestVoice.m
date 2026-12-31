#import <Cocoa/Cocoa.h>
#define PAD_TEST
#define main padMain
static NSMutableString *events;
static void recordFn(CGEventRef ev) {
    assert(CGEventGetIntegerValueField(ev, kCGKeyboardEventKeycode) == 63);
    [events appendString:CGEventGetFlags(ev) & kCGEventFlagMaskSecondaryFn ? @"D" : @"U"];
}
#import "Pad.m"
#undef main
static void waitFor(double seconds) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (end.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:end];
}
@interface Probe : Pad
@property BOOL changed;
@end
@implementation Probe
- (BOOL)sameField {
    return !self.changed;
}
- (BOOL)voiceInputReady {
    return YES;
}
- (void)test {
    prefs = [[NSUserDefaults alloc] initWithSuiteName:@"org.saykey.VoiceTests"];
    [prefs setBool:NO forKey:@"holdOnly"];
    events = [NSMutableString string];
    [self armHold:YES];
    [self liftVoice];
    waitFor(.38);
    assert([events isEqual:@"DUDU"] && listening && !held);
    [self endVoice];
    waitFor(.08);
    assert([events isEqual:@"DUDUDU"] && finishing && !fnDown);
    [self clearVoice];
    [events setString:@""];
    [self armHold:YES];
    waitFor(.4);
    assert(held);
    [self liftVoice];
    assert([events isEqual:@"DU"] && !held);
    [self clearVoice];
    [events setString:@""];
    [self armHold:YES];
    [self liftVoice];
    self.changed = YES;
    waitFor(.37);
    assert([events isEqual:@"DU"] && !pending && !listening);
    self.changed = NO;
    [events setString:@""];
    [self armHold:YES];
    [self liftVoice];
    [self clearVoice];
    waitFor(.36);
    assert([events isEqual:@"DU"] && !fnDown);
    [prefs setBool:YES forKey:@"holdOnly"];
    [events setString:@""];
    [self armHold:NO];
    [self liftVoice];
    waitFor(.34);
    assert(!events.length);
    [self armHold:YES];
    waitFor(.05);
    [self applicationWillTerminate:[NSNotification notificationWithName:NSApplicationWillTerminateNotification
                                                                 object:nil]];
    assert([events isEqual:@"DU"] && !held);
    NSLog(@"PASS voice tap, hold, interruption and balanced releases");
}
@end
int main() {
    @autoreleasepool {
        [[Probe new] test];
    }
}
