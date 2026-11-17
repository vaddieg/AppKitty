#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// A parsed subset of CSS declarations applicable to an NSView.
@interface AKStyle : NSObject <NSCopying>

// Box
@property (nonatomic, strong, nullable) NSColor *backgroundColor;
@property (nonatomic, strong, nullable) NSColor *borderColor;
@property (nonatomic, assign) CGFloat borderWidth;
@property (nonatomic, assign) CGFloat borderRadius;

// Gradient background (background: linear-gradient(...) / radial-gradient(...))
@property (nonatomic, assign) BOOL hasGradient;
@property (nonatomic, assign) BOOL gradientIsRadial;
@property (nonatomic, assign) CGFloat gradientAngle;  // CSS degrees, 0 = to top
@property (nonatomic, strong, nullable) NSArray<NSColor *> *gradientColors;

// Text
@property (nonatomic, strong, nullable) NSColor *textColor;
@property (nonatomic, assign) CGFloat fontSize;
@property (nonatomic, copy, nullable) NSString *fontFamily;
@property (nonatomic, assign) BOOL bold;
@property (nonatomic, assign) BOOL italic;
@property (nonatomic, assign) BOOL hasFontSize;
@property (nonatomic, assign) NSTextAlignment textAlign;

// Size
@property (nonatomic, assign) BOOL hasWidth;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, assign) BOOL hasHeight;
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, assign) BOOL hasMinWidth;
@property (nonatomic, assign) CGFloat minWidth;
@property (nonatomic, assign) BOOL hasMinHeight;
@property (nonatomic, assign) CGFloat minHeight;

// Padding / margins
@property (nonatomic, assign) CGFloat paddingTop;
@property (nonatomic, assign) CGFloat paddingRight;
@property (nonatomic, assign) CGFloat paddingBottom;
@property (nonatomic, assign) CGFloat paddingLeft;
@property (nonatomic, assign) CGFloat marginTop;
@property (nonatomic, assign) CGFloat marginRight;
@property (nonatomic, assign) CGFloat marginBottom;
@property (nonatomic, assign) CGFloat marginLeft;

// Positioning
@property (nonatomic, assign) BOOL positionAbsolute;
@property (nonatomic, assign) BOOL hasTop;
@property (nonatomic, assign) CGFloat top;
@property (nonatomic, assign) BOOL hasLeft;
@property (nonatomic, assign) CGFloat left;

/// Merge non-nil / set values of |other| on top of this style.
- (void)ak_mergeFrom:(AKStyle *)other;

/// The resolved NSFont for this style.
- (NSFont *)ak_font;

/// Parse an inline "prop: value; prop: value" string into a new AKStyle.
+ (AKStyle *)ak_styleFromInlineCSS:(nullable NSString *)css;

@end

/// Parsed <style> block: selector rules ("tag", ".class", "#id").
@interface AKStylesheet : NSObject
- (instancetype)initWithCSS:(NSString *)css;
- (nullable AKStyle *)ak_styleForTag:(nullable NSString *)tag
                                 id:(nullable NSString *)eid
                            classes:(NSArray<NSString *> *)classes;

/// Same, plus descendant-selector matching (".nav button", ".footer label").
/// |ancestorTokens| lists, from outermost to nearest, one "tag" token and
/// one ".class" token per ancestor element.
- (nullable AKStyle *)ak_styleForTag:(nullable NSString *)tag
                                 id:(nullable NSString *)eid
                            classes:(NSArray<NSString *> *)classes
                     ancestorTokens:(nullable NSArray<NSString *> *)ancestorTokens;
@end

NS_ASSUME_NONNULL_END
