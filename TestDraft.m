#define PAD_TEST
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
static void recordFn(CGEventRef e) { abort(); }
#define CGEventPost(t, e) abort()
#define CGEventPostToPid(p, e) abort()
#define CGPreflightPostEventAccess() true
#define IsSecureEventInputEnabled() false
#define CGEventSourceFlagsState(s) 0
#define main padMain
#import "Pad.m"
#undef main
@interface DraftTest : Pad
@end
@implementation DraftTest
- (BOOL)draftFocused {
    return YES;
}
- (BOOL)canCollect {
    return YES;
}
- (void)test {
    [self buildDraft];
    draftText.string = [@"通勤记录" stringByPaddingToLength:3000 withString:@"甲乙" startingAtIndex:0];
    [draftText.layoutManager ensureLayoutForTextContainer:draftText.textContainer];
    assert(draftText.frame.size.height > draftScroll.contentSize.height);
    [self copyWholeDraft:nil];
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:draftText.string]);
    draftText.string = @"左边🌊右边";
    [draftText setSelectedRange:NSMakeRange(4, 0)];
    [draftText deleteBackward:nil];
    assert([draftText.string isEqual:@"左边右边"]);
    draftMode = YES;
    before = [draftText.string copy];
    range = draftText.selectedRange;
    [draftText insertText:@"新句子" replacementRange:range];
    finishing = YES;
    assert([self allowEdit:10]);
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"新句子"]);
    // 未提交的标记文本不再卡住按键：先复制可见识别结果，再让按键继续
    draftText.string = @"";
    draftMode = YES;
    before = @"";
    range = NSMakeRange(0, 0);
    [draftText setMarkedText:@"刚才录完" selectedRange:NSMakeRange(4, 0) replacementRange:NSMakeRange(0, 0)];
    finishing = YES;
    assert([self allowEdit:10]);
    assert(!finishing && [self draftFocused]);
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"刚才录完"]);
    // 最后几个字晚到：复制/粘贴前回源补全剪贴板
    [draftText unmarkText];
    [draftText insertText:@"这段音之后" replacementRange:NSMakeRange(4, 0)];
    [self refreshVoiceClipboard];
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"刚才录完这段音之后"]);
    // 模拟已结束的补全窗口。后续的编辑不能再被粘贴键读取。
    [self watchVoice:watchToken step:10];
    [draftText insertText:@"新编辑" replacementRange:NSMakeRange(draftText.string.length, 0)];
    [self refreshVoiceClipboard];
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"刚才录完这段音之后"]);
    assert(!copiedVoice && !copiedBefore && !copiedField);
    before = @"";
    range = NSMakeRange(0, 0);
    [self copyVoicePart:draftText.string];
    // 用户自己复制了别的内容时，不覆盖剪贴板
    [padClipboard() clearContents];
    [padClipboard() setString:@"别的东西" forType:NSPasteboardTypeString];
    [draftText insertText:@"。" replacementRange:NSMakeRange(draftText.string.length, 0)];
    [self refreshVoiceClipboard];
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"别的东西"]);
    assert(!copiedVoice && !copiedBefore && !copiedField);
    // An expired deadline must also block a refresh before the timer runs.
    before = @"";
    [self copyVoicePart:@"原句"];
    watchDeadline = [NSDate timeIntervalSinceReferenceDate] - 1;
    draftText.string = @"原句后续编辑";
    [self refreshVoiceClipboard];
    assert(!copiedVoice && !copiedBefore);
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"原句"]);
    // A larger, unrelated replacement is not a suffix.
    before = @"";
    [self copyVoicePart:@"原句"];
    draftText.string = @"无关的替换内容";
    [self refreshVoiceClipboard];
    assert(!copiedVoice && !copiedBefore);
    assert([[padClipboard() stringForType:NSPasteboardTypeString] isEqual:@"原句"]);
    before = @"";
    [self copyVoicePart:draftText.string];
    [self dismissDraft:nil];
    assert(!copiedVoice && !copiedBefore && !copiedField);
    assert(!draftText.string.length);
    [padClipboard() releaseGlobally];
    NSLog(@"PASS scrollable draft");
}
@end
int main() {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [[DraftTest new] test];
    }
}
