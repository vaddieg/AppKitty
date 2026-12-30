#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// A parsed subset of CSS declarations applicable to an NSView.
/// justify-content values supported by the flex layout.
typedef NS_ENUM(NSInteger, AKJustifyContent) {
    AKJustifyFlexStart = 0,
    AKJustifyCenter,
    AKJustifyFlexEnd,
    AKJustifySpaceBetween,
};

/// align-items values supported by the flex layout (stretch is the implicit
/// default for items that would otherwise fill the cross axis).
typedef NS_ENUM(NSInteger, AKAlignItems) {
    AKAlignFlexStart = 0,
    AKAlignCenter,
    AKAlignFlexEnd,
};

@interface AKStyle : NSObject <NSCopying>

// Box
@property (nonatomic, strong, nullable) NSColor *backgroundColor;
@property (nonatomic, strong, nullable) NSColor *borderColor;
@property (nonatomic, assign) CGFloat borderWidth;
@property (nonatomic, assign) CGFloat borderRadius;

// Gradient background (background: linear-gradient(...) / radial-gradient(...))
// background-image: url(...) — a file name (bundle resource, absolute or
// relative path) resolved by the parser; NSImage loads PNG/PDF/SVG/….
@property (nonatomic, copy, nullable) NSString *backgroundImageSrc;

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
@property (nonatomic, assign) BOOL hasTextAlign;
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
@property (nonatomic, assign) BOOL hasMaxWidth;
@property (nonatomic, assign) CGFloat maxWidth;

// Misc display
@property (nonatomic, assign) BOOL overflowScrollY;      // overflow(-y): scroll|auto — the page scrolls vertically
@property (nonatomic, assign) BOOL displayNone;          // display: none — element and subtree are skipped
@property (nonatomic, assign) BOOL textDecorationUnderline; // text-decoration: underline
@property (nonatomic, assign) BOOL cursorPointer;        // cursor: pointer — pointing hand on hover
@property (nonatomic, assign) BOOL whiteSpaceNowrap;     // white-space: nowrap — single line, natural width
@property (nonatomic, assign) BOOL monospace;            // <pre>/<code> — monospaced face

// Padding / margins
@property (nonatomic, assign) CGFloat paddingTop;
@property (nonatomic, assign) CGFloat paddingRight;
@property (nonatomic, assign) CGFloat paddingBottom;
@property (nonatomic, assign) CGFloat paddingLeft;
@property (nonatomic, assign) CGFloat marginTop;
@property (nonatomic, assign) CGFloat marginRight;
@property (nonatomic, assign) CGFloat marginBottom;
@property (nonatomic, assign) CGFloat marginLeft;

// Flexbox (display: flex)
@property (nonatomic, assign) BOOL isFlex;
@property (nonatomic, assign) BOOL flexDirectionColumn;  // NO = row (CSS default)
@property (nonatomic, assign) BOOL flexWrap;             // flex-wrap: wrap — multi-line rows
@property (nonatomic, assign) BOOL hasJustifyContent;
@property (nonatomic, assign) AKJustifyContent justifyContent;
@property (nonatomic, assign) BOOL hasAlignItems;
@property (nonatomic, assign) AKAlignItems alignItems;
@property (nonatomic, assign) CGFloat gap;  // spacing between flex items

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

/// App-wide stylesheet registry. Sheets registered here are applied to every
/// page parsed afterwards — and to pages already built on the next
/// -ak_restyleRoot:/ak_relayout. Re-registering a name replaces that sheet
/// (runtime theme swap).
///
/// Two tiers:
///  - default: applied BEFORE the page's own <link>/<style> rules, so the
///    page wins at equal specificity (theme defaults, app tweaks);
///  - overridingPageCSS: applied AFTER the page rules, so it wins over the
///    page (theme swaps like Light mode — the page's own palette is the
///    fallback when no override sheet is registered).
@interface AKStyleRegistry : NSObject

+ (instancetype)sharedRegistry;

/// Register (or replace, by |name|) a stylesheet from CSS text. Applies
/// before the page's own CSS.
- (void)registerCSS:(NSString *)css named:(NSString *)name;

/// Same, but the sheet applies AFTER the page's own CSS (wins over it).
- (void)registerCSS:(NSString *)css named:(NSString *)name overridingPageCSS:(BOOL)overriding;

/// The CSS registered under |name|, or nil.
- (nullable NSString *)cssNamed:(NSString *)name;

/// Drop the sheet registered under |name|.
- (void)removeSheetNamed:(NSString *)name;

/// Registered sheet names, in registration order, per tier.
@property (nonatomic, readonly) NSArray<NSString *> *sheetNames;            // before page CSS
@property (nonatomic, readonly) NSArray<NSString *> *overridingSheetNames;  // after page CSS

@end

NS_ASSUME_NONNULL_END
