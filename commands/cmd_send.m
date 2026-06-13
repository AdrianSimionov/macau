#import "CommandRegistry.h"
#import "cmd_send.h"
#import "variables.h"
#import <CoreGraphics/CoreGraphics.h>
#import <Carbon/Carbon.h>
#import <unistd.h>

#define kVK_Return              0x24
#define kVK_Tab                 0x30
#define kVK_Space               0x31
#define kVK_Delete              0x33
#define kVK_Escape              0x35
#define kVK_Command             0x37
#define kVK_Shift               0x38
#define kVK_CapsLock            0x39
#define kVK_Option              0x3A
#define kVK_Control             0x3B
#define kVK_RightShift          0x3C
#define kVK_RightOption         0x3D
#define kVK_RightControl        0x3E
#define kVK_Function            0x3F
#define kVK_F17                 0x40
#define kVK_VolumeUp            0x48
#define kVK_VolumeDown          0x49
#define kVK_Mute                0x4A
#define kVK_F18                 0x4F
#define kVK_F19                 0x50
#define kVK_F20                 0x5A
#define kVK_F5                  0x60
#define kVK_F6                  0x61
#define kVK_F7                  0x62
#define kVK_F3                  0x63
#define kVK_F8                  0x64
#define kVK_F9                  0x65
#define kVK_F11                 0x67
#define kVK_F13                 0x69
#define kVK_F16                 0x6A
#define kVK_F14                 0x6B
#define kVK_F10                 0x6D
#define kVK_F12                 0x6F
#define kVK_F15                 0x71
#define kVK_Help                0x72
#define kVK_Home                0x73
#define kVK_PageUp              0x74
#define kVK_ForwardDelete       0x75
#define kVK_F4                  0x76
#define kVK_End                 0x77
#define kVK_F2                  0x78
#define kVK_PageDown            0x79
#define kVK_F1                  0x7A
#define kVK_LeftArrow           0x7B
#define kVK_RightArrow          0x7C
#define kVK_DownArrow           0x7D
#define kVK_UpArrow             0x7E
#define kVK_ANSI_Keypad0        0x52
#define kVK_ANSI_Keypad1        0x53
#define kVK_ANSI_Keypad2        0x54
#define kVK_ANSI_Keypad3        0x55
#define kVK_ANSI_Keypad4        0x56
#define kVK_ANSI_Keypad5        0x57
#define kVK_ANSI_Keypad6        0x58
#define kVK_ANSI_Keypad7        0x59
#define kVK_ANSI_Keypad8        0x5B
#define kVK_ANSI_Keypad9        0x5C
#define kVK_ANSI_KeypadDecimal  0x41
#define kVK_ANSI_KeypadMultiply 0x43
#define kVK_ANSI_KeypadPlus     0x45
#define kVK_ANSI_KeypadClear    0x47
#define kVK_ANSI_KeypadDivide   0x4B
#define kVK_ANSI_KeypadEnter    0x4C
#define kVK_ANSI_KeypadMinus    0x4E
#define kVK_ANSI_KeypadEquals   0x51

#define kVK_ANSI_A  0x00
#define kVK_ANSI_S  0x01
#define kVK_ANSI_D  0x02
#define kVK_ANSI_F  0x03
#define kVK_ANSI_H  0x04
#define kVK_ANSI_G  0x05
#define kVK_ANSI_Z  0x06
#define kVK_ANSI_X  0x07
#define kVK_ANSI_C  0x08
#define kVK_ANSI_V  0x09
#define kVK_ANSI_B  0x0B
#define kVK_ANSI_Q  0x0C
#define kVK_ANSI_W  0x0D
#define kVK_ANSI_E  0x0E
#define kVK_ANSI_R  0x0F
#define kVK_ANSI_Y  0x10
#define kVK_ANSI_T  0x11
#define kVK_ANSI_1  0x12
#define kVK_ANSI_2  0x13
#define kVK_ANSI_3  0x14
#define kVK_ANSI_4  0x15
#define kVK_ANSI_6  0x16
#define kVK_ANSI_5  0x17
#define kVK_ANSI_Equal      0x18
#define kVK_ANSI_9          0x19
#define kVK_ANSI_7          0x1A
#define kVK_ANSI_Minus      0x1B
#define kVK_ANSI_8          0x1C
#define kVK_ANSI_0          0x1D
#define kVK_ANSI_RightBracket 0x1E
#define kVK_ANSI_O          0x1F
#define kVK_ANSI_U          0x20
#define kVK_ANSI_LeftBracket  0x21
#define kVK_ANSI_I          0x22
#define kVK_ANSI_P          0x23
#define kVK_ANSI_L          0x25
#define kVK_ANSI_J          0x26
#define kVK_ANSI_Quote      0x27
#define kVK_ANSI_K          0x28
#define kVK_ANSI_Semicolon  0x29
#define kVK_ANSI_Backslash  0x2A
#define kVK_ANSI_Comma      0x2B
#define kVK_ANSI_Slash      0x2C
#define kVK_ANSI_N          0x2D
#define kVK_ANSI_M          0x2E
#define kVK_ANSI_Period     0x2F
#define kVK_ANSI_Grave      0x32

static NSDictionary *s_specialKeys = nil;

static NSDictionary *getSpecialKeys(void) {
    if (!s_specialKeys) {
        s_specialKeys = @{

            @"return":      @(kVK_Return),
            @"enter":       @(kVK_Return),

            @"tab":         @(kVK_Tab),
            @"space":       @(kVK_Space),

            @"backspace":   @(kVK_Delete),
            @"bs":          @(kVK_Delete),
            @"delete":      @(kVK_ForwardDelete),
            @"del":         @(kVK_ForwardDelete),
            @"insert":      @(kVK_Help),
            @"ins":         @(kVK_Help),

            @"up":          @(kVK_UpArrow),
            @"down":        @(kVK_DownArrow),
            @"left":        @(kVK_LeftArrow),
            @"right":       @(kVK_RightArrow),
            @"home":        @(kVK_Home),
            @"end":         @(kVK_End),
            @"pageup":      @(kVK_PageUp),
            @"pgup":        @(kVK_PageUp),
            @"pagedown":    @(kVK_PageDown),
            @"pgdn":        @(kVK_PageDown),

            @"f1":          @(kVK_F1),
            @"f2":          @(kVK_F2),
            @"f3":          @(kVK_F3),
            @"f4":          @(kVK_F4),
            @"f5":          @(kVK_F5),
            @"f6":          @(kVK_F6),
            @"f7":          @(kVK_F7),
            @"f8":          @(kVK_F8),
            @"f9":          @(kVK_F9),
            @"f10":         @(kVK_F10),
            @"f11":         @(kVK_F11),
            @"f12":         @(kVK_F12),
            @"f13":         @(kVK_F13),
            @"f14":         @(kVK_F14),
            @"f15":         @(kVK_F15),
            @"f16":         @(kVK_F16),
            @"f17":         @(kVK_F17),
            @"f18":         @(kVK_F18),
            @"f19":         @(kVK_F19),
            @"f20":         @(kVK_F20),

            @"numpad0":     @(kVK_ANSI_Keypad0),
            @"numpad1":     @(kVK_ANSI_Keypad1),
            @"numpad2":     @(kVK_ANSI_Keypad2),
            @"numpad3":     @(kVK_ANSI_Keypad3),
            @"numpad4":     @(kVK_ANSI_Keypad4),
            @"numpad5":     @(kVK_ANSI_Keypad5),
            @"numpad6":     @(kVK_ANSI_Keypad6),
            @"numpad7":     @(kVK_ANSI_Keypad7),
            @"numpad8":     @(kVK_ANSI_Keypad8),
            @"numpad9":     @(kVK_ANSI_Keypad9),

            @"numpadmult":  @(kVK_ANSI_KeypadMultiply),
            @"numpadadd":   @(kVK_ANSI_KeypadPlus),
            @"numpadsub":   @(kVK_ANSI_KeypadMinus),
            @"numpaddiv":   @(kVK_ANSI_KeypadDivide),
            @"numpaddot":   @(kVK_ANSI_KeypadDecimal),
            @"numpadenter": @(kVK_ANSI_KeypadEnter),
            @"numpaddecimal": @(kVK_ANSI_KeypadDecimal),

            @"shift":       @(kVK_Shift),
            @"ctrl":        @(kVK_Control),
            @"control":     @(kVK_Control),
            @"alt":         @(kVK_Option),
            @"win":         @(kVK_Command),
            @"lwin":        @(kVK_Command),
            @"rwin":        @(kVK_Command),
            @"lshift":      @(kVK_Shift),
            @"rshift":      @(kVK_RightShift),
            @"lctrl":       @(kVK_Control),
            @"rctrl":       @(kVK_RightControl),
            @"lcontrol":    @(kVK_Control),
            @"rcontrol":    @(kVK_RightControl),
            @"lalt":        @(kVK_Option),
            @"ralt":        @(kVK_RightOption),

            @"shiftdown":   @(kVK_Shift),
            @"shiftup":     @(kVK_Shift),
            @"ctrldown":    @(kVK_Control),
            @"ctrlup":      @(kVK_Control),
            @"altdown":     @(kVK_Option),
            @"altup":       @(kVK_Option),
            @"windown":     @(kVK_Command),
            @"winup":       @(kVK_Command),
            @"lwindown":    @(kVK_Command),
            @"lwinup":      @(kVK_Command),
            @"rwindown":    @(kVK_Command),
            @"rwinup":      @(kVK_Command),

            @"capslock":    @(kVK_CapsLock),
            @"numlock":     @(kVK_ANSI_KeypadClear),
            @"scrolllock":  @(kVK_F14),

            @"escape":      @(kVK_Escape),
            @"esc":         @(kVK_Escape),
            @"printscreen": @(kVK_F13),
            @"pause":       @(kVK_F15),
            @"help":        @(kVK_Help),

            @"volume_mute":       @(0x004A),
            @"volume_down":       @(0x0049),
            @"volume_up":         @(0x0048),
            @"media_next":        @(0x0042),
            @"media_prev":        @(0x0043),
            @"media_stop":        @(0x0044),
            @"media_play_pause":  @(0x0030),
            @"launch_mail":       @(0x005A),
            @"launch_media":      @(0x005C),
            @"launch_app1":       @(0x005E),
            @"launch_app2":       @(0x0060),
            @"browser_back":      @(0x0040),
            @"browser_forward":   @(0x0041),
            @"browser_refresh":   @(0x0045),
            @"browser_stop":      @(0x0046),
            @"browser_search":    @(0x0047),
            @"browser_favorites": @(0x0048),
            @"browser_home":      @(0x003F),

            @"sleep":       @(0x0066),
            @"appskey":     @(0x006E),
            @"oem_102":     @(0x0032),
        };
    }
    return s_specialKeys;
}

static int s_sendKeyDelay = 10;
static int s_sendKeyDownDelay = 5;

static void sendKeyEvent(CGKeyCode keyCode, CGEventFlags flags, BOOL keyDown) {
    CGEventRef event = CGEventCreateKeyboardEvent(NULL, keyCode, keyDown);
    if (!event) return;
    if (flags) CGEventSetFlags(event, flags);
    CGEventPost(kCGHIDEventTap, event);
    CFRelease(event);
}

static void sendUnicodeChar(unichar ch, CGEventFlags flags) {
    CGEventRef downEvent = CGEventCreateKeyboardEvent(NULL, 0, true);
    if (!downEvent) return;
    CGEventKeyboardSetUnicodeString(downEvent, sizeof(unichar), &ch);
    if (flags) CGEventSetFlags(downEvent, flags);
    CGEventPost(kCGHIDEventTap, downEvent);
    CFRelease(downEvent);

    CGEventRef upEvent = CGEventCreateKeyboardEvent(NULL, 0, false);
    if (!upEvent) return;
    CGEventKeyboardSetUnicodeString(upEvent, sizeof(unichar), &ch);
    if (flags) CGEventSetFlags(upEvent, flags);
    CGEventPost(kCGHIDEventTap, upEvent);
    CFRelease(upEvent);
}

static void tapSpecialKey(CGKeyCode keyCode, CGEventFlags flags) {
    sendKeyEvent(keyCode, flags, true);
    usleep(s_sendKeyDownDelay * 1000);
    sendKeyEvent(keyCode, flags, false);
}

static void sendMediaKey(int nxKeyCode, BOOL keyDown) {
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    if (!source) return;
    CGEventRef event = CGEventCreateKeyboardEvent(source, (CGKeyCode)nxKeyCode, keyDown);
    if (event) {
        CGEventPost(kCGHIDEventTap, event);
        CFRelease(event);
    }
    CFRelease(source);
}

static NSDictionary *s_charToKeyCode = nil;

static NSDictionary *getCharToKeyCode(void) {
    if (!s_charToKeyCode) {
        s_charToKeyCode = @{
            @"a": @(0x00), @"s": @(0x01), @"d": @(0x02), @"f": @(0x03),
            @"h": @(0x04), @"g": @(0x05), @"z": @(0x06), @"x": @(0x07),
            @"c": @(0x08), @"v": @(0x09), @"b": @(0x0B), @"q": @(0x0C),
            @"w": @(0x0D), @"e": @(0x0E), @"r": @(0x0F), @"y": @(0x10),
            @"t": @(0x11), @"1": @(0x12), @"2": @(0x13), @"3": @(0x14),
            @"4": @(0x15), @"6": @(0x16), @"5": @(0x17), @"=": @(0x18),
            @"9": @(0x19), @"7": @(0x1A), @"-": @(0x1B), @"8": @(0x1C),
            @"0": @(0x1D), @"]": @(0x1E), @"o": @(0x1F), @"u": @(0x20),
            @"[": @(0x21), @"i": @(0x22), @"p": @(0x23), @"l": @(0x25),
            @"j": @(0x26), @"'": @(0x27), @"k": @(0x28), @";": @(0x29),
            @"\\":@(0x2A), @",": @(0x2B), @"/": @(0x2C), @"n": @(0x2D),
            @"m": @(0x2E), @".": @(0x2F), @"`": @(0x32),
        };
    }
    return s_charToKeyCode;
}

static CGEventFlags modifierFlagsForChar(unichar c) {
    switch (c) {
        case '+': return kCGEventFlagMaskShift;
        case '^': return kCGEventFlagMaskControl;
        case '!': return kCGEventFlagMaskAlternate;
        case '#': return kCGEventFlagMaskCommand;
        default:  return 0;
    }
}

static id handleSendImpl(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return nil;

    NSString *text = [args[0] description];
    if ([text length] == 0) return nil;

    BOOL rawMode = NO;
    if ([args count] >= 2) {
        NSInteger flag = [args[1] integerValue];
        if (flag == 1) rawMode = YES;
    }

    NSDictionary *specialKeys = getSpecialKeys();
    NSDictionary *charToKey = getCharToKeyCode();

    NSUInteger pos = 0;
    NSUInteger len = [text length];
    CGEventFlags modifierFlags = 0;
    BOOL modifierHeld = NO;

    while (pos < len) {
        unichar c = [text characterAtIndex:pos];

        if (rawMode) {
            sendUnicodeChar(c, modifierFlags);
            usleep(s_sendKeyDelay * 1000);
            pos++;
            continue;
        }

        if (c == '+' || c == '^' || c == '!' || c == '#') {
            modifierFlags |= modifierFlagsForChar(c);
            modifierHeld = YES;
            pos++;
            continue;
        }

        if (c == '{') {
            pos++;
            NSUInteger nameStart = pos;
            while (pos < len && [text characterAtIndex:pos] != '}') pos++;
            NSString *keyToken = [text substringWithRange:NSMakeRange(nameStart, pos - nameStart)];
            if (pos < len) pos++;

            NSString *keyName = [keyToken stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceCharacterSet]];
            if ([keyName length] == 0) continue;

            NSString *lowerName = [keyName lowercaseString];

            if ([lowerName isEqualToString:@"raw"]) {
                rawMode = YES;
                continue;
            }

            if ([lowerName hasPrefix:@"asc "]) {
                NSString *ascStr = [lowerName substringFromIndex:4];
                unsigned int codePoint = 0;
                NSScanner *scanner = [NSScanner scannerWithString:ascStr];
                if ([ascStr hasPrefix:@"0x"] || [ascStr hasPrefix:@"0X"]) {
                    scanner.scanLocation = 2;
                    [scanner scanHexInt:&codePoint];
                } else {
                    int signedVal = 0;
                    [scanner scanInt:&signedVal];
                    codePoint = (unsigned int)signedVal;
                }
                if (codePoint > 0 && codePoint <= 0x10FFFF) {
                    if (codePoint <= 0xFFFF) {
                        sendUnicodeChar((unichar)codePoint, modifierFlags);
                    } else {

                        unichar hi = (unichar)((codePoint - 0x10000) / 0x400 + 0xD800);
                        unichar lo = (unichar)((codePoint - 0x10000) % 0x400 + 0xDC00);
                        unichar surrogate[2] = {hi, lo};
                        CGEventRef downEvt = CGEventCreateKeyboardEvent(NULL, 0, true);
                        if (downEvt) {
                            CGEventKeyboardSetUnicodeString(downEvt, 2, surrogate);
                            if (modifierFlags) CGEventSetFlags(downEvt, modifierFlags);
                            CGEventPost(kCGHIDEventTap, downEvt);
                            CFRelease(downEvt);
                        }
                        CGEventRef upEvt = CGEventCreateKeyboardEvent(NULL, 0, false);
                        if (upEvt) {
                            CGEventKeyboardSetUnicodeString(upEvt, 2, surrogate);
                            if (modifierFlags) CGEventSetFlags(upEvt, modifierFlags);
                            CGEventPost(kCGHIDEventTap, upEvt);
                            CFRelease(upEvt);
                        }
                    }
                }
                if (modifierHeld) { modifierFlags = 0; modifierHeld = NO; }
                usleep(s_sendKeyDelay * 1000);
                continue;
            }

            NSArray *parts = [keyName componentsSeparatedByCharactersInSet:
                              [NSCharacterSet whitespaceCharacterSet]];
            NSString *lastWord = ([parts count] > 1) ?
                [[parts lastObject] lowercaseString] : nil;

            if ([parts count] == 2 && lastWord &&
                ([lastWord isEqualToString:@"on"] ||
                 [lastWord isEqualToString:@"off"] ||
                 [lastWord isEqualToString:@"toggle"])) {
                NSString *lockName = [parts[0] lowercaseString];
                NSNumber *lockCode = specialKeys[lockName];
                if (lockCode) {
                    CGKeyCode keyCode = (CGKeyCode)[lockCode unsignedIntegerValue];
                    BOOL shouldToggle = NO;

                    if ([lastWord isEqualToString:@"toggle"]) {
                        shouldToggle = YES;
                    } else if ([lockName isEqualToString:@"numlock"] ||
                               [lockName isEqualToString:@"scrolllock"]) {

                        shouldToggle = YES;
                    } else {

                        CGEventFlags curFlags = CGEventSourceFlagsState(
                            kCGEventSourceStateHIDSystemState);
                        BOOL isOn = (curFlags & kCGEventFlagMaskAlphaShift) != 0;
                        if ([lastWord isEqualToString:@"on"] && !isOn) shouldToggle = YES;
                        if ([lastWord isEqualToString:@"off"] && isOn) shouldToggle = YES;
                    }

                    if (shouldToggle) {
                        sendKeyEvent(keyCode, 0, true);
                        usleep(s_sendKeyDownDelay * 1000);
                        sendKeyEvent(keyCode, 0, false);
                    }
                }
                if (modifierHeld) { modifierFlags = 0; modifierHeld = NO; }
                usleep(s_sendKeyDelay * 1000);
                continue;
            }

            BOOL isKeyDown = NO;
            BOOL isKeyUp = NO;
            NSString *baseKeyName = lowerName;

            if ([parts count] >= 2 && lastWord) {
                if ([lastWord isEqualToString:@"down"]) {
                    isKeyDown = YES;
                    NSArray *keyParts = [parts subarrayWithRange:
                        NSMakeRange(0, [parts count] - 1)];
                    baseKeyName = [[keyParts componentsJoinedByString:@" "]
                        lowercaseString];
                } else if ([lastWord isEqualToString:@"up"]) {
                    isKeyUp = YES;
                    NSArray *keyParts = [parts subarrayWithRange:
                        NSMakeRange(0, [parts count] - 1)];
                    baseKeyName = [[keyParts componentsJoinedByString:@" "]
                        lowercaseString];
                }
            }

            NSNumber *keyCodeNum = specialKeys[baseKeyName];
            BOOL isMediaKey = NO;

            if (!keyCodeNum && [baseKeyName length] == 1) {
                keyCodeNum = charToKey[baseKeyName];
            }

            if (keyCodeNum) {
                CGKeyCode keyCode = (CGKeyCode)[keyCodeNum unsignedIntegerValue];

                isMediaKey = [baseKeyName hasPrefix:@"volume_"] ||
                             [baseKeyName hasPrefix:@"media_"] ||
                             [baseKeyName hasPrefix:@"launch_"] ||
                             [baseKeyName hasPrefix:@"browser_"] ||
                             [baseKeyName isEqualToString:@"sleep"] ||
                             [baseKeyName isEqualToString:@"appskey"];

                if (isKeyDown) {
                    if (isMediaKey) sendMediaKey(keyCode, YES);
                    else sendKeyEvent(keyCode, modifierFlags, true);
                } else if (isKeyUp) {
                    if (isMediaKey) sendMediaKey(keyCode, NO);
                    else sendKeyEvent(keyCode, modifierFlags, false);
                } else {
                    if (isMediaKey) {
                        sendMediaKey(keyCode, YES);
                        usleep(s_sendKeyDownDelay * 1000);
                        sendMediaKey(keyCode, NO);
                    } else {
                        tapSpecialKey(keyCode, modifierFlags);
                    }
                }
            } else {

                NSString *actualKey = parts[0];
                NSInteger repeatCount = 1;

                if ([parts count] >= 2 && !isKeyDown && !isKeyUp) {
                    NSInteger parsed = [parts[1] integerValue];
                    if (parsed > 0) repeatCount = parsed;
                }

                if ([actualKey length] == 1) {
                    unichar literalChar = [actualKey characterAtIndex:0];
                    for (NSInteger i = 0; i < repeatCount; i++) {
                        sendUnicodeChar(literalChar, modifierFlags);
                        if (i < repeatCount - 1) usleep(s_sendKeyDelay * 1000);
                    }
                }
            }

            if (modifierHeld) {
                modifierFlags = 0;
                modifierHeld = NO;
            }

            usleep(s_sendKeyDelay * 1000);
            continue;
        }

        if (c == '}') {
            pos++;
            continue;
        }

        sendUnicodeChar(c, modifierFlags);

        if (modifierHeld) {
            modifierFlags = 0;
            modifierHeld = NO;
        }

        usleep(s_sendKeyDelay * 1000);
        pos++;
    }

    return nil;
}

void CmdRegister_Send(CommandRegistry *registry) {
    [registry registerCommand:@"Send" handler:^id(NSArray *args, VariableStore *store) {
        return handleSendImpl(args, store);
    }];
}
