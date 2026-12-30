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
        NSString *hex = [s substringFromIndex:1];
        NSUInteger len = hex.length;
        if (len != 3 && len != 4 && len != 6 && len != 8) return nil;
        // Expand shorthand nibbles (#abc -> #aabbcc, #abcd -> #aabbccdd).
        BOOL shorthand = (len == 3 || len == 4);
        NSCharacterSet *hexDigits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
        NSMutableString *norm = [NSMutableString string];
        for (NSUInteger i = 0; i < len; i++) {
            unichar ch = [hex characterAtIndex:i];
            if (![hexDigits characterIsMember:ch]) return nil;
            if (shorthand) [norm appendFormat:@"%c%c", ch, ch];
            else [norm appendFormat:@"%c", ch];
        }
        unsigned int v = 0;
        NSScanner *hsc = [NSScanner scannerWithString:norm];
        if (![hsc scanHexInt:&v]) return nil;
        double alpha = 1.0;
        if (len == 4 || len == 8) { alpha = (v & 0xFF) / 255.0; v >>= 8; }
        return [NSColor colorWithSRGBRed:((v >> 16) & 0xFF) / 255.0
                                  green:((v >> 8) & 0xFF) / 255.0
                                   blue:(v & 0xFF) / 255.0
                                  alpha:alpha];
    }

    if ([s hasPrefix:@"rgb"]) {
        // rgb(255, 0, 0) / rgba(255, 0, 0, 0.5) / rgb(100%, 0%, 50%)
        NSRange open = [s rangeOfString:@"("];
        NSRange close = [s rangeOfString:@")" options:NSBackwardsSearch];
        if (open.location == NSNotFound || close.location <= open.location) return nil;
        NSString *inner = [s substringWithRange:NSMakeRange(open.location + 1,
                                                            close.location - open.location - 1)];
        NSMutableArray<NSNumber *> *nums = [NSMutableArray array];
        for (NSString *raw in [inner componentsSeparatedByCharactersInSet:
                               [NSCharacterSet characterSetWithCharactersInString:@",/ \t"]]) {
            NSString *t = AKTrim(raw);
            if (t.length == 0) continue;
            BOOL pct = [t hasSuffix:@"%"];
            NSScanner *sc = [NSScanner scannerWithString:t];
            double v = 0;
            if (![sc scanDouble:&v]) continue;
            [nums addObject:@(pct ? v * 2.55 : v)];
        }
        if (nums.count < 3) return nil;
        double r = MIN(255.0, MAX(0.0, nums[0].doubleValue));
        double g = MIN(255.0, MAX(0.0, nums[1].doubleValue));
        double b = MIN(255.0, MAX(0.0, nums[2].doubleValue));
        double a = nums.count >= 4 ? MIN(1.0, MAX(0.0, nums[3].doubleValue)) : 1.0;
        return [NSColor colorWithSRGBRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:a];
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
        self.fontSize = 13.0;
        self.textAlign = NSTextAlignmentLeft;
    }
    return self;
}

- (void)ak_mergeFrom:(AKStyle *)o {
    if (!o) return;
    if (o.backgroundColor) self.backgroundColor = o.backgroundColor;
    if (o.borderColor) self.borderColor = o.borderColor;
    if (o.borderWidth > 0) self.borderWidth = o.borderWidth;
    if (o.borderRadius > 0) self.borderRadius = o.borderRadius;
    if (o.hasGradient) {
        self.hasGradient = YES;
        self.gradientIsRadial = o.gradientIsRadial;
        self.gradientAngle = o.gradientAngle;
        self.gradientColors = o.gradientColors;
    }
    if (o.backgroundImageSrc) self.backgroundImageSrc = o.backgroundImageSrc;
    if (o.textColor) self.textColor = o.textColor;
    if (o.hasFontSize) { self.fontSize = o.fontSize; self.hasFontSize = YES; }
    if (o.fontFamily) self.fontFamily = o.fontFamily;
    if (o.bold) self.bold = YES;
    if (o.italic) self.italic = YES;
    if (o.hasTextAlign) { self.textAlign = o.textAlign; self.hasTextAlign = YES; }
    if (o.hasWidth) { self.hasWidth = YES; self.width = o.width; }
    if (o.hasHeight) { self.hasHeight = YES; self.height = o.height; }
    if (o.hasMinWidth) { self.hasMinWidth = YES; self.minWidth = o.minWidth; }
    if (o.hasMinHeight) { self.hasMinHeight = YES; self.minHeight = o.minHeight; }
    if (o.hasMaxWidth) { self.hasMaxWidth = YES; self.maxWidth = o.maxWidth; }
    if (o.overflowScrollY) self.overflowScrollY = YES;
    if (o.displayNone) self.displayNone = YES;
    if (o.textDecorationUnderline) self.textDecorationUnderline = YES;
    if (o.cursorPointer) self.cursorPointer = YES;
    if (o.whiteSpaceNowrap) self.whiteSpaceNowrap = YES;
    if (o.monospace) self.monospace = YES;
    if (o.isFlex) self.isFlex = YES;
    if (o.flexDirectionColumn) self.flexDirectionColumn = YES;
    if (o.flexWrap) self.flexWrap = YES;
    if (o.hasJustifyContent) { self.hasJustifyContent = YES; self.justifyContent = o.justifyContent; }
    if (o.hasAlignItems) { self.hasAlignItems = YES; self.alignItems = o.alignItems; }
    if (o.gap > 0) self.gap = o.gap;
    // Copy only values that were actually set — an inline-style object with
    // no padding/margin declarations must not zero out stylesheet values.
    if (o.paddingTop > 0) self.paddingTop = o.paddingTop;
    if (o.paddingRight > 0) self.paddingRight = o.paddingRight;
    if (o.paddingBottom > 0) self.paddingBottom = o.paddingBottom;
    if (o.paddingLeft > 0) self.paddingLeft = o.paddingLeft;
    if (o.marginTop > 0) self.marginTop = o.marginTop;
    if (o.marginRight > 0) self.marginRight = o.marginRight;
    if (o.marginBottom > 0) self.marginBottom = o.marginBottom;
    if (o.marginLeft > 0) self.marginLeft = o.marginLeft;
    if (o.positionAbsolute) self.positionAbsolute = YES;
    if (o.hasTop) { self.hasTop = YES; self.top = o.top; }
    if (o.hasLeft) { self.hasLeft = YES; self.left = o.left; }
}

- (NSFont *)ak_font {
    NSFont *font;
    if (self.fontFamily) {
        font = [NSFont fontWithName:self.fontFamily size:self.fontSize];
    }
    if (self.monospace && !font) {
        font = [NSFont fontWithName:@"Menlo" size:self.fontSize]
             ?: [NSFont userFixedPitchFontOfSize:self.fontSize];
    }
    if (!font) {
        font = self.bold ? [NSFont boldSystemFontOfSize:self.fontSize]
                        : [NSFont systemFontOfSize:self.fontSize];
    }
    NSFontTraitMask traits = 0;
    if (self.bold) traits |= NSFontBoldTrait;
    if (self.italic) traits |= NSFontItalicTrait;
    if (traits) {
        NSFont *styled = [[NSFontManager sharedFontManager] convertFont:font toHaveTrait:traits];
        if (styled) font = styled;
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
    // Split on commas at parenthesis depth 0 so rgb()/rgba() color stops
    // aren't broken into pieces.
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSUInteger start = 0, depth = 0;
    for (NSUInteger i = 0; i < inner.length; i++) {
        unichar ch = [inner characterAtIndex:i];
        if (ch == '(') depth++;
        else if (ch == ')' && depth > 0) depth--;
        else if (ch == ',' && depth == 0) {
            [parts addObject:[inner substringWithRange:NSMakeRange(start, i - start)]];
            start = i + 1;
        }
    }
    [parts addObject:[inner substringFromIndex:start]];
    for (NSString *raw in parts) {
        NSString *p = AKTrim(raw);
        if (p.length == 0) continue;
        if (first) {
            first = NO;
            if ([p hasSuffix:@"deg"]) { angle = [p doubleValue]; continue; }
            if ([p hasPrefix:@"to "]) {
                // CSS "to <direction>" → gradient angle.
                NSDictionary *dirs = @{ @"top": @0, @"top right": @45, @"right": @90,
                                       @"bottom right": @135, @"bottom": @180,
                                       @"bottom left": @225, @"left": @270, @"top left": @315 };
                NSNumber *a = dirs[AKTrim([p substringFromIndex:3])];
                if (a) angle = a.doubleValue;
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
    AKStyle *s = [AKStyle new];
    if (css) {
        for (NSString *decl in [css componentsSeparatedByString:@";"]) {
            [s ak_applyDeclaration:decl];
        }
    }
    return s;
}

typedef void (^AKDeclHandler)(AKStyle *s, NSString *value, CGFloat len, BOOL hasLen);

// CSS property → handler. Each handler receives the raw value plus the
// parsed first length (hasLen == NO when the value is not a length).
static NSDictionary<NSString *, AKDeclHandler> *AKHandlers(void) {
    static NSDictionary *handlers = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        AKDeclHandler textColor = ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
            NSColor *c = AKColorFromString(v);
            if (c) s.textColor = c;
        };
        // url(...) → the source, quoted or bare.
        NSString *(^ak_url)(NSString *) = ^(NSString *v) {
            NSRange open = [v rangeOfString:@"url("];
            if (open.location == NSNotFound) return (NSString *)nil;
            NSString *rest = AKTrim([v substringFromIndex:open.location + open.length]);
            NSRange close = [rest rangeOfString:@")"];
            if (close.location != NSNotFound) rest = [rest substringToIndex:close.location];
            rest = AKTrim(rest);
            if (rest.length >= 2 && (([rest hasPrefix:@"\""] && [rest hasSuffix:@"\""]) ||
                                    ([rest hasPrefix:@"'"] && [rest hasSuffix:@"'"]))) {
                rest = [rest substringWithRange:NSMakeRange(1, rest.length - 2)];
            }
            return rest.length > 0 ? rest : (NSString *)nil;
        };
        AKDeclHandler background = ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
            if ([v rangeOfString:@"-gradient("].location != NSNotFound) {
                [AKStyle ak_parseGradient:v into:s];
            } else {
                NSString *src = ak_url(v);
                if (src) s.backgroundImageSrc = src;
                else {
                    NSColor *c = AKColorFromString(v);
                    if (c) s.backgroundColor = c;
                }
            }
        };
        AKDeclHandler border = ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
            // e.g. "1px solid #cccccc"
            for (NSString *raw in [v componentsSeparatedByString:@" "]) {
                NSString *t = AKTrim(raw);
                if (t.length == 0) continue;
                CGFloat b = 0;
                if (AKLength(t, &b)) s.borderWidth = b;
                else { NSColor *c = AKColorFromString(t); if (c) s.borderColor = c; }
            }
            if (s.borderWidth > 0 && !s.borderColor) s.borderColor = [NSColor colorWithWhite:0.5 alpha:1.0];
        };

        handlers = @{
            @"width":          ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) { s.hasWidth = YES; s.width = len; } },
            @"height":         ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) { s.hasHeight = YES; s.height = len; } },
            @"min-width":      ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen && len > 0) { s.hasMinWidth = YES; s.minWidth = len; } },
            @"min-height":     ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen && len > 0) { s.hasMinHeight = YES; s.minHeight = len; } },
            @"max-width":      ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen && len > 0) { s.hasMaxWidth = YES; s.maxWidth = len; } },
            @"display":        ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                if ([v isEqualToString:@"flex"]) s.isFlex = YES;
                else if ([v isEqualToString:@"none"]) s.displayNone = YES;
            },
            // "scroll" and "auto" both give a vertical scroller (we can't
            // cheaply detect overflow for auto); "hidden" is ignored.
            @"overflow":       ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                if ([v containsString:@"scroll"] || [v containsString:@"auto"]) s.overflowScrollY = YES;
            },
            @"overflow-y":     ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                if ([v containsString:@"scroll"] || [v containsString:@"auto"]) s.overflowScrollY = YES;
            },
            @"text-decoration":^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if ([v containsString:@"underline"]) s.textDecorationUnderline = YES; },
            @"cursor":         ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if ([v containsString:@"pointer"]) s.cursorPointer = YES; },
            @"white-space":    ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if ([v containsString:@"nowrap"]) s.whiteSpaceNowrap = YES; },
            @"flex-direction": ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if ([v hasPrefix:@"column"]) s.flexDirectionColumn = YES; },
            @"flex-wrap":      ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if ([v hasPrefix:@"wrap"]) s.flexWrap = YES; },
            @"justify-content":^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                // List order matches the AKJustifyContent enum order.
                NSUInteger i = [@[@"flex-start", @"center", @"flex-end", @"space-between"] indexOfObject:v];
                if (i != NSNotFound) { s.justifyContent = (AKJustifyContent)i; s.hasJustifyContent = YES; }
            },
            @"align-items":    ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                NSUInteger i = [@[@"flex-start", @"center", @"flex-end"] indexOfObject:v];
                if (i != NSNotFound) { s.alignItems = (AKAlignItems)i; s.hasAlignItems = YES; }
            },
            @"gap":            ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                // "8px" or "8px 16px" — take the first length.
                NSString *first = AKTrim([v componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet].firstObject ?: @"");
                if (AKLength(first, &len) && len > 0) s.gap = len;
            },
            @"margin":         ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                CGFloat a = 0, b = 0, c = 0, d = 0;
                AKShorthand(v, &a, &b, &c, &d);
                s.marginTop = a; s.marginRight = b; s.marginBottom = c; s.marginLeft = d;
            },
            @"margin-top":     ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.marginTop = len; },
            @"margin-right":   ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.marginRight = len; },
            @"margin-bottom":  ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.marginBottom = len; },
            @"margin-left":    ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.marginLeft = len; },
            @"padding":        ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                CGFloat a = 0, b = 0, c = 0, d = 0;
                AKShorthand(v, &a, &b, &c, &d);
                s.paddingTop = a; s.paddingRight = b; s.paddingBottom = c; s.paddingLeft = d;
            },
            @"padding-top":    ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.paddingTop = len; },
            @"padding-right":  ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.paddingRight = len; },
            @"padding-bottom": ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.paddingBottom = len; },
            @"padding-left":   ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) s.paddingLeft = len; },
            @"color":          textColor,
            @"text-color":     textColor,
            @"background":     background,
            @"background-color": background,
            @"background-image": ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                // `background-image: none` clears an image inherited from an
                // earlier sheet (empty src = "explicitly no image").
                if ([v.lowercaseString isEqualToString:@"none"]) { s.backgroundImageSrc = @""; return; }
                NSString *src = ak_url(v);
                if (src) s.backgroundImageSrc = src;
                else [AKStyle ak_parseGradient:v into:s];
            },
            @"border-radius":  ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen && len > 0) s.borderRadius = len; },
            @"border":         border,
            @"border-width":   ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                if (hasLen) { s.borderWidth = len; if (!s.borderColor) s.borderColor = [NSColor colorWithWhite:0.5 alpha:1.0]; }
            },
            @"border-color":   ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                NSColor *c = AKColorFromString(v);
                if (c) s.borderColor = c;
            },
            @"font-size":      ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen && len > 0) { s.fontSize = len; s.hasFontSize = YES; } },
            @"font-style":     ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if ([v hasPrefix:@"italic"] || [v hasPrefix:@"oblique"]) s.italic = YES; },
            @"font-family":    ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { s.fontFamily = AKTrim([v stringByReplacingOccurrencesOfString:@"\"" withString:@""]); },
            @"font-weight":    ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                // "bold", "bolder", or a numeric weight >= 600.
                if (v.length > 0 && ([v hasPrefix:@"bold"] || ([v characterAtIndex:0] >= '6' && [v characterAtIndex:0] <= '9'))) s.bold = YES;
            },
            @"text-align":     ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) {
                NSDictionary *aligns = @{ @"center": @(NSTextAlignmentCenter), @"right": @(NSTextAlignmentRight) };
                NSNumber *a = aligns[v];
                s.textAlign = a ? (NSTextAlignment)a.integerValue : NSTextAlignmentLeft;
                s.hasTextAlign = YES;
            },
            @"position":       ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { s.positionAbsolute = [v isEqualToString:@"absolute"]; },
            @"top":            ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) { s.hasTop = YES; s.top = len; } },
            @"left":           ^(AKStyle *s, NSString *v, CGFloat len, BOOL hasLen) { if (hasLen) { s.hasLeft = YES; s.left = len; } },
        };
    });
    return handlers;
}

- (void)ak_applyDeclaration:(NSString *)decl {
    NSRange colon = [decl rangeOfString:@":"];
    if (colon.location == NSNotFound) return;
    NSString *prop = AKTrim([decl substringToIndex:colon.location]).lowercaseString;
    NSString *value = AKTrim([decl substringFromIndex:colon.location + 1]);
    if (prop.length == 0) return;

    CGFloat len = 0;
    BOOL hasLen = AKLength(value, &len);
    AKDeclHandler handler = AKHandlers()[prop];
    if (handler) handler(self, value, len, hasLen);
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
            // Selector lists: ".btn-primary, .btn-ghost { … }" — one rule
            // per comma-separated part (stream order preserved, so later
            // parts still win over earlier ones).
            for (NSString *rawSel in [selector componentsSeparatedByString:@","]) {
                NSString *sel = AKTrim(rawSel);
                if (sel.length == 0) continue;
                AKRule *rule = [AKRule new];
                rule.selector = sel.lowercaseString;
                rule.style = [AKStyle ak_styleFromInlineCSS:body];
                [_rules addObject:rule];
            }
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
    AKStyle *result = [AKStyle new];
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

#pragma mark - AKStyleRegistry

@interface AKStyleRegistry ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *sheets;
@property (nonatomic, strong) NSMutableArray<NSString *> *order;            // before page CSS
@property (nonatomic, strong) NSMutableArray<NSString *> *overridingOrder;  // after page CSS
@end

@implementation AKStyleRegistry

+ (instancetype)sharedRegistry {
    static AKStyleRegistry *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [AKStyleRegistry new]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _sheets = [NSMutableDictionary dictionary];
        _order = [NSMutableArray array];
        _overridingOrder = [NSMutableArray array];
    }
    return self;
}

- (void)registerCSS:(NSString *)css named:(NSString *)name {
    [self registerCSS:css named:name overridingPageCSS:NO];
}

- (void)registerCSS:(NSString *)css named:(NSString *)name overridingPageCSS:(BOOL)overriding {
    @synchronized (self) {
        // Re-registering moves the sheet between tiers.
        [self.order removeObject:name];
        [self.overridingOrder removeObject:name];
        NSMutableArray *tier = overriding ? self.overridingOrder : self.order;
        [tier addObject:name];
        self.sheets[name] = css ?: @"";
    }
}

- (nullable NSString *)cssNamed:(NSString *)name {
    @synchronized (self) { return self.sheets[name]; }
}

- (void)removeSheetNamed:(NSString *)name {
    @synchronized (self) {
        [self.sheets removeObjectForKey:name];
        [self.order removeObject:name];
        [self.overridingOrder removeObject:name];
    }
}

- (NSArray<NSString *> *)sheetNames {
    @synchronized (self) { return [self.order copy]; }
}

- (NSArray<NSString *> *)overridingSheetNames {
    @synchronized (self) { return [self.overridingOrder copy]; }
}

@end
