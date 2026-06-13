#import "CommandRegistry.h"
#import "variables.h"
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ApplicationServices/ApplicationServices.h>

static NSString *resolveArg(NSString *arg, VariableStore *store) {
    if (!arg) return @"";

    if ([arg length] >= 2 &&
        [arg characterAtIndex:0] == '"' &&
        [arg characterAtIndex:[arg length] - 1] == '"') {
        arg = [arg substringWithRange:NSMakeRange(1, [arg length] - 2)];
    }

    if ([arg hasPrefix:@"$"] && [arg length] > 1) {
        unichar second = [arg characterAtIndex:1];
        if ((second >= 'a' && second <= 'z') ||
            (second >= 'A' && second <= 'Z') ||
            second == '_') {
            NSString *resolved = [store resolveVariable:arg];
            if (resolved) return resolved;
            return @"0";
        }
    }

    if ([arg hasPrefix:@"@"]) {
        NSString *resolved = [store resolveVariable:arg];
        if (resolved) return resolved;
        return @"0";
    }

    return arg;
}

static BOOL titleMatchesFilter(NSString *windowTitle, NSString *filter) {
    if (!filter || [filter length] == 0) return YES;
    if (!windowTitle) return NO;
    return [windowTitle rangeOfString:filter options:NSCaseInsensitiveSearch].location != NSNotFound;
}

static NSArray *getWindowList(void) {
    CFArrayRef windowList = CGWindowListCopyWindowInfo(
        kCGWindowListOptionAll | kCGWindowListExcludeDesktopElements,
        kCGNullWindowID);
    if (!windowList) return @[];
    NSArray *result = (__bridge_transfer NSArray *)windowList;
    return result;
}

static NSDictionary *findWindowEntry(NSString *title, NSString *text) {
    NSArray *windows = getWindowList();
    for (NSDictionary *entry in windows) {
        NSString *winName = entry[(NSString *)kCGWindowName];
        NSString *ownerName = entry[(NSString *)kCGWindowOwnerName];
        NSString *layer = entry[(NSString *)kCGWindowLayer];

        if (layer && [layer integerValue] > 3) continue;

        BOOL matched = titleMatchesFilter(winName, title) || titleMatchesFilter(ownerName, title);
        if (!matched) continue;

        if (text && [text length] > 0) {
            if (!titleMatchesFilter(winName, text) && !titleMatchesFilter(ownerName, text)) continue;
        }

        return entry;
    }
    return nil;
}

static AXUIElementRef createAXWindowFromEntry(NSDictionary *entry) {
    if (!entry) return NULL;
    NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
    NSString *winName = entry[(NSString *)kCGWindowName];
    if (!pid) return NULL;

    AXUIElementRef app = AXUIElementCreateApplication([pid intValue]);
    if (!app) return NULL;

    CFArrayRef children = NULL;
    AXError err = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, (CFTypeRef *)&children);
    if (err != kAXErrorSuccess || !children) {
        CFRelease(app);
        return NULL;
    }

    AXUIElementRef result = NULL;
    CFIndex count = CFArrayGetCount(children);

    if (winName && [winName length] > 0) {
        for (CFIndex i = 0; i < count; i++) {
            AXUIElementRef win = (AXUIElementRef)CFArrayGetValueAtIndex(children, i);
            CFTypeRef titleRef = NULL;
            AXError titleErr = AXUIElementCopyAttributeValue(win, kAXTitleAttribute, &titleRef);
            if (titleErr == kAXErrorSuccess && titleRef) {
                if (CFGetTypeID(titleRef) == CFStringGetTypeID() &&
                    CFStringCompare((CFStringRef)titleRef, (__bridge CFStringRef)winName, kCFCompareCaseInsensitive) == kCFCompareEqualTo) {
                    result = (AXUIElementRef)CFRetain(win);
                    CFRelease(titleRef);
                    break;
                }
                CFRelease(titleRef);
            }
        }
    }

    if (!result && count > 0) {
        result = (AXUIElementRef)CFRetain(CFArrayGetValueAtIndex(children, 0));
    }

    CFRelease(children);
    CFRelease(app);
    return result;
}

static NSString *getAXStringAttribute(AXUIElementRef element, CFStringRef attribute) {
    if (!element) return nil;
    CFTypeRef value = NULL;
    AXError err = AXUIElementCopyAttributeValue(element, attribute, &value);
    if (err != kAXErrorSuccess || !value) return nil;

    if (CFGetTypeID(value) == CFStringGetTypeID()) {
        return (__bridge_transfer NSString *)value;
    }
    CFRelease(value);
    return nil;
}

static BOOL getAXBoolAttribute(AXUIElementRef element, CFStringRef attribute) {
    if (!element) return NO;
    CFBooleanRef value = NULL;
    AXError err = AXUIElementCopyAttributeValue(element, attribute, (CFTypeRef *)&value);
    if (err != kAXErrorSuccess || !value) return NO;
    BOOL result = CFBooleanGetValue(value);
    CFRelease(value);
    return result;
}

static NSRect getAXWindowRect(AXUIElementRef window) {
    if (window == NULL) return NSZeroRect;

    CFTypeRef posRef = NULL;
    CFTypeRef sizeRef = NULL;
    AXError posErr = AXUIElementCopyAttributeValue(window, kAXPositionAttribute, &posRef);
    AXError sizeErr = AXUIElementCopyAttributeValue(window, kAXSizeAttribute, &sizeRef);

    CGPoint pos;
    CGSize size;
    NSRect rect = NSZeroRect;

    if (posErr == kAXErrorSuccess && posRef) {
        if (AXValueGetValue(posRef, (AXValueType)kAXValueCGPointType, &pos)) {
            rect.origin.x = pos.x;
            rect.origin.y = pos.y;
        }
        CFRelease(posRef);
    }

    if (sizeErr == kAXErrorSuccess && sizeRef) {
        if (AXValueGetValue(sizeRef, (AXValueType)kAXValueCGSizeType, &size)) {
            rect.size.width = size.width;
            rect.size.height = size.height;
        }
        CFRelease(sizeRef);
    }

    return rect;
}

static NSInteger getAXWindowState(AXUIElementRef window, pid_t pid) {
    if (window == NULL) return 0;

    NSInteger state = 1;

    BOOL isMinimized = getAXBoolAttribute(window, kAXMinimizedAttribute);
    if (isMinimized) {
        state |= 16;
    } else {
        state |= 2;
    }

    NSRunningApplication *frontApp = [[NSWorkspace sharedWorkspace] frontmostApplication];
    if (frontApp && frontApp.processIdentifier == pid) {
        state |= 4;
    }

    state |= 8;

    NSRect winRect = getAXWindowRect(window);
    NSScreen *mainScreen = [NSScreen mainScreen];
    NSRect screenFrame = [mainScreen frame];
    if (winRect.size.width >= screenFrame.size.width - 10 &&
        winRect.size.height >= screenFrame.size.height - 10) {
        state |= 32;
    }

    return state;
}

static id handleWinList(NSArray *args, VariableStore *store) {
    NSString *filter = nil;
    if ([args count] >= 1) {
        filter = resolveArg(args[0], store);
        if ([filter length] == 0) filter = nil;
    }

    NSArray *windows = getWindowList();
    NSMutableArray *result = [NSMutableArray array];
    NSInteger count = 0;

    for (NSDictionary *entry in windows) {
        NSString *winName = entry[(NSString *)kCGWindowName] ?: @"";
        NSString *ownerName = entry[(NSString *)kCGWindowOwnerName] ?: @"";
        NSString *layer = entry[(NSString *)kCGWindowLayer];

        if (layer && [layer integerValue] > 3) continue;

        NSString *displayName = ([winName length] > 0) ? winName : ownerName;
        if ([displayName length] == 0) continue;

        if (filter) {
            if (!titleMatchesFilter(winName, filter) && !titleMatchesFilter(ownerName, filter)) {
                continue;
            }
        }

        NSString *handle = [NSString stringWithFormat:@"%@", entry[(NSString *)kCGWindowNumber]];
        [result addObject:@[displayName, handle]];
        count++;
    }

    NSMutableArray *finalResult = [NSMutableArray array];
    [finalResult addObject:@[[NSString stringWithFormat:@"%ld", (long)count], @"0"]];
    for (NSArray *entry in result) {
        [finalResult addObject:entry];
    }

    return finalResult;
}

static id handleWinExists(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    return entry ? @"1" : @"0";
}

static id handleWinActive(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
    if (!pid) return @"0";

    NSRunningApplication *frontApp = [[NSWorkspace sharedWorkspace] frontmostApplication];
    if (frontApp && frontApp.processIdentifier == [pid intValue]) {
        return @"1";
    }
    return @"0";
}

static id handleWinGetHandle(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    NSNumber *winNum = entry[(NSString *)kCGWindowNumber];
    return winNum ? [NSString stringWithFormat:@"%@", winNum] : @"0";
}

static id handleWinGetProcess(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
    return pid ? [NSString stringWithFormat:@"%d", [pid intValue]] : @"0";
}

static id handleWinGetClassList(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"";

    NSMutableString *result = [NSMutableString string];

    NSString *role = getAXStringAttribute(window, kAXRoleAttribute);
    if (role) [result appendString:role];

    CFArrayRef children = NULL;
    AXError err = AXUIElementCopyAttributeValue(window, kAXChildrenAttribute, (CFTypeRef *)&children);
    if (err == kAXErrorSuccess && children) {
        CFIndex count = CFArrayGetCount(children);
        for (CFIndex i = 0; i < count && i < 50; i++) {
            AXUIElementRef child = (AXUIElementRef)CFArrayGetValueAtIndex(children, i);
            NSString *childRole = getAXStringAttribute(child, kAXRoleAttribute);
            if (childRole) {
                [result appendString:@"\n"];
                [result appendString:childRole];
            }
        }
        CFRelease(children);
    }

    CFRelease(window);
    return result;
}

static id handleWinGetTitle(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (window) {
        NSString *axTitle = getAXStringAttribute(window, kAXTitleAttribute);
        CFRelease(window);
        if (axTitle && [axTitle length] > 0) return axTitle;
    }

    NSString *winName = entry[(NSString *)kCGWindowName];
    if (winName && [winName length] > 0) return winName;

    NSString *ownerName = entry[(NSString *)kCGWindowOwnerName];
    return ownerName ?: @"";
}

static id handleWinGetPos(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @[@"0", @"0", @"0", @"0"];
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @[@"0", @"0", @"0", @"0"];

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) {

        NSDictionary *bounds = entry[(NSString *)kCGWindowBounds];
        if (bounds) {
            return @[
                [NSString stringWithFormat:@"%d", [bounds[@"X"] intValue]],
                [NSString stringWithFormat:@"%d", [bounds[@"Y"] intValue]],
                [NSString stringWithFormat:@"%d", [bounds[@"Width"] intValue]],
                [NSString stringWithFormat:@"%d", [bounds[@"Height"] intValue]]
            ];
        }
        return @[@"0", @"0", @"0", @"0"];
    }

    NSRect rect = getAXWindowRect(window);
    CFRelease(window);

    NSScreen *primaryScreen = [[NSScreen screens] firstObject];
    CGFloat screenHeight = [primaryScreen frame].size.height;
    CGFloat topY = screenHeight - rect.origin.y - rect.size.height;

    return @[
        [NSString stringWithFormat:@"%d", (int)rect.origin.x],
        [NSString stringWithFormat:@"%d", (int)topY],
        [NSString stringWithFormat:@"%d", (int)rect.size.width],
        [NSString stringWithFormat:@"%d", (int)rect.size.height]
    ];
}

static id handleWinGetState(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"1";

    NSInteger state = getAXWindowState(window, [pid intValue]);
    CFRelease(window);
    return [NSString stringWithFormat:@"%ld", (long)state];
}

static id handleWinGetText(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) {

        NSString *winName = entry[(NSString *)kCGWindowName];
        return winName ?: @"";
    }

    NSString *value = getAXStringAttribute(window, kAXValueAttribute);
    if (value && [value length] > 0) {
        CFRelease(window);
        return value;
    }

    NSString *winTitle = getAXStringAttribute(window, kAXTitleAttribute);
    CFRelease(window);
    return winTitle ?: @"";
}

static id handleWinActivate(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
    if (!pid) return @"0";

    NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:[pid intValue]];
    if (app) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [app activateWithOptions:NSApplicationActivateIgnoringOtherApps];
#pragma clang diagnostic pop
    }

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (window) {
        AXUIElementPerformAction(window, kAXRaiseAction);
        CFRelease(window);
    }

    return @"1";
}

static id handleWinClose(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    CFTypeRef buttonRef = NULL;
    AXError err = AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute, &buttonRef);
    if (err == kAXErrorSuccess && buttonRef) {
        AXUIElementPerformAction((AXUIElementRef)buttonRef, kAXPressAction);
        CFRelease(buttonRef);
        CFRelease(window);
        return @"1";
    }

    AXUIElementPerformAction(window, (CFStringRef)@"AXCancel");
    CFRelease(window);
    return @"1";
}

static id handleWinKill(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
    if (!pid) return @"0";

    NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:[pid intValue]];
    if (app) {
        BOOL ok = [app forceTerminate];
        return ok ? @"1" : @"0";
    }
    return @"0";
}

static id handleWinMinimize(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    AXError err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanTrue);
    CFRelease(window);
    return (err == kAXErrorSuccess) ? @"1" : @"0";
}

static id handleWinMaximize(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    NSScreen *screen = [NSScreen mainScreen];
    NSRect screenFrame = [screen visibleFrame];

    CGPoint pos = { screenFrame.origin.x, screenFrame.origin.y };
    CGSize size = { screenFrame.size.width, screenFrame.size.height };

    AXValueRef posValue = AXValueCreate((AXValueType)kAXValueCGPointType, &pos);
    AXValueRef sizeValue = AXValueCreate((AXValueType)kAXValueCGSizeType, &size);

    AXError posErr = AXUIElementSetAttributeValue(window, kAXPositionAttribute, posValue);
    AXError sizeErr = AXUIElementSetAttributeValue(window, kAXSizeAttribute, sizeValue);

    if (posValue) CFRelease(posValue);
    if (sizeValue) CFRelease(sizeValue);
    CFRelease(window);

    return (posErr == kAXErrorSuccess && sizeErr == kAXErrorSuccess) ? @"1" : @"0";
}

static id handleWinRestore(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    BOOL isMinimized = getAXBoolAttribute(window, kAXMinimizedAttribute);
    if (isMinimized) {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanFalse);
    }

    CFRelease(window);
    return @"1";
}

static id handleWinSetState(NSArray *args, VariableStore *store) {
    if ([args count] < 3) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);
    NSInteger flags = [resolveArg(args[2], store) integerValue];

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    AXError err = kAXErrorSuccess;

    switch (flags) {
        case 0:
            err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanTrue);
            break;
        case 3:
        {
            NSScreen *screen = [NSScreen mainScreen];
            NSRect frame = [screen visibleFrame];
            CGPoint pos = { frame.origin.x, frame.origin.y };
            CGSize size = { frame.size.width, frame.size.height };
            AXValueRef posVal = AXValueCreate((AXValueType)kAXValueCGPointType, &pos);
            AXValueRef sizeVal = AXValueCreate((AXValueType)kAXValueCGSizeType, &size);
            AXUIElementSetAttributeValue(window, kAXPositionAttribute, posVal);
            AXUIElementSetAttributeValue(window, kAXSizeAttribute, sizeVal);
            if (posVal) CFRelease(posVal);
            if (sizeVal) CFRelease(sizeVal);
            break;
        }
        case 5:
            err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanFalse);
            break;
        case 6:
            err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanTrue);
            break;
        case 9:
        {
            BOOL isMin = getAXBoolAttribute(window, kAXMinimizedAttribute);
            if (isMin) {
                err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanFalse);
            }
            break;
        }
        default:
            break;
    }

    CFRelease(window);
    return (err == kAXErrorSuccess) ? @"1" : @"0";
}

static id handleWinSetTitle(NSArray *args, VariableStore *store) {
    if ([args count] < 3) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);
    NSString *newTitle = resolveArg(args[2], store);

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    AXError err = AXUIElementSetAttributeValue(window, kAXTitleAttribute, (__bridge CFStringRef)newTitle);
    CFRelease(window);
    return (err == kAXErrorSuccess) ? @"1" : @"0";
}

static id handleWinSetOnTop(NSArray *args, VariableStore *store) {
    if ([args count] < 3) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);
    NSInteger flag = [resolveArg(args[2], store) integerValue];

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    CFRelease(window);
    return @"1";
}

static id handleWinMove(NSArray *args, VariableStore *store) {
    if ([args count] < 4) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);
    CGFloat x = [resolveArg(args[2], store) doubleValue];
    CGFloat y = [resolveArg(args[3], store) doubleValue];

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    NSScreen *primaryScreen = [[NSScreen screens] firstObject];
    CGFloat screenHeight = [primaryScreen frame].size.height;

    NSRect currentRect = getAXWindowRect(window);
    CGFloat width = currentRect.size.width;
    CGFloat height = currentRect.size.height;

    if ([args count] >= 5) {
        width = [resolveArg(args[4], store) doubleValue];
    }
    if ([args count] >= 6) {
        height = [resolveArg(args[5], store) doubleValue];
    }

    CGFloat macY = screenHeight - y - height;

    CGPoint pos = { x, macY };
    CGSize size = { width, height };

    AXValueRef posValue = AXValueCreate((AXValueType)kAXValueCGPointType, &pos);
    AXValueRef sizeValue = AXValueCreate((AXValueType)kAXValueCGSizeType, &size);

    AXError posErr = kAXErrorSuccess;
    AXError sizeErr = kAXErrorSuccess;

    if (posValue) {
        posErr = AXUIElementSetAttributeValue(window, kAXPositionAttribute, posValue);
        CFRelease(posValue);
    }
    if (sizeValue) {
        sizeErr = AXUIElementSetAttributeValue(window, kAXSizeAttribute, sizeValue);
        CFRelease(sizeValue);
    }

    CFRelease(window);
    return (posErr == kAXErrorSuccess) ? @"1" : @"0";
}

static id handleWinWait(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;
    double timeoutSec = 0;
    if ([args count] >= 3) {
        timeoutSec = [resolveArg(args[2], store) doubleValue];
    }

    NSDate *start = [NSDate date];
    NSTimeInterval pollInterval = 0.25;

    while (1) {
        NSDictionary *entry = findWindowEntry(title, text);
        if (entry) {
            NSNumber *winNum = entry[(NSString *)kCGWindowNumber];
            return winNum ? [NSString stringWithFormat:@"%@", winNum] : @"1";
        }

        if (timeoutSec > 0) {
            NSTimeInterval elapsed = -[start timeIntervalSinceNow];
            if (elapsed >= timeoutSec) {
                return @"0";
            }
        }

        [NSThread sleepForTimeInterval:pollInterval];
    }
}

static id handleWinWaitActive(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;
    double timeoutSec = 0;
    if ([args count] >= 3) {
        timeoutSec = [resolveArg(args[2], store) doubleValue];
    }

    NSDate *start = [NSDate date];
    NSTimeInterval pollInterval = 0.25;

    while (1) {
        NSDictionary *entry = findWindowEntry(title, text);
        if (entry) {
            NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
            NSRunningApplication *frontApp = [[NSWorkspace sharedWorkspace] frontmostApplication];
            if (frontApp && frontApp.processIdentifier == [pid intValue]) {
                NSNumber *winNum = entry[(NSString *)kCGWindowNumber];
                return winNum ? [NSString stringWithFormat:@"%@", winNum] : @"1";
            }
        }

        if (timeoutSec > 0) {
            NSTimeInterval elapsed = -[start timeIntervalSinceNow];
            if (elapsed >= timeoutSec) {
                return @"0";
            }
        }

        [NSThread sleepForTimeInterval:pollInterval];
    }
}

static id handleWinWaitClose(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;
    double timeoutSec = 0;
    if ([args count] >= 3) {
        timeoutSec = [resolveArg(args[2], store) doubleValue];
    }

    NSDate *start = [NSDate date];
    NSTimeInterval pollInterval = 0.25;

    while (1) {
        NSDictionary *entry = findWindowEntry(title, text);
        if (!entry) {
            return @"1";
        }

        if (timeoutSec > 0) {
            NSTimeInterval elapsed = -[start timeIntervalSinceNow];
            if (elapsed >= timeoutSec) {
                return @"0";
            }
        }

        [NSThread sleepForTimeInterval:pollInterval];
    }
}

static id handleWinMinimizeAll(NSArray *args, VariableStore *store) {
    NSArray *windows = getWindowList();
    NSInteger count = 0;

    for (NSDictionary *entry in windows) {
        NSString *layer = entry[(NSString *)kCGWindowLayer];
        if (layer && [layer integerValue] > 3) continue;

        NSString *ownerName = entry[(NSString *)kCGWindowOwnerName];
        if ([ownerName length] == 0) continue;

        AXUIElementRef window = createAXWindowFromEntry(entry);
        if (window) {
            AXError err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanTrue);
            if (err == kAXErrorSuccess) count++;
            CFRelease(window);
        }
    }

    return (count > 0) ? @"1" : @"0";
}

static id handleWinFlash(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;
    NSInteger count = ([args count] >= 3) ? [resolveArg(args[2], store) integerValue] : 4;
    NSInteger delayMs = ([args count] >= 4) ? [resolveArg(args[3], store) integerValue] : 500;

    if (count < 1) count = 1;
    if (delayMs < 0) delayMs = 0;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    NSTimeInterval delaySec = delayMs / 1000.0;

    for (NSInteger i = 0; i < count; i++) {

        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanTrue);
        if (delaySec > 0) [NSThread sleepForTimeInterval:delaySec];

        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanFalse);
        if (delaySec > 0 && i < count - 1) [NSThread sleepForTimeInterval:delaySec];
    }

    CFRelease(window);
    return @"1";
}

static id handleWinGetClientSize(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @[@"0", @"0"];
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @[@"0", @"0"];

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @[@"0", @"0"];

    NSRect rect = getAXWindowRect(window);
    CFRelease(window);

    if (rect.size.width <= 0 || rect.size.height <= 0) {
        return @[@"0", @"0"];
    }

    CGFloat titleBarHeight = 22.0;
    CGFloat clientWidth = rect.size.width;
    CGFloat clientHeight = rect.size.height - titleBarHeight;
    if (clientHeight < 0) clientHeight = 0;

    return @[
        [NSString stringWithFormat:@"%d", (int)clientWidth],
        [NSString stringWithFormat:@"%d", (int)clientHeight]
    ];
}

static id handleWinSetTrans(NSArray *args, VariableStore *store) {
    if ([args count] < 3) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = resolveArg(args[1], store);
    NSInteger transparency = [resolveArg(args[2], store) integerValue];

    if (transparency < 0) transparency = 0;
    if (transparency > 255) transparency = 255;

    NSDictionary *entry = findWindowEntry(title, text);
    if (!entry) return @"0";

    AXUIElementRef window = createAXWindowFromEntry(entry);
    if (!window) return @"0";

    float alpha = (float)transparency / 255.0f;

    (void)alpha;

    CFRelease(window);
    return @"1";
}

static id handleWinWaitNotActive(NSArray *args, VariableStore *store) {
    if ([args count] < 1) return @"0";
    NSString *title = resolveArg(args[0], store);
    NSString *text = ([args count] >= 2) ? resolveArg(args[1], store) : nil;
    double timeoutSec = 0;
    if ([args count] >= 3) {
        timeoutSec = [resolveArg(args[2], store) doubleValue];
    }

    NSDate *start = [NSDate date];
    NSTimeInterval pollInterval = 0.25;

    while (1) {
        NSDictionary *entry = findWindowEntry(title, text);
        if (!entry) {

            return @"1";
        }

        NSNumber *pid = entry[(NSString *)kCGWindowOwnerPID];
        NSRunningApplication *frontApp = [[NSWorkspace sharedWorkspace] frontmostApplication];
        if (!frontApp || frontApp.processIdentifier != [pid intValue]) {

            return @"1";
        }

        if (timeoutSec > 0) {
            NSTimeInterval elapsed = -[start timeIntervalSinceNow];
            if (elapsed >= timeoutSec) {
                return @"0";
            }
        }

        [NSThread sleepForTimeInterval:pollInterval];
    }
}

static id handleWinMinimizeAllUndo(NSArray *args, VariableStore *store) {
    NSArray *windows = getWindowList();
    NSInteger count = 0;

    for (NSDictionary *entry in windows) {
        NSString *layer = entry[(NSString *)kCGWindowLayer];
        if (layer && [layer integerValue] > 3) continue;

        NSString *ownerName = entry[(NSString *)kCGWindowOwnerName];
        if ([ownerName length] == 0) continue;

        AXUIElementRef window = createAXWindowFromEntry(entry);
        if (window) {
            BOOL isMinimized = getAXBoolAttribute(window, kAXMinimizedAttribute);
            if (isMinimized) {
                AXError err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute, kCFBooleanFalse);
                if (err == kAXErrorSuccess) count++;
            }
            CFRelease(window);
        }
    }

    return (count > 0) ? @"1" : @"0";
}

void CmdRegister_WindowFuncs(CommandRegistry *registry) {
    [registry registerCommand:@"WinList" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinList(args, store);
    }];
    [registry registerCommand:@"WinExists" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinExists(args, store);
    }];
    [registry registerCommand:@"WinActive" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinActive(args, store);
    }];
    [registry registerCommand:@"WinGetHandle" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetHandle(args, store);
    }];
    [registry registerCommand:@"WinGetProcess" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetProcess(args, store);
    }];
    [registry registerCommand:@"WinGetClassList" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetClassList(args, store);
    }];
    [registry registerCommand:@"WinGetTitle" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetTitle(args, store);
    }];
    [registry registerCommand:@"WinGetPos" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetPos(args, store);
    }];
    [registry registerCommand:@"WinGetState" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetState(args, store);
    }];
    [registry registerCommand:@"WinGetText" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetText(args, store);
    }];
    [registry registerCommand:@"WinActivate" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinActivate(args, store);
    }];
    [registry registerCommand:@"WinClose" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinClose(args, store);
    }];
    [registry registerCommand:@"WinKill" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinKill(args, store);
    }];
    [registry registerCommand:@"WinMinimize" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinMinimize(args, store);
    }];
    [registry registerCommand:@"WinMaximize" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinMaximize(args, store);
    }];
    [registry registerCommand:@"WinRestore" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinRestore(args, store);
    }];
    [registry registerCommand:@"WinSetState" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinSetState(args, store);
    }];
    [registry registerCommand:@"WinSetTitle" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinSetTitle(args, store);
    }];
    [registry registerCommand:@"WinSetOnTop" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinSetOnTop(args, store);
    }];
    [registry registerCommand:@"WinMove" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinMove(args, store);
    }];
    [registry registerCommand:@"WinWait" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinWait(args, store);
    }];
    [registry registerCommand:@"WinWaitActive" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinWaitActive(args, store);
    }];
    [registry registerCommand:@"WinWaitClose" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinWaitClose(args, store);
    }];
    [registry registerCommand:@"WinMinimizeAll" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinMinimizeAll(args, store);
    }];
    [registry registerCommand:@"WinFlash" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinFlash(args, store);
    }];
    [registry registerCommand:@"WinGetClientSize" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinGetClientSize(args, store);
    }];
    [registry registerCommand:@"WinSetTrans" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinSetTrans(args, store);
    }];
    [registry registerCommand:@"WinWaitNotActive" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinWaitNotActive(args, store);
    }];
    [registry registerCommand:@"WinMinimizeAllUndo" handler:^id(NSArray *args, VariableStore *store) {
        return handleWinMinimizeAllUndo(args, store);
    }];
}
