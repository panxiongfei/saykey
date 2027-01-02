// Draw and hit-test in the same point system, independent of window scale.
- (uint8_t)mode {
    return mini ? 1 : commute ? 2 : 0;
}
- (NSString *)voiceLabel {
    if (held)
        return @"松开结束";
    if (listening)
        return @"结束";
    if (finishing)
        return @"取消等待";
    if (pending)
        return @"准备中";
    if ([prefs boolForKey:@"useSystem"])
        return @"听写";
    return [prefs boolForKey:@"holdOnly"] ? @"按住说话" : @"语音";
}
- (NSString *)statusText {
    if (hint)
        return hint;
    if (!lastPermission)
        return @"点此授权";
    if (held)
        return @"松开后自动复制";
    if (listening)
        return @"再点一次结束";
    if (finishing)
        return @"等待识别结果";
    if (selecting)
        return @"方向键扩选";
    if ([self passportReady])
        return passportPreferBLE || passportFD < 0 ? @"Passport 蓝牙" : @"Passport USB";
    return copyResult ?: (commute ? @"通勤模式" : @"随音随手");
}
- (void)drawHeader {
    for (int i = 0; i < 6; i++)
        box(NSMakeRect(18 + 7 * (i % 2), 15 + 7 * (i / 2), 3.5, 3.5), 0x8498b1, 1.75);
    if (mini)
        return;
    NSString *s = [self statusText];
    CGFloat w = commute ? 144 : 176;
    CGFloat size = 16;
    while (size > 11 && [s sizeWithAttributes:@{
                            NSFontAttributeName : [NSFont systemFontOfSize:size weight:NSFontWeightMedium]
                        }]
                                .width > w)
        size--;
    int tint = (!lastPermission && !hint)                                ? 0xffcc97
               : (listening || held)                                     ? 0xffbd89
               : copyResult && !hint && [copyResult hasPrefix:@"已复制"] ? 0x75e6ca
                                                                         : 0xe0e9f5;
    label(s, NSMakeRect(36, 0, w, 46), size, tint);
    if (!commute)
        box(NSMakeRect(216, 5, 166, 36), 0x111c29, 11);
}
- (void)drawControl:(int)i rect:(NSRect)r {
    NSString *caption;
    switch (i) {
    case 11:
        caption = @"−";
        break;
    case 12:
        caption = [NSString stringWithFormat:@"%.0f%%", scale * 100];
        break;
    case 13:
        caption = @"+";
        break;
    case 14:
        caption = mini ? @"展开" : @"收起";
        break;
    case 19:
        caption = @"隐藏";
        break;
    case 20:
        caption = @"菜单";
        break;
    default:
        caption = @"完整";
        break;
    }
    if (i >= 14 || down == i)
        box(NSInsetRect(r, 1, 4), i == down ? 0x516b86 : 0x2b394a, 10);
    label(caption, r, i == 11 || i == 13 ? 22 : 16, i == 19 ? 0xffc0ba : 0xd9e7f7);
}
- (void)drawKey:(int)i rect:(NSRect)r {
    BOOL speaking = i == 9 && (held || listening);
    BOOL active = i == 15 && selecting;
    BOOL pressed = i == down && !speaking;
    int bg = i == 5 ? 0x503542 : i == 9 ? 0x69e5c7 : i == 10 ? 0x9ccaff : i >= 15 ? 0x324357 : 0x2b394a;
    if (active)
        bg = 0x137864;
    if (i == 9 && finishing)
        bg = 0xffd79c;
    if (speaking)
        bg = 0xffb37f;
    if (pressed) {
        bg = 0x496580;
        r = NSInsetRect(r, 1.5, 1.5);
    }
    int ink = (i == 9 || i == 10) && !pressed ? 0x0e2434 : i == 5 ? 0xffc6c5 : 0xeff5fc;
    box(r, bg, 12);
    NSBezierPath *edge = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, .5, .5)
                                                         xRadius:11.5
                                                         yRadius:11.5];
    [[NSColor colorWithWhite:1 alpha:pressed ? .2 : .06] setStroke];
    [edge stroke];
    NSString *caption = i == 9 ? [self voiceLabel] : active ? @"选择中" : names[i];
    CGFloat size = i == 5 ? 18 : i == 9 ? 19 : i >= 15 ? 20 : i >= 1 && i <= 4 ? 31 : 21;
    if (i == 9 && caption.length == 2) {
        // A small, high-contrast microphone with a stop symbol while listening.
        CGFloat x = NSMidX(r) - 25, y = NSMidY(r);
        if (listening)
            box(NSMakeRect(x - 7, y - 7, 14, 14), ink, 3);
        else {
            box(NSMakeRect(x - 4, y - 10, 8, 13), ink, 4);
            NSBezierPath *mic = [NSBezierPath bezierPath];
            [mic moveToPoint:NSMakePoint(x - 7, y - 1)];
            [mic curveToPoint:NSMakePoint(x + 7, y - 1)
                controlPoint1:NSMakePoint(x - 7, y + 9)
                controlPoint2:NSMakePoint(x + 7, y + 9)];
            [mic moveToPoint:NSMakePoint(x, y + 7)];
            [mic lineToPoint:NSMakePoint(x, y + 10)];
            [mic moveToPoint:NSMakePoint(x - 3, y + 10)];
            [mic lineToPoint:NSMakePoint(x + 3, y + 10)];
            mic.lineWidth = 1.8;
            mic.lineCapStyle = NSLineCapStyleRound;
            [rgb(ink) setStroke];
            [mic stroke];
        }
        r.origin.x += 12;
    }
    label(caption, r, size, ink);
}
- (void)drawRect:(NSRect)dirty {
    box(self.bounds, 0x192432, 19);
    [self drawHeader];
    for (int i = 0; i < 22; i++) {
        NSRect key = [self key:i];
        if (NSIsEmptyRect(key))
            continue;
        if ((i >= 11 && i <= 14) || i >= 19)
            [self drawControl:i rect:key];
        else
            [self drawKey:i rect:key];
    }
}
