#import "variables.h"
#import <sys/utsname.h>
#import <AppKit/AppKit.h>

@implementation VariableStore {
    NSMutableDictionary *_store;
    NSMutableSet *_constNames;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _store = [NSMutableDictionary new];
        _constNames = [NSMutableSet new];
        _errorValue = 0;
        _extendedValue = 0;
    }
    return self;
}

- (NSString *)normalizedName:(NSString *)name {
    return [name lowercaseString];
}

- (void)setValue:(id)value forName:(NSString *)name {
    _store[[self normalizedName:name]] = value;
}

- (id)valueForName:(NSString *)name {
    if ([name hasPrefix:@"@"]) {
        return [self macroValue:name];
    }
    return _store[[self normalizedName:name]];
}

- (void)setArrayElement:(NSString *)value atIndex:(NSUInteger)index forName:(NSString *)name {
    NSString *key = [self normalizedName:name];
    id existing = _store[key];

    NSMutableArray *arr;
    if ([existing isKindOfClass:[NSArray class]]) {
        arr = [existing mutableCopy];
    } else {
        arr = [NSMutableArray new];
    }

    while ([arr count] <= index) {
        [arr addObject:[NSNull null]];
    }

    arr[index] = value;
    _store[key] = arr;
}

- (NSString *)arrayElementAtIndex:(NSUInteger)index forName:(NSString *)name {
    NSString *key = [self normalizedName:name];
    id existing = _store[key];

    if ([existing isKindOfClass:[NSArray class]]) {
        NSArray *arr = (NSArray *)existing;
        if (index < [arr count]) {
            id elem = arr[index];
            if ([elem isKindOfClass:[NSString class]]) {
                return elem;
            }
        }
    }
    return nil;
}

- (NSString *)macroValue:(NSString *)name {
    if (!name || [name length] == 0) return nil;
    NSString *lower = [name lowercaseString];

    if ([lower isEqualToString:@"@crlf"])       return @"\r\n";
    if ([lower isEqualToString:@"@lf"])          return @"\n";
    if ([lower isEqualToString:@"@cr"])          return @"\r";
    if ([lower isEqualToString:@"@tab"])         return @"\t";
    if ([lower isEqualToString:@"@scriptdir"])   return _scriptDir ?: @"";
    if ([lower isEqualToString:@"@scriptname"])  return _scriptName ?: @"";
    if ([lower isEqualToString:@"@workingdir"])  return [[NSFileManager defaultManager] currentDirectoryPath] ?: @"";
    if ([lower isEqualToString:@"@scriptversion"]) return @"1.0";
    if ([lower isEqualToString:@"@scriptversion"]) return @"1.0";
    if ([lower isEqualToString:@"@osversion"]) {
        NSOperatingSystemVersion ver = [[NSProcessInfo processInfo] operatingSystemVersion];
        return [NSString stringWithFormat:@"%ld.%ld.%ld",
                (long)ver.majorVersion, (long)ver.minorVersion, (long)ver.patchVersion];
    }
    if ([lower isEqualToString:@"@cpuarch"]) {
        struct utsname sysinfo;
        uname(&sysinfo);
        return [NSString stringWithUTF8String:sysinfo.machine];
    }
    if ([lower isEqualToString:@"@scriptexe"] || [lower isEqualToString:@"@scriptexe"]) {
        NSArray *args = [[NSProcessInfo processInfo] arguments];
        return ([args count] > 0) ? args[0] : @"";
    }
    if ([lower isEqualToString:@"@compiled"]) return @"0";
    if ([lower isEqualToString:@"@scriptfullpath"]) {
        return [NSString stringWithFormat:@"%@/%@", _scriptDir ?: @"", _scriptName ?: @""];
    }
    if ([lower isEqualToString:@"@desktopwidth"]) {
        NSScreen *screen = [NSScreen mainScreen];
        CGFloat width = [screen visibleFrame].size.width;
        CGFloat scale = [screen backingScaleFactor];
        if (scale > 1) width = width / scale;
        return [NSString stringWithFormat:@"%d", (int)width];
    }
    if ([lower isEqualToString:@"@desktopheight"]) {
        NSScreen *screen = [NSScreen mainScreen];
        CGFloat height = [screen visibleFrame].size.height;
        CGFloat scale = [screen backingScaleFactor];
        if (scale > 1) height = height / scale;
        return [NSString stringWithFormat:@"%d", (int)height];
    }

    if ([lower isEqualToString:@"@error"])     return [NSString stringWithFormat:@"%ld", (long)_errorValue];
    if ([lower isEqualToString:@"@extended"])   return [NSString stringWithFormat:@"%ld", (long)_extendedValue];
    if ([lower isEqualToString:@"@numparams"]) return @"0";

    return nil;
}

- (NSString *)resolveVariable:(NSString *)ref {
    if (!ref || [ref length] == 0) {
        return ref;
    }

    if ([ref hasPrefix:@"@"]) {
        NSString *macro = [self macroValue:ref];
        return macro ?: @"0";
    }

    if (![ref hasPrefix:@"$"]) {
        return ref;
    }

    NSString *rest = [ref substringFromIndex:1];

    NSRange dotRange = [rest rangeOfString:@"."];
    if (dotRange.location != NSNotFound) {
        NSString *mapName = [rest substringToIndex:dotRange.location];
        NSString *keyPath = [rest substringFromIndex:dotRange.location + 1];
        id result = [self mapValueForKeyPath:keyPath inMap:mapName];
        if (result) {
            if ([result isKindOfClass:[NSString class]]) return result;
            if ([result isKindOfClass:[NSNumber class]]) return [result stringValue];
        }
        return @"";
    }

    NSRange bracketOpen = [rest rangeOfString:@"["];
    if (bracketOpen.location != NSNotFound) {
        NSString *varName = [rest substringToIndex:bracketOpen.location];
        NSString *afterBracket = [rest substringFromIndex:bracketOpen.location + 1];
        NSRange bracketClose = [afterBracket rangeOfString:@"]"];
        if (bracketClose.location != NSNotFound) {
            NSString *indexStr = [afterBracket substringToIndex:bracketClose.location];
            NSUInteger idx = (NSUInteger)[indexStr integerValue];

            NSString *afterFirstClose = [afterBracket substringFromIndex:bracketClose.location + 1];
            if ([afterFirstClose length] > 0 && [afterFirstClose characterAtIndex:0] == '[') {
                NSRange bracketClose2 = [afterFirstClose rangeOfString:@"]"];
                if (bracketClose2.location != NSNotFound) {
                    NSString *index2Str = [afterFirstClose substringWithRange:NSMakeRange(1, bracketClose2.location - 1)];
                    NSUInteger idx2 = (NSUInteger)[index2Str integerValue];
                    return [self array2DElementAtRow:idx col:idx2 forName:varName];
                }
            }

            return [self arrayElementAtIndex:idx forName:varName];
        }
    }

    id val = [self valueForName:rest];
    if ([val isKindOfClass:[NSString class]]) {
        return val;
    }
    if ([val isKindOfClass:[NSArray class]]) {
        NSArray *arr = (NSArray *)val;
        if ([arr count] > 0 && [arr[0] isKindOfClass:[NSString class]]) {
            return arr[0];
        }
    }

    if (val != nil) {
        return [NSString stringWithFormat:@"$%@", rest];
    }
    return nil;
}

- (void)setConst:(NSString *)name value:(id)value {
    NSString *key = [self normalizedName:name];
    _store[key] = value;
    [_constNames addObject:key];
}

- (BOOL)isConst:(NSString *)name {
    return [_constNames containsObject:[self normalizedName:name]];
}

- (void)setArray2DElement:(id)value atRow:(NSUInteger)row col:(NSUInteger)col forName:(NSString *)name {
    NSString *key = [self normalizedName:name];
    id existing = _store[key];

    NSMutableArray *outerArr;
    if ([existing isKindOfClass:[NSArray class]]) {
        outerArr = [existing mutableCopy];
    } else {
        outerArr = [NSMutableArray new];
    }

    while ([outerArr count] <= row) {
        [outerArr addObject:[NSMutableArray new]];
    }

    NSMutableArray *innerArr;
    id inner = outerArr[row];
    if ([inner isKindOfClass:[NSArray class]]) {
        innerArr = [inner mutableCopy];
    } else {
        innerArr = [NSMutableArray new];
    }

    while ([innerArr count] <= col) {
        [innerArr addObject:[NSNull null]];
    }

    innerArr[col] = value;
    outerArr[row] = innerArr;
    _store[key] = outerArr;
}

- (NSString *)array2DElementAtRow:(NSUInteger)row col:(NSUInteger)col forName:(NSString *)name {
    NSString *key = [self normalizedName:name];
    id existing = _store[key];

    if ([existing isKindOfClass:[NSArray class]]) {
        NSArray *outerArr = (NSArray *)existing;
        if (row < [outerArr count]) {
            id inner = outerArr[row];
            if ([inner isKindOfClass:[NSArray class]]) {
                NSArray *innerArr = (NSArray *)inner;
                if (col < [innerArr count]) {
                    id elem = innerArr[col];
                    if ([elem isKindOfClass:[NSString class]]) return elem;
                }
            }
        }
    }
    return nil;
}

- (NSInteger)arraySizeForName:(NSString *)name {
    id val = [self valueForName:name];
    if ([val isKindOfClass:[NSArray class]]) {
        return (NSInteger)[(NSArray *)val count];
    }
    return -1;
}

- (void)declareMapForName:(NSString *)name {
    NSString *key = [self normalizedName:name];
    _store[key] = [NSMutableDictionary new];
}

- (BOOL)isMapForName:(NSString *)name {
    NSString *key = [self normalizedName:name];
    id val = _store[key];
    return [val isKindOfClass:[NSMutableDictionary class]];
}

- (void)setMapValue:(id)value forKeyPath:(NSString *)keyPath inMap:(NSString *)mapName {
    NSString *key = [self normalizedName:mapName];
    id obj = _store[key];
    if (![obj isKindOfClass:[NSMutableDictionary class]]) {
        obj = [NSMutableDictionary new];
        _store[key] = obj;
    }

    NSArray *parts = [keyPath componentsSeparatedByString:@"."];
    NSMutableDictionary *current = (NSMutableDictionary *)obj;
    for (NSUInteger i = 0; i < [parts count] - 1; i++) {
        NSString *part = parts[i];
        id next = current[part];
        if (![next isKindOfClass:[NSMutableDictionary class]]) {
            next = [NSMutableDictionary new];
            current[part] = next;
        }
        current = (NSMutableDictionary *)next;
    }
    NSString *finalKey = [parts lastObject];
    current[finalKey] = value;
}

- (id)mapValueForKeyPath:(NSString *)keyPath inMap:(NSString *)mapName {
    NSString *key = [self normalizedName:mapName];
    id obj = _store[key];
    if (![obj isKindOfClass:[NSDictionary class]]) return nil;

    NSArray *parts = [keyPath componentsSeparatedByString:@"."];
    id current = obj;
    for (NSString *part in parts) {
        if (![current isKindOfClass:[NSDictionary class]]) return nil;
        current = [(NSDictionary *)current objectForKey:part];
        if (!current || [current isKindOfClass:[NSNull class]]) return nil;
    }
    if ([current isKindOfClass:[NSString class]]) return current;
    if ([current isKindOfClass:[NSNumber class]]) return [current stringValue];
    return nil;
}

@end
