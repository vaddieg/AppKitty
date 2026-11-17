#import "AKStyle.h"

#pragma mark - Helpers

static NSString *AKTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSColor *AKColorFromString(NSString *in) {
    NSString *s = AKTrim(in).lowercaseString;
    if (s.length == 0) return nil;

    static NSDictionary<NSString *, NSColor *> *named;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        named = @{
            @"black": [NSColor blackColor],
            @"white": [NSColor whiteColor],
            @"red": [NSColor redColor],
            @"green": [NSColor greenColor],
            @"blue": [NSColor blueColor],
            @"orange": [NSColor orangeColor],
            @"yellow": [NSColor yellowColor],
            @"gray": [NSColor grayColor],
            @"grey": [NSColor grayColor],
            @"cyan": [NSColor cyanColor],
            @"magenta": [NSColor magentaColor],
            @"purple": [NSColor purpleColor],
            @"brown": [NSColor brownColor],
            @"clear": [NSColor clearColor],
            @"transparent": [NSColor clearColor],
        };
    });
    NSColor *c = named[s];
    if (c) return c;

    if ([s hasPrefix:@"#"]) {
        NSString *hex = [s substringWithRange:NSMakeRange(1, s.length - 1)];
        unsigned int v = 0;
        NSScanner *hsc = [NSScanner scannerWithString:hex];
        if (![hsc scanHexInt:&v]) return nil;
        if (hex.length == 3) {
            v = (v & 0xF) << 8 | (v & 0xF);
            v = (v & 0xF0) << 4 | (v & 0xF0);
            v = (v & 0xF00) << 4 | (v & 0xF00);
        }
        if (hex.length != 3 && hex.length != 6) return nil;
        return [NSColor colorWithSRGBRed:((v >> 16) & 0xFF) / 255.0
                                  green:((v >> 8) & 0xFF) / 255.0
                                   blue:(v & 0xFF) / 255.0
                                  alpha:1.0];
    }

    if ([s hasPrefix:@"rgb"]) {
        NSScanner *sc = [NSScanner scannerWithString:s];
        NSInteger r = 0, g = 0, b = 0;
        NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
        [sc scanUpToCharactersFromSet:digits intoString:NULL];
        if ([sc scanInteger:&r] &&
            [sc scanUpToCharactersFromSet:digits intoString:NULL] &&
            [sc scanInteger:&g] &&
            [sc scanUpToCharactersFromSet:digits intoString:NULL] &&
            [sc scanInteger:&b]) {
            return [NSColor colorWithSRGBRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:1.0];
        }
        return nil;
    }
    return nil;
}

/// Parse a CSS length; supports px, pt, em (em relative to base 13pt).
static BOOL AKLength(NSString *in, CGFloat *out) {
    NSString *s = AKTrim(in);
    if (s.length == 0) return NO;
    NSScanner *sc = [NSScanner scannerWithString:s];
    double v = 0;
    if (![sc scanDouble:&v]) return NO;
    NSString *unit = AKTrim([s substringFromIndex:(NSUInteger)sc.scanLocation]);
    if (unit.length == 0 || [unit isEqualToString:@"px"] || [unit isEqualToString:@"pt"]) {
        *out = (CGFloat)v;
    } else if ([unit isEqualToString:@"em"]) {
        *out = (CGFloat)v * 13.0;
    } else {
        return NO;
    }
    return YES;
}

/// Parse a 1..4-value shorthand like "10" or "5 10 5 10".
static void AKShorthand(NSString *in, CGFloat *a, CGFloat *b, CGFloat *c, CGFloat *d) {
    NSArray<NSString *> *parts = [[in componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]
                                  filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != ''"]];
    if (parts.count == 0) return;
    CGFloat v0 = 0; AKLength(parts[0], &v0);
    if (parts.count == 1) { *a = *b = *c = *d = v0; return; }
    CGFloat v1 = 0; AKLength(parts[1], &v1);
    if (parts.count == 2) { *a = *c = v0; *b = *d = v1; return; }
    CGFloat v2 = 0; AKLength(parts[2], &v2);
    if (parts.count == 3) { *a = v0; *b = *d = v1; *c = v2; return; }
    CGFloat v3 = 0; AKLength(parts[3], &v3);
    *a = v0; *b = v1; *c = v2; *d = v3;
}

#pragma mark - AKStyle

@implementation AKStyle

- (instancetype)init {
    self = [super init];
    if (self) {
        _fontSize = 13.0;
        _textAlign = NSTextAlignmentLeft;
    }
    return self;
}

- (void)ak_mergeFrom:(AKStyle *)o {
    if (!o) return;
    if (o.backgroundColor) _backgroundColor = o.backgroundColor;
    if (o.borderColor) _borderColor = o.borderColor;
    if (o.borderWidth > 0) _borderWidth = o.borderWidth;
    if (o.borderRadius > 0) _borderRadius = o.borderRadius;
    if (o.hasGradient) {
        _hasGradient = YES;
        _gradientIsRadial = o.gradientIsRadial;
        _gradientAngle = o.gradientAngle;
        _gradientColors = o.gradientColors;
    }
    if (o.textColor) _textColor = o.textColor;
    if (o.hasFontSize) { _fontSize = o.fontSize; _hasFontSize = YES; }
    if (o.fontFamily) _fontFamily = o.fontFamily;
    if (o.bold) _bold = YES;
    if (o.italic) _italic = YES;
    _textAlign = o.textAlign;
    if (o.hasWidth) { _hasWidth = YES; _width = o.width; }
    if (o.hasHeight) { _hasHeight = YES; _height = o.height; }
    if (o.hasMinWidth) { _hasMinWidth = YES; _minWidth = o.minWidth; }
    if (o.hasMinHeight) { _hasMinHeight = YES; _minHeight = o.minHeight; }
    if (o.isFlex) _isFlex = YES;
    if (o.flexDirectionColumn) _flexDirectionColumn = YES;
    if (o.hasJustifyContent) { _hasJustifyContent = YES; _justifyContent = o.justifyContent; }
    if (o.hasAlignItems) { _hasAlignItems = YES; _alignItems = o.alignItems; }
    if (o.gap > 0) _gap = o.gap;
    // Copy only values that were actually set — an inline-style object with
    // no padding/margin declarations must not zero out stylesheet values.
    if (o.paddingTop > 0) _paddingTop = o.paddingTop;
    if (o.paddingRight > 0) _paddingRight = o.paddingRight;
    if (o.paddingBottom > 0) _paddingBottom = o.paddingBottom;
    if (o.paddingLeft > 0) _paddingLeft = o.paddingLeft;
    if (o.marginTop > 0) _marginTop = o.marginTop;
    if (o.marginRight > 0) _marginRight = o.marginRight;
    if (o.marginBottom > 0) _marginBottom = o.marginBottom;
    if (o.marginLeft > 0) _marginLeft = o.marginLeft;
    if (o.positionAbsolute) _positionAbsolute = YES;
    if (o.hasTop) { _hasTop = YES; _top = o.top; }
    if (o.hasLeft) { _hasLeft = YES; _left = o.left; }
}

- (NSFont *)ak_font {
    NSFont *font;
    if (self.fontFamily) {
        font = [NSFont fontWithName:self.fontFamily size:self.fontSize];
    }
    if (!font) {
        font = self.bold ? [NSFont boldSystemFontOfSize:self.fontSize]
                        : [NSFont systemFontOfSize:self.fontSize];
    }
    if (self.italic) {
        NSFont *it = [[NSFontManager sharedFontManager] convertFont:font toHaveTrait:NSFontItalicTrait];
        if (it) font = it;
    }
    return font;
}

/// Parse "linear-gradient(90deg, #ff0000, #00ff00)" / "radial-gradient(red, blue)".
+ (void)ak_parseGradient:(NSString *)value into:(AKStyle *)s {
    NSString *v = AKTrim(value);
    BOOL radial = [v hasPrefix:@"radial-gradient"];
    NSRange open = [v rangeOfString:@"("];
    NSRange close = [v rangeOfString:@")" options:NSBackwardsSearch];
    if (open.location == NSNotFound || close.location == NSNotFound) return;
    NSString *inner = [v substringWithRange:NSMakeRange(open.location + 1, close.location - open.location - 1)];

    NSMutableArray<NSColor *> *colors = [NSMutableArray array];
    CGFloat angle = 180.0;
    BOOL first = YES;
    for (NSString *raw in [inner componentsSeparatedByString:@","]) {
        NSString *p = AKTrim(raw);
        if (p.length == 0) continue;
        if (first) {
            first = NO;
            if ([p hasSuffix:@"deg"]) { angle = [p doubleValue]; continue; }
            if ([p hasPrefix:@"to "]) {
                NSString *dir = AKTrim([p substringFromIndex:3]);
                if ([dir isEqualToString:@"right"]) angle = 90;
                else if ([dir isEqualToString:@"left"]) angle = 270;
                else if ([dir isEqualToString:@"top"]) angle = 0;
                else if ([dir isEqualToString:@"bottom"]) angle = 180;
                else if ([dir isEqualToString:@"top right"]) angle = 45;
                else if ([dir isEqualToString:@"top left"]) angle = 315;
                else if ([dir isEqualToString:@"bottom right"]) angle = 135;
                else if ([dir isEqualToString:@"bottom left"]) angle = 225;
                continue;
            }
        }
        NSColor *c = AKColorFromString(p);
        if (c) [colors addObject:c];
    }
    if (colors.count >= 2) {
        s.hasGradient = YES;
        s.gradientIsRadial = radial;
        s.gradientAngle = angle;
        s.gradientColors = [colors copy];
    }
}

+ (AKStyle *)ak_styleFromInlineCSS:(NSString *)css {
    AKStyle *s = [[AKStyle alloc] init];
    if (css) {
        for (NSString *decl in [css componentsSeparatedByString:@";"]) {
            [s ak_applyDeclaration:decl];
        }
    }
    return s;
}

- (void)ak_applyDeclaration:(NSString *)decl {
    NSUInteger colon = [decl rangeOfString:@":"].location;
    if (colon == NSNotFound) return;
    NSString *prop = AKTrim([decl substringToIndex:colon]).lowercaseString;
    NSString *value = AKTrim([decl substringFromIndex:colon + 1]);
    if (prop.length == 0) return;

    CGFloat len = 0;
    if ([prop isEqualToString:@"width"]) {
        if (AKLength(value, &len)) { _hasWidth = YES; _width = len; }
    } else if ([prop isEqualToString:@"height"]) {
        if (AKLength(value, &len)) { _hasHeight = YES; _height = len; }
    } else if ([prop isEqualToString:@"min-width"]) {
        if (AKLength(value, &len) && len > 0) { _hasMinWidth = YES; _minWidth = len; }
    } else if ([prop isEqualToString:@"min-height"]) {
        if (AKLength(value, &len) && len > 0) { _hasMinHeight = YES; _minHeight = len; }
    } else if ([prop isEqualToString:@"display"]) {
        if ([value isEqualToString:@"flex"]) _isFlex = YES;
    } else if ([prop isEqualToString:@"flex-direction"]) {
        if ([value hasPrefix:@"column"]) _flexDirectionColumn = YES;
    } else if ([prop isEqualToString:@"justify-content"]) {
        if ([value isEqualToString:@"center"]) { _justifyContent = AKJustifyCenter; _hasJustifyContent = YES; }
        else if ([value isEqualToString:@"flex-end"]) { _justifyContent = AKJustifyFlexEnd; _hasJustifyContent = YES; }
        else if ([value isEqualToString:@"space-between"]) { _justifyContent = AKJustifySpaceBetween; _hasJustifyContent = YES; }
        else if ([value isEqualToString:@"flex-start"]) { _justifyContent = AKJustifyFlexStart; _hasJustifyContent = YES; }
    } else if ([prop isEqualToString:@"align-items"]) {
        if ([value isEqualToString:@"center"]) { _alignItems = AKAlignCenter; _hasAlignItems = YES; }
        else if ([value isEqualToString:@"flex-end"]) { _alignItems = AKAlignFlexEnd; _hasAlignItems = YES; }
        else if ([value isEqualToString:@"flex-start"]) { _alignItems = AKAlignFlexStart; _hasAlignItems = YES; }
    } else if ([prop isEqualToString:@"gap"]) {
        // "gap: 8px" or "gap: 8px 16px" — take the first length.
        NSString *first = AKTrim([[value componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]
                                  firstObject] ?: @"");
        if (AKLength(first, &len) && len > 0) _gap = len;
    } else if ([prop isEqualToString:@"margin"]) {
        AKShorthand(value, &_marginTop, &_marginRight, &_marginBottom, &_marginLeft);
    } else if ([prop isEqualToString:@"margin-top"]) {
        if (AKLength(value, &len)) _marginTop = len;
    } else if ([prop isEqualToString:@"margin-right"]) {
        if (AKLength(value, &len)) _marginRight = len;
    } else if ([prop isEqualToString:@"margin-bottom"]) {
        if (AKLength(value, &len)) _marginBottom = len;
    } else if ([prop isEqualToString:@"margin-left"]) {
        if (AKLength(value, &len)) _marginLeft = len;
    } else if ([prop isEqualToString:@"padding"]) {
        AKShorthand(value, &_paddingTop, &_paddingRight, &_paddingBottom, &_paddingLeft);
    } else if ([prop isEqualToString:@"padding-top"]) {
        if (AKLength(value, &len)) _paddingTop = len;
    } else if ([prop isEqualToString:@"padding-right"]) {
        if (AKLength(value, &len)) _paddingRight = len;
    } else if ([prop isEqualToString:@"padding-bottom"]) {
        if (AKLength(value, &len)) _paddingBottom = len;
    } else if ([prop isEqualToString:@"padding-left"]) {
        if (AKLength(value, &len)) _paddingLeft = len;
    } else if ([prop isEqualToString:@"color"] || [prop isEqualToString:@"text-color"]) {
        NSColor *c = AKColorFromString(value);
        if (c) _textColor = c;
    } else if ([prop isEqualToString:@"background"] || [prop isEqualToString:@"background-color"]) {
        if ([value rangeOfString:@"-gradient("].location != NSNotFound) {
            [AKStyle ak_parseGradient:value into:self];
        } else {
            NSColor *c = AKColorFromString(value);
            if (c) _backgroundColor = c;
        }
    } else if ([prop isEqualToString:@"background-image"]) {
        [AKStyle ak_parseGradient:value into:self];
    } else if ([prop isEqualToString:@"border-radius"]) {
        if (AKLength(value, &len) && len > 0) _borderRadius = len;
    } else if ([prop isEqualToString:@"border"]) {
        // e.g. "1px solid #cccccc"
        NSArray<NSString *> *toks = [value componentsSeparatedByString:@" "];
        for (NSString *raw in toks) {
            NSString *t = AKTrim(raw);
            if (t.length == 0) continue;
            if (AKLength(t, &len)) { _borderWidth = len; }
            else {
                NSColor *c = AKColorFromString(t);
                if (c) _borderColor = c;
            }
        }
        if (_borderWidth > 0 && !_borderColor) _borderColor = [NSColor colorWithWhite:0.5 alpha:1.0];
    } else if ([prop isEqualToString:@"border-width"]) {
        if (AKLength(value, &len)) { _borderWidth = len; if (!_borderColor) _borderColor = [NSColor colorWithWhite:0.5 alpha:1.0]; }
    } else if ([prop isEqualToString:@"border-color"]) {
        NSColor *c = AKColorFromString(value);
        if (c) _borderColor = c;
    } else if ([prop isEqualToString:@"font-size"]) {
        if (AKLength(value, &len) && len > 0) { _fontSize = len; _hasFontSize = YES; }
    } else if ([prop isEqualToString:@"font-style"]) {
        if ([value hasPrefix:@"italic"] || [value hasPrefix:@"oblique"]) _italic = YES;
    } else if ([prop isEqualToString:@"font-family"]) {
        _fontFamily = AKTrim([value stringByReplacingOccurrencesOfString:@"\"" withString:@""]);
    } else if ([prop isEqualToString:@"font-weight"]) {
        if ([value isEqualToString:@"bold"] || [value isEqualToString:@"bolder"] ||
            [value hasPrefix:@"6"] || [value hasPrefix:@"7"] || [value hasPrefix:@"8"] || [value hasPrefix:@"9"]) {
            _bold = YES;
        }
    } else if ([prop isEqualToString:@"text-align"]) {
        if ([value isEqualToString:@"center"]) _textAlign = NSTextAlignmentCenter;
        else if ([value isEqualToString:@"right"]) _textAlign = NSTextAlignmentRight;
        else _textAlign = NSTextAlignmentLeft;
    } else if ([prop isEqualToString:@"position"]) {
        _positionAbsolute = [value isEqualToString:@"absolute"];
    } else if ([prop isEqualToString:@"top"]) {
        if (AKLength(value, &len)) { _hasTop = YES; _top = len; }
    } else if ([prop isEqualToString:@"left"]) {
        if (AKLength(value, &len)) { _hasLeft = YES; _left = len; }
    }
}

- (id)copyWithZone:(NSZone *)zone {
    AKStyle *s = [[[self class] allocWithZone:zone] init];
    [s ak_mergeFrom:self];
    return s;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<AKStyle %@>",
            [super description]];
}

@end

#pragma mark - AKStylesheet

@interface AKRule : NSObject
@property (nonatomic, copy) NSString *selector;
@property (nonatomic, strong) AKStyle *style;
@end

@implementation AKRule
@end

@implementation AKStylesheet {
    NSMutableArray<AKRule *> *_rules;
}

- (instancetype)initWithCSS:(NSString *)css {
    self = [super init];
    if (self) {
        _rules = [NSMutableArray array];
        NSMutableString *cleaned = [NSMutableString string];
        NSUInteger i = 0;
        while (i < css.length) {
            NSRange c = [css rangeOfString:@"/*" options:0 range:NSMakeRange(i, css.length - i)];
            if (c.location == NSNotFound) {
                [cleaned appendString:[css substringFromIndex:i]];
                break;
            }
            [cleaned appendString:[css substringWithRange:NSMakeRange(i, c.location - i)]];
            NSRange e = [css rangeOfString:@"*/" options:0 range:NSMakeRange(c.location + 2, css.length - c.location - 2)];
            if (e.location == NSNotFound) break;
            i = e.location + 2;
        }

        NSUInteger pos = 0;
        while (pos < cleaned.length) {
            NSRange open = [cleaned rangeOfString:@"{" options:0 range:NSMakeRange(pos, cleaned.length - pos)];
            if (open.location == NSNotFound) break;
            NSRange close = [cleaned rangeOfString:@"}" options:0 range:NSMakeRange(open.location + 1, cleaned.length - open.location - 1)];
            if (close.location == NSNotFound) break;

            NSString *selector = AKTrim([cleaned substringWithRange:NSMakeRange(pos, open.location - pos)]);
            NSString *body = [cleaned substringWithRange:NSMakeRange(open.location + 1, close.location - open.location - 1)];
            pos = close.location + 1;

            if (selector.length == 0) continue;
            AKRule *rule = [[AKRule alloc] init];
            rule.selector = selector.lowercaseString;
            rule.style = [AKStyle ak_styleFromInlineCSS:body];
            [_rules addObject:rule];
        }
    }
    return self;
}

/// Does one selector part ("div", ".nav", "#main") match the element?
- (BOOL)ak_part:(NSString *)part matchesTag:(NSString *)tag id:(NSString *)eid classes:(NSArray<NSString *> *)classes {
    if ([part hasPrefix:@"#"]) {
        return eid.length > 0 && [[part substringFromIndex:1] isEqualToString:eid.lowercaseString];
    }
    if ([part hasPrefix:@"."]) {
        NSString *cls = [part substringFromIndex:1];
        for (NSString *c in classes) {
            if ([c.lowercaseString isEqualToString:cls]) return YES;
        }
        return NO;
    }
    return tag.length > 0 && [part isEqualToString:tag];
}

- (BOOL)ak_rule:(AKRule *)rule matchesTag:(NSString *)tag
              id:(NSString *)eid
         classes:(NSArray<NSString *> *)classes
       ancestors:(NSArray<NSString *> *)ancestorTokens {
    NSArray<NSString *> *parts = [[rule.selector componentsSeparatedByString:@" "]
                                  filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != ''"]];
    if (parts.count == 0) return NO;

    // The last part must match the element itself…
    if (![self ak_part:parts.lastObject matchesTag:tag id:eid classes:classes]) return NO;
    if (parts.count == 1) return YES;

    // …and every earlier part must match an ancestor, in document order.
    NSArray<NSString *> *needed = [parts subarrayWithRange:NSMakeRange(0, parts.count - 1)];
    NSUInteger i = 0;
    for (NSString *token in ancestorTokens) {
        if (i >= needed.count) break;
        if ([token isEqualToString:needed[i]]) i++;
    }
    return i == needed.count;
}

- (nullable AKStyle *)ak_styleForTag:(NSString *)tag
                                 id:(NSString *)eid
                            classes:(NSArray<NSString *> *)classes
                     ancestorTokens:(NSArray<NSString *> *)ancestorTokens {
    if (_rules.count == 0) return nil;
    AKStyle *result = [[AKStyle alloc] init];
    BOOL matched = NO;
    for (AKRule *rule in _rules) {
        if ([self ak_rule:rule matchesTag:tag id:eid classes:classes ancestors:ancestorTokens]) {
            [result ak_mergeFrom:rule.style];
            matched = YES;
        }
    }
    return matched ? result : nil;
}

- (nullable AKStyle *)ak_styleForTag:(NSString *)tag
                                 id:(NSString *)eid
                            classes:(NSArray<NSString *> *)classes {
    return [self ak_styleForTag:tag id:eid classes:classes ancestorTokens:nil];
}

@end
