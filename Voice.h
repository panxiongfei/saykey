static id attribute(id obj, CFStringRef key) {
    if (!obj)
        return nil;
    CFTypeRef value = NULL;
    AXUIElementCopyAttributeValue((__bridge AXUIElementRef)obj, key, &value);
    return CFBridgingRelease(value);
}
static BOOL secureField(id field) {
    return [attribute(field, kAXSubroleAttribute) isEqual:@"AXSecureTextField"] ||
           [attribute(field, CFSTR("AXProtectedContent")) boolValue];
}
static id focused(pid_t pid) {
    if (pid <= 1 || IsSecureEventInputEnabled())
        return nil;
    id app = CFBridgingRelease(AXUIElementCreateApplication(pid));
    AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)app, .25);
    return attribute(app, kAXFocusedUIElementAttribute);
}
static const unichar *units(NSString *s, unichar **storage) {
    const unichar *direct = CFStringGetCharactersPtr((__bridge CFStringRef)s);
    if (direct)
        return direct;
    *storage = malloc(MAX(1, s.length) * sizeof(unichar));
    if (*storage)
        [s getCharacters:*storage range:NSMakeRange(0, s.length)];
    return *storage;
}
static NSString *addition(NSString *before, NSRange selection, NSString *after) {
    if (!before || !after || before.length > 100000 || after.length > 1000000)
        return nil;
    unichar *a = NULL, *b = NULL;
    size_t n = pad_inserted(units(before, &a), before.length, units(after, &b), after.length,
                            selection.location, selection.length);
    free(a);
    free(b);
    return n ? [after substringWithRange:NSMakeRange(selection.location, n)] : nil;
}
static BOOL weType(void) {
    TISInputSourceRef cur = TISCopyCurrentKeyboardInputSource();
    BOOL ok = cur && [(__bridge NSString *)TISGetInputSourceProperty(cur, kTISPropertyInputSourceID)
                         isEqual:@"com.tencent.inputmethod.wetype.pinyin"];
    if (cur)
        CFRelease(cur);
    return ok;
}
static void fnEvent(BOOL pressed) {
    CGEventRef ev = CGEventCreateKeyboardEvent(NULL, 63, pressed);
    if (!ev)
        return;
    CGEventSetType(ev, kCGEventFlagsChanged);
    CGEventSetFlags(ev, pressed ? kCGEventFlagMaskSecondaryFn : 0);
#ifdef PAD_TEST
    recordFn(ev);
#else
    CGEventPost(kCGHIDEventTap, ev);
#endif
    CFRelease(ev);
}

static NSPasteboard *padClipboard(void) {
#ifdef PAD_TEST
    static NSPasteboard *mock;
    if (!mock)
        mock = [NSPasteboard pasteboardWithUniqueName];
    return mock;
#else
    return NSPasteboard.generalPasteboard;
#endif
}
