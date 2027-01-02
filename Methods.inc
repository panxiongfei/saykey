- (BOOL)voiceInputReady {
    return weType();
}
- (void)releaseFn {
    if (fnDown || held) {
        fnEvent(NO);
        fnDown = NO;
        held = NO;
    }
}
// Match every synthesized modifier press with exactly one release, even on cancellation.
- (void)pulseFn:(void (^)(void))done {
    fnDown = YES;
    fnEvent(YES);
    NSInteger token = generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 32 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (token != self->generation)
            return;
        [self releaseFn];
        if (done)
            done();
    });
}
- (void)clearVoice {
    generation++;
    pending = NO;
    listening = NO;
    finishing = NO;
    [self releaseFn];
    field = nil;
    before = nil;
    self.needsDisplay = YES;
}
- (BOOL)draftFocused {
    return draft.keyWindow && draft.firstResponder == draftText;
}
- (BOOL)sameField {
    if (draftMode)
        return [self draftFocused] && !IsSecureEventInputEnabled();
    return front() == voicePID && field && [field isEqual:focused(voicePID)] && !secureField(field);
}
// A private draft remains readable when the user has moved to a paste target.
// Never follow focus into a different external field.
- (BOOL)canCollect {
    if (draftMode && finishing)
        return draft.visible && draftText && !IsSecureEventInputEnabled();
    return [self sameField];
}
- (id)voiceValue {
    return draftMode ? draftText.string : attribute(field, kAXValueAttribute);
}
- (void)stopWatchingVoice {
    watchToken++;
    copiedVoice = nil;
    copiedBefore = nil;
    copiedField = nil;
    copiedPID = 0;
    copiedDraft = NO;
    copiedRange = NSMakeRange(0, 0);
    copiedClip = 0;
    watchDeadline = 0;
}
- (void)copyVoicePart:(NSString *)part {
    [self stopWatchingVoice];
    NSPasteboard *pb = padClipboard();
    [pb clearContents];
    BOOL copied = [pb setString:part forType:NSPasteboardTypeString];
    if (copied) {
        copiedVoice = [part copy];
        copiedBefore = [before copy];
        copiedRange = range;
        copiedDraft = draftMode;
        copiedPID = voicePID;
        copiedField = draftMode ? nil : field;
        copiedClip = pb.changeCount;
    }
    copyResult = copied ? [NSString stringWithFormat:@"已复制本次语音 · %lu 字", (unsigned long)part.length]
                        : @"剪贴板不可用";
    [self clearVoice];
    [self notice:copyResult];
    if (copied)
        [self watchVoice];
}
// 识别结果常常比首次复制晚一点才到齐；复制/粘贴前和随后几秒内都回源补一次。
- (NSString *)latestVoicePart {
    if (!copiedVoice || !copiedBefore)
        return nil;
    id value = nil;
    if (copiedDraft) {
        if (!draftText)
            return nil;
        value = draftText.string;
    } else {
        if (copiedPID <= 1 || front() != copiedPID || !copiedField ||
            ![copiedField isEqual:focused(copiedPID)] || secureField(copiedField))
            return nil;
        value = attribute(copiedField, kAXValueAttribute);
    }
    if (![value isKindOfClass:NSString.class])
        return nil;
    NSString *part = addition(copiedBefore, copiedRange, value);
    return part.length ? part : nil;
}
- (void)refreshVoiceClipboard {
    if (!copiedVoice || !copiedBefore)
        return;
    NSPasteboard *pb = padClipboard();
    if (pb.changeCount != copiedClip || [NSDate timeIntervalSinceReferenceDate] >= watchDeadline ||
        IsSecureEventInputEnabled()) {
        [self stopWatchingVoice];
        return;
    }
    NSString *part = [self latestVoicePart];
    // Only accept a continuation. A rewrite or deletion ends the correction window.
    if (!part || ![part hasPrefix:copiedVoice] || pb.changeCount != copiedClip ||
        [NSDate timeIntervalSinceReferenceDate] >= watchDeadline) {
        [self stopWatchingVoice];
        return;
    }
    if (part.length == copiedVoice.length)
        return;
    [pb clearContents];
    if (![pb setString:part forType:NSPasteboardTypeString]) {
        [self stopWatchingVoice];
        return;
    }
    copiedVoice = [part copy];
    copiedClip = pb.changeCount;
    copyResult = [NSString stringWithFormat:@"已补全语音 · %lu 字", (unsigned long)part.length];
    [self notice:copyResult];
}
- (void)watchVoice:(NSInteger)token step:(int)step {
    if (token != watchToken || !copiedVoice)
        return;
    if (step >= 10) {
        [self stopWatchingVoice];
        return;
    }
    [self refreshVoiceClipboard];
    if (token == watchToken && copiedVoice) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            [self watchVoice:token step:step + 1];
        });
    }
}
- (void)watchVoice {
    watchDeadline = [NSDate timeIntervalSinceReferenceDate] + 5.0;
    NSInteger token = ++watchToken;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [self watchVoice:token step:0];
    });
}
// Capture the visible result before a user-initiated edit clears the field.
- (void)captureBeforeEdit {
    if (!finishing || ![self canCollect])
        return;
    id value = [self voiceValue];
    if (![value isKindOfClass:NSString.class])
        return;
    NSString *part = addition(before, range, value);
    if (part.length)
        [self copyVoicePart:part];
}
// Never block the keyboard while waiting: try one last capture, then let the key act.
- (BOOL)allowEdit:(int)i {
    if (!finishing)
        return YES;
    if (![self canCollect]) {
        [self clearVoice];
        copyResult = @"焦点改变 · 未复制";
        [self notice:copyResult];
        return YES;
    }
    [self captureBeforeEdit];
    if (finishing) {
        [self clearVoice];
        copyResult = @"已取消等待 · 未识别到文字";
        [self notice:copyResult];
    }
    return YES;
}
- (void)collect:(NSInteger)token attempt:(int)n previous:(NSString *)last {
    if (token != generation || !finishing)
        return;
    if (![self canCollect]) {
        copyResult = @"焦点改变 · 未复制";
        [self clearVoice];
        [self notice:@"焦点已变 · 未复制"];
        return;
    }
    id value = [self voiceValue];
    NSString *part = [value isKindOfClass:NSString.class] ? addition(before, range, value) : nil;
    BOOL marked = draftMode && [draftText hasMarkedText];
    BOOL unchanged = part.length && [part isEqualToString:last];
    stableSamples = pad_samples(stableSamples, unchanged, YES);
    if (stableSamples >= (marked ? 8 : 4)) {

        [self copyVoicePart:part];
        return;
    }
    if (n >= 65) {
        copyResult = @"未复制 · 未识别到新增文字";
        [self clearVoice];
        [self notice:@"未检测到新文字 · 未复制"];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [self collect:token attempt:n + 1 previous:part];
    });
}
- (void)endVoice {
    if (passportVoice) {
        [self stopPassportVoice];
        return;
    }
    if (!held && !listening)
        return;
    BOOL wasHeld = held;
    if (wasHeld)
        [self releaseFn];
    BOOL valid = [self sameField];

    listening = NO;
    self.needsDisplay = YES;
    if (!valid) {
        copyResult = @"焦点改变 · 未复制";
        [self clearVoice];
        [self notice:@"焦点改变 · 请检查录音"];
        return;
    }
    stableSamples = 0;
    finishing = YES;
    NSInteger token = ++generation;
    [self notice:@"等待识别结果"];
    if (!wasHeld && [self voiceInputReady])
        [self pulseFn:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 400 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        [self collect:token attempt:0 previous:nil];
    });
}
- (void)alignDraft {
    if (!draft.visible)
        return;
    NSRect f = panel.frame, v = (panel.screen ?: NSScreen.mainScreen).visibleFrame;
    CGFloat h = MIN(round(116 * scale), MAX(64, v.size.height - f.size.height));
    if (!mini && f.origin.y < v.origin.y + h) {
        f.origin.y = MIN(v.origin.y + h, NSMaxY(v) - f.size.height);
        [panel setFrameOrigin:f.origin];
    }
    [draft setFrame:NSMakeRect(f.origin.x, MAX(v.origin.y, f.origin.y - h), f.size.width, h) display:YES];
    CGFloat side = MAX(60, 67 * scale);
    draftScroll.frame = NSMakeRect(12, 9, f.size.width - 24 - side, h - 18);
    draftText.minSize = NSMakeSize(0, draftScroll.contentSize.height);
    [draftText setFrameSize:NSMakeSize(draftScroll.contentSize.width,
                                       MAX(draftScroll.contentSize.height, draftText.frame.size.height))];
    if (fabs(draftText.font.pointSize - 19 * scale) > .1)
        draftText.font = [NSFont systemFontOfSize:19 * scale];
    closeDraft.frame = NSMakeRect(f.size.width - side - 6, 4, side, h / 2 - 5);
    copyDraft.frame = NSMakeRect(f.size.width - side - 6, h / 2, side, h / 2 - 4);
    closeDraft.font = copyDraft.font = [NSFont systemFontOfSize:16 * scale weight:NSFontWeightMedium];
}
- (void)copyWholeDraft:(id)sender {
    if (held || pending || listening || finishing) {
        [self notice:@"请先结束或取消等待"];
        return;
    }
    [self stopWatchingVoice];
    NSString *s = [draftText.string copy];
    if (!s.length) {
        [self notice:@"草稿为空"];
        return;
    }
    NSPasteboard *pb = padClipboard();
    [pb clearContents];
    copyResult = [pb setString:s forType:NSPasteboardTypeString] ? @"已复制整份草稿" : @"复制失败";
    [self notice:copyResult];
}
- (void)dismissDraft:(id)sender {
    if (held || listening || pending || finishing) {
        [self notice:@"请先结束或取消等待"];
        return;
    }
    [self stopWatchingVoice];
    [panel removeChildWindow:draft];
    [draft orderOut:nil];
    draftText.string = @"";
    [draftText.undoManager removeAllActions];
    if (priorApp && NSApp.active)
        [priorApp activateWithOptions:0];
    priorApp = nil;
}
- (void)buildDraft {
    if (!draft) {
        draft = [[DraftPanel alloc] initWithContentRect:NSMakeRect(0, 0, 568, 100)
                                              styleMask:NSWindowStyleMaskBorderless
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
        draft.releasedWhenClosed = NO;
        draft.hidesOnDeactivate = NO;
        draft.titleVisibility = NSWindowTitleHidden;
        draft.titlebarAppearsTransparent = YES;
        draft.movable = NO;
        draft.level = NSStatusWindowLevel;
        draft.collectionBehavior =
            NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
        draft.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        draft.backgroundColor = rgb(0x18212d);
        draftScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(12, 9, 470, 90)];
        draftScroll.hasVerticalScroller = YES;
        draftScroll.autohidesScrollers = YES;
        draftScroll.drawsBackground = NO;
        draftScroll.wantsLayer = YES;
        draftScroll.layer.cornerRadius = 10;
        draftScroll.layer.masksToBounds = YES;
        draftText = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 470, 90)];
        draftText.richText = NO;
        draftText.allowsUndo = YES;
        draftText.automaticQuoteSubstitutionEnabled = NO;
        draftText.automaticDashSubstitutionEnabled = NO;
        draftText.automaticTextReplacementEnabled = NO;
        draftText.automaticSpellingCorrectionEnabled = NO;
        draftText.backgroundColor = rgb(0x101b28);
        draftText.textColor = rgb(0xedf4fc);
        draftText.insertionPointColor = rgb(0x69e5c7);
        draftText.textContainerInset = NSMakeSize(6, 8);
        draftText.verticallyResizable = YES;
        draftText.horizontallyResizable = NO;
        draftText.autoresizingMask = NSViewWidthSizable;
        draftText.textContainer.widthTracksTextView = YES;
        draftText.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
        [draftText setAccessibilityLabel:@"语音草稿"];
        draftScroll.documentView = draftText;
        [draft.contentView addSubview:draftScroll];
        copyDraft = [NSButton buttonWithTitle:@"全复制" target:self action:@selector(copyWholeDraft:)];
        copyDraft.bordered = NO;
        copyDraft.contentTintColor = rgb(0x69e5c7);
        [draft.contentView addSubview:copyDraft];
        closeDraft = [NSButton buttonWithTitle:@"关闭" target:self action:@selector(dismissDraft:)];
        closeDraft.bordered = NO;
        closeDraft.toolTip = @"关闭并清空草稿";
        [draft.contentView addSubview:closeDraft];
    }
}
- (void)openDraft:(id)sender {
    if (held || listening || pending || finishing) {
        [self notice:@"请先结束或取消等待"];
        return;
    }
    [self buildDraft];
    if (!NSApp.active)
        priorApp = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (mini || !panel.visible)
        [self showKeyboard];
    [panel orderFrontRegardless];
    if (!draft.parentWindow)
        [panel addChildWindow:draft ordered:NSWindowAbove];
    [NSApp activateIgnoringOtherApps:YES];
    [draft makeKeyAndOrderFront:nil];
    [self alignDraft];
    [draft makeFirstResponder:draftText];
}
- (void)prepareVoice {
    if ([self passportReady]) {
        [self startPassportVoice];
        return;
    }
    if (listening) {
        [self endVoice];
        down = -1;
        return;
    }
    if (finishing) {
        down = -1;
        [self clearVoice];
        copyResult = @"已取消自动复制";
        [self notice:copyResult];
        return;
    }
    if (!CGPreflightPostEventAccess()) {
        down = -1;
        [self permission:nil];
        return;
    }
    if (IsSecureEventInputEnabled() || target <= 1 || target != front()) {
        down = -1;
        [self notice:@"请先点普通输入框"];
        return;
    }
    if (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) &
        (kCGEventFlagMaskCommand | kCGEventFlagMaskAlternate | kCGEventFlagMaskControl |
         kCGEventFlagMaskShift | kCGEventFlagMaskSecondaryFn)) {
        down = -1;
        [self notice:@"请松开修饰键"];
        return;
    }
    [self stopWatchingVoice];
    voicePID = target;
    draftMode = [self draftFocused];
    if (draftMode) {
        before = [draftText.string copy];
        range = draftText.selectedRange;
    } else {
        field = focused(target);
        if (secureField(field)) {
            [self clearVoice];
            down = -1;
            [self notice:@"密码框已停用"];
            return;
        }
        Boolean editable = false;
        if (field)
            AXUIElementIsAttributeSettable((__bridge AXUIElementRef)field, kAXValueAttribute, &editable);
        NSString *role = attribute(field, kAXRoleAttribute);
        id sel = (editable || [@[ @"AXTextField", @"AXTextArea", @"AXComboBox" ] containsObject:role])
                     ? attribute(field, kAXSelectedTextRangeAttribute)
                     : nil;
        if (![prefs boolForKey:@"preferDraft"] && sel &&
            CFGetTypeID((__bridge CFTypeRef)sel) == AXValueGetTypeID()) {
            CFRange r;
            if (AXValueGetValue((__bridge AXValueRef)sel, kAXValueCFRangeType, &r) && r.location >= 0 &&
                r.length >= 0) {
                id v = attribute(field, kAXValueAttribute);
                if ([v isKindOfClass:NSString.class] && [v length] < 100000 &&
                    (NSUInteger)r.location <= [v length] && (NSUInteger)r.length <= [v length] - r.location) {
                    before = [v copy];
                    range = NSMakeRange(r.location, r.length);
                }
            }
        }
        if (!before) {
            field = nil;
            [self openDraft:nil];
            draftMode = YES;
            voicePID = getpid();
            before = [draftText.string copy];
            range = NSMakeRange(0, before.length);
            draftText.selectedRange = range;
        }
    }
    BOOL alreadyReady = [self voiceInputReady] && [self sameField];
    if (![self voiceInputReady]) {
        NSDictionary *q =
            @{(__bridge id)kTISPropertyInputSourceID : @"com.tencent.inputmethod.wetype.pinyin"};
        NSArray *a = CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)q, false));
        if (!a.count || TISSelectInputSource((__bridge TISInputSourceRef)a.firstObject)) {
            [self clearVoice];
            down = -1;
            [self notice:@"请启用微信输入法"];
            return;
        }
    }
    [self armHold:alreadyReady];
}
- (void)armHold:(BOOL)alreadyReady {
    stableSamples = 0;
    copyResult = nil;
    hint = nil;
    pending = YES;
    selecting = NO;
    [self stopWatchingVoice];
    NSInteger token = ++generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 ([prefs boolForKey:@"holdOnly"] && alreadyReady ? 0 : 300) * NSEC_PER_MSEC),
                   dispatch_get_main_queue(), ^{
                       if (token != self->generation || !self->pending)
                           return;
                       if (![self sameField] || ![self voiceInputReady]) {
                           [self clearVoice];
                           [self notice:@"请再点语音"];
                           return;
                       }
                       self->pending = NO;
                       self->held = YES;
                       self->copyResult = nil;
                       self->hint = nil;
                       fnEvent(YES);
                       self.needsDisplay = YES;
                   });
}
- (void)liftVoice {
    if (pending && [prefs boolForKey:@"holdOnly"]) {
        [self clearVoice];
        [self notice:@"请按住至变色再说话"];
        return;
    }
    if (pending && draftMode && !draft.keyWindow) {
        NSInteger token = ++generation;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (self->generation == token && self->pending)
                [self finishTap];
        });
        return;
    }
    [self finishTap];
}
- (void)finishTap {
    if (held) {
        [self endVoice];
        return;
    }
    if (!pending)
        return;
    NSInteger token = ++generation;
    if (![self sameField] || ![self voiceInputReady]) {
        [self clearVoice];
        [self notice:@"请再点语音"];
        return;
    }
    [self pulseFn:^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 80 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (token != self->generation || !self->pending)
                return;
            if (![self sameField] || ![self voiceInputReady]) {
                [self clearVoice];
                [self notice:@"焦点已变"];
                return;
            }
            [self pulseFn:^{
                self->pending = NO;
                self->listening = YES;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC),
                               dispatch_get_main_queue(), ^{
                                   if (self->generation == token && self->listening)
                                       [self endVoice];
                               });
                [self notice:@"请确认输入法已启动"];
            }];
        });
    }];
}
- (void)applicationWillTerminate:(NSNotification *)n {
    [self releaseFn];
}
