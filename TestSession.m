#define PAD_TEST
#define main oldMain
#import <Cocoa/Cocoa.h>
static void recordFn(CGEventRef e) {}
#import "Pad.m"
#undef main
@interface Session : Pad
@property (copy) NSString *sample;
@property BOOL changed;
@end
@implementation Session
- (BOOL)sameField {
    return !self.changed;
}
- (id)voiceValue {
    return self.sample;
}
- (void)notice:(NSString *)s {
}
- (void)test {
    for (int i = 0; i < 21; i++)
        for (int j = 0; j < i; j++)
            assert(!NSIntersectsRect([self key:i], [self key:j]));
    NSPasteboard *pb = padClipboard();
    [pb clearContents];
    [pb setString:@"旧" forType:NSPasteboardTypeString];
    before = @"前旧后";
    range = NSMakeRange(1, 1);
    held = YES;
    self.sample = @"前部分后";
    [self collect:generation attempt:0 previous:@"部分"];
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:@"旧"]);
    held = NO;
    finishing = YES;
    [pb clearContents];
    [pb setString:@"中途复制" forType:NSPasteboardTypeString];
    NSString *msg = [@"这是一段很长的语音" stringByPaddingToLength:3000 withString:@"通勤" startingAtIndex:0];
    for (int i = 0; i < 20; i++)
        [self collect:generation attempt:i previous:nil];
    self.sample = [NSString stringWithFormat:@"前%@后", msg];
    for (int i = 0; i < 5; i++)
        [self collect:generation attempt:i + 20 previous:i ? msg : @"部分"];
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:msg]);
    before = @"原文";
    self.sample = before;
    finishing = YES;
    range = NSMakeRange(2, 0);
    [self collect:generation attempt:65 previous:nil];
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:msg]);
    before = @"原文";
    range = NSMakeRange(2, 0);
    finishing = YES;
    self.sample = @"原文刚说的话";
    assert([self allowEdit:10]);
    self.sample = @"";
    assert(!finishing && [[pb stringForType:NSPasteboardTypeString] isEqual:@"刚说的话"]);
    before = @"abc";
    range = NSMakeRange(3, 0);
    self.sample = before;
    finishing = YES;
    for (NSNumber *key in @[ @10, @5, @18 ]) {
        finishing = YES;
        assert([self allowEdit:key.intValue]);
        assert(!finishing);
        assert([[pb stringForType:NSPasteboardTypeString] isEqual:@"刚说的话"]);
    }
    before = @"abc";
    range = NSMakeRange(3, 0);
    finishing = YES;
    self.sample = @"abc短句";
    assert([self allowEdit:5]);
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:@"短句"]);
    before = @"abc";
    range = NSMakeRange(3, 0);
    finishing = YES;
    self.changed = YES;
    assert([self allowEdit:10] && !finishing);
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:@"短句"]);
    self.changed = NO;
    finishing = YES;
    before = @"abc";
    range = NSMakeRange(3, 0);
    NSInteger stale = generation;
    [self prepareVoice];
    assert(!finishing);
    self.sample = @"abc不能复制这句话";
    [self collect:stale attempt:1 previous:nil];
    assert([[pb stringForType:NSPasteboardTypeString] isEqual:@"短句"]);
    // An inactive external field must be discarded before asking for its value.
    draftMode = NO;
    voicePID = 0;
    before = @"";
    field = [NSObject new];
    [self copyVoicePart:@"原句"];
    assert(copiedField);
    [self refreshVoiceClipboard];
    assert(!copiedField && !copiedBefore && !copiedVoice);
    [pb releaseGlobally];
    NSLog(@"PASS clipboard and focus");
}
@end
int main() {
    @autoreleasepool {
        [[Session new] test];
    }
}
