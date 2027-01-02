#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
static BOOL passportLinked, passportVoice, passportHold, passportPreferBLE;
static int passportFD = -1;
static NSPanel *panel;
static NSUserDefaults *prefs;
static NSStatusItem *tray;
static NSArray *names;
#include "Core.h"
static NSColor *rgb(int n) {
    return [NSColor colorWithRed:(n >> 16) / 255.
                           green:((n >> 8) & 255) / 255.
                            blue:(n & 255) / 255.
                           alpha:1];
}
static void box(NSRect r, int c, double rad) {
    [rgb(c) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:rad yRadius:rad] fill];
}
static void label(NSString *s, NSRect r, double size, int c) {
    NSDictionary *a = @{
        NSFontAttributeName : [NSFont systemFontOfSize:size weight:NSFontWeightMedium],
        NSForegroundColorAttributeName : rgb(c)
    };
    NSSize z = [s sizeWithAttributes:a];
    [s drawAtPoint:NSMakePoint(NSMidX(r) - z.width / 2, NSMidY(r) - z.height / 2) withAttributes:a];
}
static pid_t front(void) { return NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier; }
#include "Voice.h"
@interface DraftPanel : NSPanel
@end
@implementation DraftPanel
- (BOOL)canBecomeKeyWindow {
    return YES;
}
@end
@interface FloatPanel : NSPanel
@end
@implementation FloatPanel
- (BOOL)canBecomeKeyWindow {
    return NO;
}
- (BOOL)canBecomeMainWindow {
    return NO;
}
@end
@interface Pad : NSView <NSApplicationDelegate> {


    double scale;
    int down;
    NSPoint start, origin;
    pid_t target;
    BOOL commute, lastPermission, resumeDraft, mini, selecting;
    pid_t selectionPID;
    double lastVoice;
    NSString *hint;
    NSInteger seq, generation;
    int stableSamples;
    NSString *copyResult;
    BOOL fnDown, pending, listening, held, finishing, draftMode;
    pid_t voicePID;
    id field;
    NSString *before;
    NSRange range;
    NSString *copiedVoice, *copiedBefore;
    NSRange copiedRange;
    BOOL copiedDraft;
    id copiedField;
    NSInteger copiedClip, watchToken;
    NSTimeInterval watchDeadline;
    pid_t copiedPID;
    NSButton *closeDraft, *copyDraft;
    NSRunningApplication *priorApp;
    NSPanel *draft;
    NSTextView *draftText;
    NSScrollView *draftScroll;
    BOOL passportLinkedView;
}
@end
@interface Pad (Passport)
- (BOOL)passportReady;
- (void)startPassportVoice;
- (void)stopPassportVoice;
@end
@implementation Pad
- (BOOL)isFlipped {
    return YES;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)e {
    return YES;
}
- (BOOL)acceptsFirstResponder {
    return NO;
}
- (NSRect)key:(int)i {
    PadRect r = pad_rect(i, [self mode]);
    return NSMakeRect(r.x, r.y, r.w, r.h);
}
- (int)hit:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    return pad_hit(p.x, p.y, [self mode]);
}
#include "Face.inc"
- (void)centerAt:(NSPoint)center {
    CGFloat width = [self key:-3].size.width;
    [self place:NSMakePoint(center.x - width * scale / 2, center.y)];
    [self save];
}
- (void)changeMode:(id)sender {
    if (held || pending || finishing || listening) {
        [self notice:@"请先结束语音"];
        return;
    }
    NSRect f = panel.frame;
    commute = !commute;
    mini = NO;
    selecting = NO;
    [prefs setBool:commute forKey:@"commute"];
    for (NSMenuItem *item in tray.menu.itemArray)
        if (item.action == @selector(changeMode:))
            item.state = commute;
    [self centerAt:NSMakePoint(NSMidX(f), f.origin.y)];
    [self restoreDraft];
    [self notice:commute ? @"通勤模式" : @"完整键盘"];
}
- (void)place:(NSPoint)p {
    NSRect v = (panel.screen ?: NSScreen.mainScreen).visibleFrame;
    NSSize layout = [self key:-3].size;
    double w = layout.width, h = layout.height;
    scale = MIN(scale, MIN(v.size.width / w, v.size.height / h));
    NSSize z = NSMakeSize(round(w * scale), round(h * scale));
    p.x = round(MAX(v.origin.x, MIN(p.x, NSMaxX(v) - z.width)));
    p.y = round(MAX(v.origin.y, MIN(p.y, NSMaxY(v) - z.height)));
    [panel setFrame:(NSRect){p, z} display:NO];
    self.bounds = NSMakeRect(0, 0, w, h);
    [self alignDraft];
    self.needsDisplay = YES;
}
- (void)save {
    [prefs setDouble:scale forKey:@"scale"];
    [prefs setObject:NSStringFromPoint(panel.frame.origin) forKey:@"position"];
}
- (void)notice:(NSString *)s {
    hint = s;
    self.needsDisplay = YES;
    NSInteger token = ++seq;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (self->seq == token) {
            self->hint = nil;
            self.needsDisplay = YES;
        }
    });
}
- (void)voiceMode:(NSMenuItem *)item {
    if (held || listening || pending || finishing)
        return;
    BOOL use = ![prefs boolForKey:@"useSystem"];
    [prefs setBool:use forKey:@"useSystem"];
    item.state = use;
    self.needsDisplay = YES;
}
#include "Methods.inc"
- (void)permission:(id)sender {
    if (CGPreflightPostEventAccess()) {
        [self notice:@"按键权限已就绪"];
        return;
    }
    CGRequestPostEventAccess();
    [NSWorkspace.sharedWorkspace
        openURL:[NSURL URLWithString:
                           @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}
- (void)preferDraft:(NSMenuItem *)item {
    BOOL on = ![prefs boolForKey:@"preferDraft"];
    [prefs setBool:on forKey:@"preferDraft"];
    item.state = on;
}
- (void)holdOnly:(NSMenuItem *)item {
    BOOL on = ![prefs boolForKey:@"holdOnly"];
    [prefs setBool:on forKey:@"holdOnly"];
    item.state = on;
    self.needsDisplay = YES;
}
- (void)sendKey:(int)i {
    BOOL wasFinishing = finishing;
    if (![self allowEdit:i])
        return;

    if (!(target == getpid() && [self draftFocused] && i != 9) && !CGPreflightPostEventAccess()) {
        [self notice:@"需允许辅助功能"];
        [self permission:nil];
        return;
    }
    if (target <= 1 || (target == getpid() && ![self draftFocused]) || target != front() ||
        IsSecureEventInputEnabled()) {
        [self notice:@"请先点普通输入框"];
        return;
    }
    if (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) &
        (kCGEventFlagMaskCommand | kCGEventFlagMaskAlternate | kCGEventFlagMaskControl |
         kCGEventFlagMaskShift)) {
        [self notice:@"请先松开修饰键"];
        return;
    }
    if (target != selectionPID)
        selecting = NO;
    if (i == 17)
        copyResult = nil;
    if (i == 17 || i == 18)
        [self refreshVoiceClipboard];
    // Don't treat edits made with this keyboard as delayed dictation.
    [self stopWatchingVoice];
    if (i == 15) {
        selecting = !selecting;
        selectionPID = target;
        [self notice:selecting ? @"点方向键扩展选区" : @"已退出选择"];
        return;
    }
    BOOL extend = selecting && i >= 1 && i <= 4;
    if (!extend)
        selecting = NO;
    if (target == getpid() && [self draftFocused] && i != 9) {
        if (wasFinishing && [draftText hasMarkedText])
            [draftText unmarkText];
        switch (i) {
        case 1:
            if (extend)
                [draftText moveLeftAndModifySelection:nil];
            else
                [draftText moveLeft:nil];
            break;
        case 2:
            if (extend)
                [draftText moveRightAndModifySelection:nil];
            else
                [draftText moveRight:nil];
            break;
        case 3:
            if (extend)
                [draftText moveUpAndModifySelection:nil];
            else
                [draftText moveUp:nil];
            break;
        case 4:
            if (extend)
                [draftText moveDownAndModifySelection:nil];
            else
                [draftText moveDown:nil];
            break;
        case 5:
            [draftText deleteBackward:nil];
            break;
        case 6:
        case 7:
        case 8:
            [draftText insertText:i == 6   ? @"y"
                                  : i == 7 ? @"n"
                                           : @" "
                 replacementRange:draftText.selectedRange];
            break;
        case 10:
            [draftText insertNewline:nil];
            break;
        case 16:
            [draftText selectAll:nil];
            break;
        case 17:
            if (draftText.selectedRange.length)
                [draftText copy:nil];
            else
                [self copyWholeDraft:nil];
            break;
        case 18:
            [draftText pasteAsPlainText:nil];
            break;
        default:
            [draftText cancelOperation:nil];
            break;
        }
        return;
    }
    if (i == 9) {
        double now = NSProcessInfo.processInfo.systemUptime;
        if (now - lastVoice < .45)
            return;
        lastVoice = now;
        if (![prefs boolForKey:@"useSystem"])
            return;
    }
    int code = pad_code(i);
    if (code < 0)
        return;
    for (int t = 0; t < (i == 9 ? 2 : 1); t++) {
        if (target != front() || IsSecureEventInputEnabled())
            return;
        for (int j = 0; j < 2; j++) {
            CGEventRef event = CGEventCreateKeyboardEvent(NULL, code, !j);
            if (!event) {
                [self notice:@"按键创建失败"];
                return;
            }
            if (i == 9) {
                CGEventSetType(event, kCGEventFlagsChanged);
                CGEventSetFlags(event, j ? 0 : kCGEventFlagMaskControl | NX_DEVICELCTLKEYMASK);
                CGEventPost(kCGSessionEventTap, event);
            } else {
                CGEventSetFlags(event, i >= 16  ? kCGEventFlagMaskCommand
                                       : extend ? kCGEventFlagMaskShift
                                                : 0);
                if (i == 5 || i == 6 || i == 7) {
                    UniChar ch = i == 5 ? 0x7f : i == 6 ? 'y' : 'n';
                    CGEventKeyboardSetUnicodeString(event, 1, &ch);
                }
                if (i == 5)
                    CGEventPost(kCGSessionEventTap, event);
                else
                    CGEventPostToPid(target, event);
            }
            CFRelease(event);
        }
        if (i == 9 && !t)
            usleep(85000);
    }
    if (i == 9)
        [self notice:@"已触发双击 Control"];
}
- (void)mouseDown:(NSEvent *)e {
    target = front();
    start = NSEvent.mouseLocation;
    origin = panel.frame.origin;
    down = [self hit:e];
    if (pending || fnDown) {
        down = -1;
        return;
    }
    if (down == 9 && [self passportReady])
        [self startPassportVoice];
    else if (down == 9 && ![prefs boolForKey:@"useSystem"])
        [self prepareVoice];
    else if (listening && down >= 0) {
        [self endVoice];
        down = -1;
        [self notice:@"已结束 · 请再点按键"];
    }
    self.needsDisplay = YES;
}
- (BOOL)tracks:(int)i event:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    return pad_tracks(i, p.x, p.y, [self mode]);
}
- (void)mouseDragged:(NSEvent *)e {
    NSPoint p = NSEvent.mouseLocation;
    if (down == -2) {
        if (hypot(p.x - start.x, p.y - start.y) >= 4)
            [self place:NSMakePoint(origin.x + p.x - start.x, origin.y + p.y - start.y)];
        return;
    }
    if (![self tracks:down event:e] && !(down == 9 && (held || draftMode))) {
        if (held)
            [self endVoice];
        else if (pending)
            [self clearVoice];
        down = -1;
        self.needsDisplay = YES;
    }
}
- (void)mouseUp:(NSEvent *)e {
    int i = down;
    down = -1;
    self.needsDisplay = YES;
    if (i == 9 && [self passportReady]) {
        if (passportHold)
            return;
        if (passportVoice)
            [self stopPassportVoice];
        return;
    }
    if (i == 9 && ![prefs boolForKey:@"useSystem"]) {
        if ([self tracks:i event:e] || held || (draftMode && pending))
            [self liftVoice];
        else if (pending)
            [self clearVoice];
        return;
    }
    if (i == -2) {
        [self save];
        if (!mini && !CGPreflightPostEventAccess() &&
            hypot(start.x - NSEvent.mouseLocation.x, start.y - NSEvent.mouseLocation.y) < 4)
            [self permission:nil];
        return;
    }
    if (i < 0 || ![self tracks:i event:e])
        return;
    if (i == 21) {
        [self changeMode:nil];
        return;
    }
    if (i == 20) {
        [tray.menu popUpMenuPositioningItem:nil
                                 atLocation:NSMakePoint([self key:i].origin.x, 46)
                                     inView:self];
        return;
    }
    if (i == 19) {
        [self toggle:nil];
        return;
    }
    if (i < 11 || i >= 15) {
        [self sendKey:i];
        return;
    }
    NSRect f = panel.frame;
    if (i == 14) {
        selecting = NO;
        if (held || pending || finishing || listening) {
            [self notice:@"请先结束或取消等待"];
            return;
        }
        if (!mini)
            [self parkDraft];
        mini = !mini;
    } else
        scale = i == 12 ? 1 : MAX(.8, MIN(2, scale + (i == 11 ? -.1 : .1)));
    [self centerAt:NSMakePoint(NSMidX(f), f.origin.y)];
    if (!mini)
        [self restoreDraft];
}
- (void)parkDraft {
    [self stopWatchingVoice];
    if (!draft.visible)
        return;
    resumeDraft = YES;
    [panel removeChildWindow:draft];
    [draft orderOut:nil];
    if (priorApp && NSApp.active)
        [priorApp activateWithOptions:0];
    priorApp = nil;
}
- (void)restoreDraft {
    if (!resumeDraft || mini)
        return;
    resumeDraft = NO;
    [panel addChildWindow:draft ordered:NSWindowAbove];
    [draft orderFrontRegardless];
    [self alignDraft];
}
- (void)reset:(id)sender {
    mini = NO;
    scale = 1.2;
    NSRect r = NSScreen.mainScreen.visibleFrame;
    [self place:NSMakePoint(NSMidX(r) - [self key:-3].size.width * scale / 2, r.origin.y + 30)];
    [panel orderFrontRegardless];
    [self restoreDraft];
    [self save];
}
- (void)showKeyboard {
    if (mini) {
        mini = NO;
        [self centerAt:NSMakePoint(NSMidX(panel.frame), panel.frame.origin.y)];
    }
    [panel orderFrontRegardless];
    [self restoreDraft];
}
- (void)toggle:(id)sender {
    if (!panel.visible) {
        [self showKeyboard];
        return;
    }
    if (held || pending || finishing || listening) {
        [self notice:@"请先结束或取消等待"];
        return;
    }
    selecting = NO;
    [self parkDraft];
    [panel orderOut:nil];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
    [self showKeyboard];
    return YES;
}
- (void)applicationDidChangeScreenParameters:(NSNotification *)n {
    [self place:panel.frame.origin];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    prefs = NSUserDefaults.standardUserDefaults;
    down = -1;
    commute = [prefs boolForKey:@"commute"];
    lastPermission = CGPreflightPostEventAccess();
    names = @[
        @"Esc", @"←", @"→", @"↑", @"↓", @"⌫ 删除", @"Y", @"N", @"空格", @"语音", @"↵ 回车", @"−", @"1:1",
        @"+", @"↘", @"选择", @"全选", @"复制", @"粘贴"
    ];
    panel = [[FloatPanel alloc]
        initWithContentRect:NSMakeRect(0, 0, 568, 275)
                  styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless
                    backing:NSBackingStoreBuffered
                      defer:NO];
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = YES;
    panel.hidesOnDeactivate = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.level = NSStatusWindowLevel;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                               NSWindowCollectionBehaviorFullScreenAuxiliary |
                               NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    panel.contentView = self;
    panel.title = @"随音随手";
    tray = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    tray.button.image = [NSImage imageWithSystemSymbolName:@"keyboard.fill"
                                  accessibilityDescription:@"随音随手"];
    tray.button.toolTip = @"随音随手";
    NSMenu *m = [NSMenu new];
    for (NSArray *pair in @[
             @[ @"显示 / 隐藏", @"toggle:" ], @[ @"通勤模式", @"changeMode:" ],
             @[ @"恢复位置和大小", @"reset:" ], @[ @"打开语音草稿", @"openDraft:" ],
             @[ @"改用系统听写（不自动复制）", @"voiceMode:" ],
             @[ @"语音总是输入到底部草稿", @"preferDraft:" ],
             @[ @"语音仅按住说话（微信输入法）", @"holdOnly:" ], @[ @"检查按键权限", @"permission:" ],
             @[ @"Passport 改用蓝牙", @"passportUseBLE:" ],
             @[ @"Passport 让出当前 Mac", @"passportDrop:" ],
             @[ @"退出随音随手", @"terminate:" ]
         ]) {
        if ([@[ @"openDraft:", @"permission:", @"terminate:" ] containsObject:pair[1]])
            [m addItem:NSMenuItem.separatorItem];
        NSMenuItem *item = [m addItemWithTitle:pair[0]
                                        action:NSSelectorFromString(pair[1])
                                 keyEquivalent:@""];
        if ([pair[1] isEqual:@"changeMode:"])
            item.state = commute;
        if ([pair[1] isEqual:@"voiceMode:"])
            item.state = [prefs boolForKey:@"useSystem"];
        if ([pair[1] isEqual:@"preferDraft:"])
            item.state = [prefs boolForKey:@"preferDraft"];
        if ([pair[1] isEqual:@"holdOnly:"])
            item.state = [prefs boolForKey:@"holdOnly"];
        item.target = [pair[1] isEqual:@"terminate:"] ? (id)NSApp : self;
    }
    tray.menu = m;
    [NSTimer
        scheduledTimerWithTimeInterval:1
                               repeats:YES
                                 block:^(NSTimer *t) {
                                     (void)t;
                                     if (self->held && (!(NSEvent.pressedMouseButtons & 1) ||
                                                        (self->draftMode ? !self->draft.keyWindow
                                                                         : self->voicePID != front())))
                                         [self endVoice];
                                     if (self->listening && ((self->draftMode ? !self->draft.keyWindow
                                                                              : self->voicePID != front()) ||
                                                             IsSecureEventInputEnabled())) {
                                         self->copyResult = @"焦点改变 · 未复制";
                                         [self clearVoice];
                                         [self notice:@"焦点改变 · 请检查录音"];
                                     }
                                     if (self->selecting && self->selectionPID != front()) {
                                         self->selecting = NO;
                                         self.needsDisplay = YES;
                                     }
                                     if (!panel.visible)
                                         return;
                                     BOOL allowed = CGPreflightPostEventAccess();
                                     if (allowed != self->lastPermission) {
                                         self->lastPermission = allowed;
                                         self.needsDisplay = YES;
                                     }
                                 }];
    NSString *p = [prefs stringForKey:@"position"];
    if (p) {
        scale = MAX(.8, MIN(2, [prefs doubleForKey:@"scale"]));
        [self place:NSPointFromString(p)];
        [panel orderFrontRegardless];
    } else
        [self reset:nil];
}
@end
#include "Passport.inc"
int main() {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        Pad *app = [Pad new];
        NSApp.delegate = app;
        passportStart(app);
        [NSApp run];
        return 0;
    }
}
