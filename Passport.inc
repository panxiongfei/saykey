#import <Speech/Speech.h>
#import "passport_ble.h"
#include "passport_link.h"
#include <fcntl.h>
#include <glob.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

#include <errno.h>
static BOOL passportBLELinked;
static void passportClose(void);
static NSMutableData *passportPCM;
static Pad *passportPad;
static dispatch_queue_t passportQueue;
static PassportBLE *passportBLE;
static sk_parser_t passportBLEParser;

static void passportWrite(const char *line) {
    if (!line)
        return;
    if (!passportPreferBLE && passportFD >= 0) {
        (void)write(passportFD, line, strlen(line));
        return;
    }
    if (passportBLE.connected)
        [passportBLE writeLine:[NSString stringWithUTF8String:line]];
}

static NSData *passportWAV(NSData *pcm) {
    uint32_t dataLen = (uint32_t)pcm.length;
    uint32_t riffLen = 36 + dataLen;
    uint32_t fmtLen = 16;
    uint16_t audioFormat = 1, channels = 1, bits = 16;
    uint32_t sampleRate = 16000;
    uint32_t byteRate = sampleRate * channels * bits / 8;
    uint16_t blockAlign = channels * bits / 8;
    NSMutableData *wav = [NSMutableData dataWithCapacity:44 + dataLen];
    [wav appendBytes:"RIFF" length:4];
    [wav appendBytes:&riffLen length:4];
    [wav appendBytes:"WAVEfmt " length:8];
    [wav appendBytes:&fmtLen length:4];
    [wav appendBytes:&audioFormat length:2];
    [wav appendBytes:&channels length:2];
    [wav appendBytes:&sampleRate length:4];
    [wav appendBytes:&byteRate length:4];
    [wav appendBytes:&blockAlign length:2];
    [wav appendBytes:&bits length:2];
    [wav appendBytes:"data" length:4];
    [wav appendBytes:&dataLen length:4];
    [wav appendData:pcm];
    return wav;
}

static void passportPaste(pid_t pid, NSString *text) {
    if (!text.length)
        return;
    NSPasteboard *pb = padClipboard();
    [pb clearContents];
    [pb setString:text forType:NSPasteboardTypeString];
    if (pid <= 1)
        return;
    CGEventRef cmdDown = CGEventCreateKeyboardEvent(NULL, 55, true);
    CGEventRef vDown = CGEventCreateKeyboardEvent(NULL, 9, true);
    CGEventRef vUp = CGEventCreateKeyboardEvent(NULL, 9, false);
    CGEventRef cmdUp = CGEventCreateKeyboardEvent(NULL, 55, false);
    CGEventSetFlags(vDown, kCGEventFlagMaskCommand);
    CGEventSetFlags(vUp, kCGEventFlagMaskCommand);
    if (cmdDown)
        CGEventPostToPid(pid, cmdDown);
    if (vDown)
        CGEventPostToPid(pid, vDown);
    if (vUp)
        CGEventPostToPid(pid, vUp);
    if (cmdUp)
        CGEventPostToPid(pid, cmdUp);
    if (cmdDown)
        CFRelease(cmdDown);
    if (vDown)
        CFRelease(vDown);
    if (vUp)
        CFRelease(vUp);
    if (cmdUp)
        CFRelease(cmdUp);
}

@implementation Pad (Passport)
- (BOOL)passportReady {
    if (passportPreferBLE)
        return passportBLELinked;
    return (passportLinked && passportFD >= 0) || passportBLELinked;
}
- (void)passportUseBLE:(id)sender {
    (void)sender;
    passportPreferBLE = YES;
    if (passportFD >= 0)
        passportClose();
    [passportBLE start];
    [self notice:passportBLELinked ? @"Passport 蓝牙已连接" : @"正在用蓝牙寻找 Passport"];
}
- (void)passportDrop:(id)sender {
    (void)sender;
    passportWrite("SK DROP");
    passportPreferBLE = NO;
    if (passportFD >= 0)
        passportClose();
    [passportBLE dropLink];
    passportLinked = NO;
    passportBLELinked = NO;
    [self notice:@"已让出 Passport，可换另一台 Mac"];
}
- (void)passportNotice:(NSString *)text {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self notice:text];
        self.needsDisplay = YES;
    });
}
- (void)passportHandleButton:(uint8_t)key event:(uint8_t)event {
    int act = sk_map_button(key, event);
    if (act == SK_ACT_NONE)
        return;
    target = front();
    if (act == SK_ACT_DELETE) {
        [self sendKey:5];
        return;
    }
    if (act == SK_ACT_ENTER) {
        [self sendKey:10];
        return;
    }
    if (act == SK_ACT_VOICE_DOWN) {
        passportHold = YES;
        [self startPassportVoice];
        return;
    }
    if (act == SK_ACT_VOICE_UP && passportHold) {
        passportHold = NO;
        [self stopPassportVoice];
    }
}
- (BOOL)capturePassportTarget {
    if (!CGPreflightPostEventAccess()) {
        [self permission:nil];
        return NO;
    }
    if (IsSecureEventInputEnabled() || target <= 1 || target != front()) {
        [self notice:@"请先点普通输入框"];
        return NO;
    }
    voicePID = target;
    draftMode = [self draftFocused];
    if (draftMode) {
        before = [draftText.string copy];
        range = draftText.selectedRange;
        return YES;
    }
    field = focused(target);
    if (secureField(field)) {
        [self notice:@"密码框已停用"];
        return NO;
    }
    before = nil;
    Boolean editable = false;
    if (field)
        AXUIElementIsAttributeSettable((__bridge AXUIElementRef)field, kAXValueAttribute, &editable);
    NSString *role = attribute(field, kAXRoleAttribute);
    id sel = (editable || [@[ @"AXTextField", @"AXTextArea", @"AXComboBox" ] containsObject:role])
                 ? attribute(field, kAXSelectedTextRangeAttribute)
                 : nil;
    if (![prefs boolForKey:@"preferDraft"] && sel && CFGetTypeID((__bridge CFTypeRef)sel) == AXValueGetTypeID()) {
        CFRange r;
        if (AXValueGetValue((__bridge AXValueRef)sel, kAXValueCFRangeType, &r) && r.location >= 0 && r.length >= 0) {
            id v = attribute(field, kAXValueAttribute);
            if ([v isKindOfClass:NSString.class] && [v length] < 100000 && (NSUInteger)r.location <= [v length] &&
                (NSUInteger)r.length <= [v length] - r.location) {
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
    return YES;
}
- (void)startPassportVoice {
    if (passportVoice) {
        [self stopPassportVoice];
        return;
    }
    if (finishing || listening || held || pending)
        return;
    if (![self passportReady]) {
        [self notice:@"Passport 未连接"];
        return;
    }
    if (![self capturePassportTarget])
        return;
    passportPCM = [NSMutableData data];
    passportVoice = YES;
    listening = YES;
    hint = nil;
    copyResult = nil;
    passportWrite("SK REC 1\n");
    [self notice:@"Passport 录音中"];
    self.needsDisplay = YES;
}
- (void)finishPassportText:(NSString *)text {
    listening = NO;
    passportVoice = NO;
    if (!text.length) {
        copyResult = @"未识别到文字";
        [self notice:copyResult];
        self.needsDisplay = YES;
        return;
    }
    if (draftMode && draftText) {
        [draftText insertText:text replacementRange:draftText.selectedRange];
    } else {
        passportPaste(voicePID, text);
    }
    NSPasteboard *pb = padClipboard();
    [pb clearContents];
    [pb setString:text forType:NSPasteboardTypeString];
    copyResult = [NSString stringWithFormat:@"已复制本次语音 · %lu 字", (unsigned long)text.length];
    [self notice:copyResult];
    self.needsDisplay = YES;
}
- (void)recognizePassportAudio:(NSData *)pcm {
    if (pcm.length < 3200) {
        [self finishPassportText:nil];
        [self notice:@"录音太短"];
        return;
    }
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"saykey-passport.wav"];
    if (![passportWAV(pcm) writeToFile:path atomically:YES]) {
        [self finishPassportText:nil];
        [self notice:@"录音保存失败"];
        return;
    }
    [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status != SFSpeechRecognizerAuthorizationStatusAuthorized) {
                [self finishPassportText:nil];
                [self notice:@"需允许语音识别"];
                return;
            }
            SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
            if (!rec.available)
                rec = [SFSpeechRecognizer new];
            SFSpeechURLRecognitionRequest *req =
                [[SFSpeechURLRecognitionRequest alloc] initWithURL:[NSURL fileURLWithPath:path]];
            req.shouldReportPartialResults = NO;
            [self notice:@"正在识别 Passport 录音"];
            [rec recognitionTaskWithRequest:req
                              resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
                                  if (error && !result) {
                                      dispatch_async(dispatch_get_main_queue(), ^{
                                          [self finishPassportText:nil];
                                          [self notice:@"识别失败"];
                                      });
                                      return;
                                  }
                                  if (!result.final)
                                      return;
                                  NSString *text = result.bestTranscription.formattedString;
                                  dispatch_async(dispatch_get_main_queue(), ^{
                                      [self finishPassportText:text];
                                  });
                              }];
        });
    }];
}
- (void)stopPassportVoice {
    if (!passportVoice)
        return;
    passportWrite("SK REC 0\n");
    listening = NO;
    [self notice:@"等待识别结果"];
    self.needsDisplay = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 180 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        NSData *pcm = [passportPCM copy] ?: [NSData data];
        passportPCM = nil;
        passportVoice = NO;
        [self recognizePassportAudio:pcm];
    });
}
- (void)passportHandleFrame:(sk_frame_t)frame {
    if (frame.type == SK_TYPE_HELLO) {
        BOOL first = !passportLinked;
        passportLinked = YES;
        if (first)
            [self passportNotice:passportBLELinked && (passportPreferBLE || passportFD < 0)
                                     ? @"Passport 蓝牙已连接"
                                     : @"Passport USB 已连接"];
        return;
    }
    if (frame.type == SK_TYPE_BTN && frame.len >= 2) {
        uint8_t key = frame.payload[0], event = frame.payload[1];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self passportHandleButton:key event:event];
        });
        return;
    }
    if (frame.type == SK_TYPE_PCM && passportVoice && frame.len) {
        NSData *chunk = [NSData dataWithBytes:frame.payload length:frame.len];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (passportVoice)
                [passportPCM appendData:chunk];
        });
    }
}
@end

static int passportOpenPath(const char *path) {
    int fd = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK);
    if (fd < 0)
        return -1;
    struct termios tio;
    if (tcgetattr(fd, &tio) != 0) {
        close(fd);
        return -1;
    }
    cfmakeraw(&tio);
    cfsetspeed(&tio, B115200);
    tio.c_cflag |= (CLOCAL | CREAD);
    tio.c_cflag &= ~HUPCL;
    tio.c_cc[VMIN] = 0;
    tio.c_cc[VTIME] = 0;
    if (tcsetattr(fd, TCSANOW, &tio) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static void passportClose(void) {
    if (passportFD >= 0) {
        close(passportFD);
        passportFD = -1;
    }
    passportLinked = NO;
}

static void passportLoop(void) {
    sk_parser_t parser;
    sk_parser_reset(&parser);
    uint8_t buf[512];
    NSTimeInterval lastPing = 0;
    while (passportPad) {
        if (passportPreferBLE) {
            usleep(200000);
            continue;
        }
        if (passportFD < 0) {
            glob_t g;
            memset(&g, 0, sizeof(g));
            if (glob("/dev/cu.usbmodem*", 0, NULL, &g) == 0) {
                for (size_t i = 0; i < g.gl_pathc; i++) {
                    int fd = passportOpenPath(g.gl_pathv[i]);
                    if (fd >= 0) {
                        passportFD = fd;
                        sk_parser_reset(&parser);
                        passportWrite("SK PING\n");
                        break;
                    }
                }
            }
            globfree(&g);
            if (passportFD < 0) {
                usleep(400000);
                continue;
            }
        }
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        if (now - lastPing > 1.5) {
            passportWrite("SK PING\n");
            lastPing = now;
        }
        fd_set rfds;
        FD_ZERO(&rfds);
        FD_SET(passportFD, &rfds);
        struct timeval tv = {.tv_sec = 0, .tv_usec = 200000};
        int ready = select(passportFD + 1, &rfds, NULL, NULL, &tv);
        if (ready < 0) {
            passportClose();
            continue;
        }
        if (ready == 0)
            continue;
        ssize_t n = read(passportFD, buf, sizeof(buf));
        if (n <= 0) {
            if (n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK))
                passportClose();
            continue;
        }
        for (ssize_t i = 0; i < n; i++) {
            sk_frame_t frame;
            if (sk_parser_feed(&parser, buf[i], &frame))
                [passportPad passportHandleFrame:frame];
        }
    }
}

static void passportStart(Pad *pad) {
#ifdef PAD_TEST
    (void)pad;
#else
    passportPad = pad;
    [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus status) {
        (void)status;
    }];
    sk_parser_reset(&passportBLEParser);
    passportBLE = [PassportBLE new];
    passportBLE.onBytes = ^(NSData *data) {
        const uint8_t *bytes = data.bytes;
        for (NSUInteger i = 0; i < data.length; i++) {
            sk_frame_t frame;
            if (sk_parser_feed(&passportBLEParser, bytes[i], &frame))
                [passportPad passportHandleFrame:frame];
        }
    };
    passportBLE.onState = ^(BOOL connected) {
        passportBLELinked = connected;
        if (connected)
            [passportPad passportNotice:@"Passport 蓝牙已连接"];
        passportPad.needsDisplay = YES;
    };
    [passportBLE start];
    passportQueue = dispatch_queue_create("org.saykey.passport", DISPATCH_QUEUE_SERIAL);
    dispatch_async(passportQueue, ^{
        passportLoop();
    });
#endif
}
