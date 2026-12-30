#import "AKParser.h"
#import "AKStyle.h"
#import "AKTable.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static NSString * const kAKStyleKey = @"ak.style";
// The AKElementByIdKey definition lives in NSViewController+AppKitty.m
// (the category owns the associated object; see AKParser.h for the extern).

FOUNDATION_EXPORT NSString * const AKErrorDomain;
typedef NS_ENUM(NSInteger, AKError) {
    AKParseError = 1,
};

NSString * const AKErrorDomain = @"AppKitty";

#pragma mark - Flipped container view (top-left origin layout)

@interface AKFlippedView : NSView
@end

@implementation AKFlippedView
- (BOOL)isFlipped { return YES; }

// Keep the CSS gradient background sublayer ("ak.gradient") glued to the
// view bounds as it resizes (autoresizing mask drives the frame change;
// this just syncs the layer geometry — no re-layout pass).
- (void)layout {
    [super layout];
    if (self.layer) {
        for (CALayer *sub in self.layer.sublayers) {
            if ([sub.name isEqualToString:@"ak.gradient"]) sub.frame = self.bounds;
        }
    }
}
@end

#pragma mark - Parser context (one entry per open element)

@interface AKCtx : NSObject
@property (nonatomic, strong) NSView *host;        // where child views attach
@property (nonatomic, strong) AKStyle *style;      // resolved style
@property (nonatomic, copy) NSString *tag;
@property (nonatomic, copy) NSArray<NSString *> *classes;
@property (nonatomic, strong) NSMutableString *text;
@property (nonatomic, assign) BOOL isStyleTag;
@property (nonatomic, assign) BOOL skip;           // display: none — subtree ignored
@property (nonatomic, assign) NSUInteger listCounter;  // <ol> item count
// <table> state (present on the table's ctx while it is open).
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSMutableArray<NSString *> *header;
@property (nonatomic, strong) NSMutableArray<AKStyle *> *headerStyles;
@property (nonatomic, strong) NSMutableArray<NSMutableArray<NSString *> *> *tableRows;
@property (nonatomic, strong) NSMutableArray<NSString *> *currentRow;
@property (nonatomic, assign) BOOL wantsOwnerDataSource;
@property (nonatomic, assign) BOOL wantsOwnerDelegate;
@end

@implementation AKCtx
@end

#pragma mark - Container box

/// NSBox re-insets a custom contentView by a few points on each side whenever
/// the box is resized (e.g. when the window adopts it), and the
/// autoresizing children absorb that spurious delta — the page loses pixels
/// of padding on every edge. Pin the content view exactly to the bounds.
@interface AKBox : NSBox @end
@implementation AKBox
- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    if (self.contentView) self.contentView.frame = self.bounds;
}
- (void)layout {
    [super layout];
    if (self.contentView) self.contentView.frame = self.bounds;
    // Explicit re-layout requested (see -[NSViewController(AppKitty) ak_relayout]):
    // the block re-runs the HTML layout pass for the box's current size.
    // Consumed here so ordinary window-resize layout passes never re-layout.
    // (Only ak_relayout ever installs a block under this key.)
    id block = objc_getAssociatedObject(self, AKRelayoutBlockKey);
    if (block) {
        objc_setAssociatedObject(self, AKRelayoutBlockKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (^)(void))block)();
    }
}
@end

#pragma mark - Scroll container (overflow-y: scroll)

/// The document of an overflow-scrolling page must track the viewport
/// width. A WidthSizable autoresizing mask can't do it: the mask is
/// delta-based, so adopting the scroll view (frame 0 → window size) applies
/// the whole width as a delta and doubles the document. Pin it explicitly.
@interface AKScrollContainer : NSScrollView
@property (nonatomic, assign) BOOL pinnedInitialTop;
@end
@implementation AKScrollContainer
- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [super resizeSubviewsWithOldSize:oldSize];
    NSView *doc = self.documentView;
    CGFloat w = self.contentView.frame.size.width;
    if (doc && w > 0 && ABS(doc.frame.size.width - w) > 0.5) {
        doc.frame = NSMakeRect(0, 0, w, doc.frame.size.height);
    }
    // First real size (window adoption): make the viewport show the TOP of
    // the page. The document is not flipped, and a fresh scroll view rests
    // at its (0,0) corner — which is the BOTTOM of the content.
    if (!self.pinnedInitialTop && w > 0 && doc) {
        self.pinnedInitialTop = YES;
        NSRect vis = self.contentView.bounds;
        if (doc.frame.size.height > vis.size.height) {
            NSRect top = NSMakeRect(0, doc.frame.size.height - vis.size.height,
                                    vis.size.width, vis.size.height);
            [doc scrollRectToVisible:top];
        }
    }
}
@end

#pragma mark - Hover cursor (cursor: pointer)

/// NSTrackingArea owner that pushes the pointing hand while the mouse is
/// over its view. Kept alive by an associated object on the view.
@interface AKHoverCursor : NSObject
@property (nonatomic, weak) NSView *view;
@end
@implementation AKHoverCursor
- (void)mouseEntered:(NSEvent *)event {
    [[NSCursor pointingHandCursor] push];
}
- (void)mouseExited:(NSEvent *)event {
    [[NSCursor pointingHandCursor] pop];
}
@end

#pragma mark - href fallback (<a href="..."> without data-action)

@interface AKLinkTarget : NSObject
@property (nonatomic, copy) NSString *urlString;
- (void)open:(id)sender;
@end
@implementation AKLinkTarget
- (void)open:(id)sender {
    NSURL *url = [NSURL URLWithString:self.urlString];
    if (url) [[NSWorkspace sharedWorkspace] openURL:url];
}
@end

// Flat push button with its own press feedback. Styled buttons (`bordered =
// NO` + CALayer fill) have no hosted capsule to light up when pressed, so
// the fill darkens for the duration of the press instead. Unstyled buttons
// keep the native hosted appearance (and its native feedback) untouched.
@interface AKFlatButton : NSButton
@end

@implementation AKFlatButton

- (void)ak_setPressed:(BOOL)pressed {
    AKStyle *s = (AKStyle *)objc_getAssociatedObject(self, (__bridge const void *)kAKStyleKey);
    if (!s || !s.backgroundColor || self.layer == nil) return;  // styled only
    NSColor *base = s.backgroundColor;
    NSColor *dim = [base blendedColorWithFraction:0.18 ofColor:[NSColor blackColor]];
    NSColor *fill = pressed ? (dim ?: base) : base;
    self.layer.backgroundColor = fill.CGColor;
}

- (void)mouseDown:(NSEvent *)event {
    [self ak_setPressed:YES];
    [super mouseDown:event];  // tracking loop: runs until the mouse is released
    [self ak_setPressed:NO];
}

@end

#pragma mark - AKParser

@interface AKParser () <NSXMLParserDelegate>
@property (nonatomic, strong) AKStylesheet *sheet;
@property (nonatomic, strong) NSMutableString *cssBuffer;   // registry + page CSS (sheet source)
@property (nonatomic, strong) NSMutableString *pageCSS;     // <style>/<link> CSS only
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSView *> *elementById;
@property (nonatomic, strong) NSMutableArray<AKCtx *> *stack;
@property (nonatomic, weak) id owner;
@property (nonatomic, copy) NSString *baseURLString;
@property (nonatomic, strong) NSView *rootView;
@property (nonatomic, assign) BOOL failed;
// Views whose autoresizing mask was computed during layout; applied in one
// pass once every container has reached its final size (see
// parserDidEndDocument:). The mask itself lives in an associated object.
@property (nonatomic, strong) NSMutableArray<NSView *> *pendingMaskViews;
@end

static const void *kAKPendingMaskKey = &kAKPendingMaskKey;

// Kind of button created by the parser (push/checkbox/radio). NSButtonCell
// exposes -setButtonType: but no public -buttonType getter, so record the kind
// at creation to distinguish native controls from styled push buttons.
static const void *kAKButtonKindKey = &kAKButtonKindKey;
static NSString *const kAKButtonKindPush = @"push";
static NSString *const kAKButtonKindCheckbox = @"checkbox";
static NSString *const kAKButtonKindRadio = @"radio";
static NSString *const kAKButtonKindLink = @"link";

// Marks views whose style set a property that must be cleared when a later
// restyle drops it (layer-painted button, scroll-view background).
static const void *kAKStyledButtonKey = &kAKStyledButtonKey;
static const void *kAKStyledScrollBgKey = &kAKStyledScrollBgKey;

// Per-view element metadata (see -ak_restyleRoot:): everything needed to
// re-resolve the element's style from the current stylesheet — the ancestor
// token chain, its own id/classes and its inline style attribute.
@interface AKElementMeta : NSObject
@property (nonatomic, copy, nullable) NSString *tag;
@property (nonatomic, copy, nullable) NSArray<NSString *> *classes;
@property (nonatomic, copy, nullable) NSString *elementId;
@property (nonatomic, copy, nullable) NSArray<NSString *> *ancestorTokens;
@property (nonatomic, copy, nullable) NSString *inlineCSS;
@end
@implementation AKElementMeta
@end

static const void *kAKMetaKey = &kAKMetaKey;

const void *const AKRelayoutBlockKey = &AKRelayoutBlockKey;

/// Block-level views (p, h1–h6, …) are marked with this flag so the flow
/// direction matches HTML: a container with a block child flows vertically;
/// a container of only inline content (label/input/button/img) flows
/// left-to-right in a single line.
static const void *const kAKBlockViewKey = &kAKBlockViewKey;

// NSTableView.dataSource/delegate are not retaining: the static-mode
// AKTableDataSource is kept alive by associating it with its scroll view.
static const void *kAKTableSourceKey = &kAKTableSourceKey;

@implementation AKParser


#pragma mark - Public API

- (NSView *)ak_loadHTML:(NSString *)html
                  owner:(id)owner
                  error:(NSError **)error {
    return [self ak_loadHTMLString:html owner:owner error:error];
}

- (NSView *)ak_loadHTMLFile:(NSString *)path
                      owner:(id)owner
                      error:(NSError **)error {
    NSString *full = [path hasPrefix:@"/"] ? path : [NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:path];
    NSData *data = [NSData dataWithContentsOfFile:full];
    if (!data) {
        if (error) *error = [NSError errorWithDomain:AKErrorDomain code:AKParseError
                                            userInfo:@{NSLocalizedDescriptionKey:
                                                       [NSString stringWithFormat:@"Cannot read HTML file: %@", path]}];
        return nil;
    }
    // The directory the document lives in — relative resource refs are
    // resolved against it (storing the file path would yield "web.html/bg.svg").
    self.baseURLString = [full stringByDeletingLastPathComponent];
    return [self ak_loadHTMLString:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                             owner:owner
                             error:error];
}

- (NSView *)ak_loadHTMLString:(NSString *)html
                        owner:(id)owner
                        error:(NSError **)error {
    self.owner = owner;
    self.pageCSS = [NSMutableString string];
    self.cssBuffer = [NSMutableString string];
    // Registry sheets are (re)merged on every sheet change; the page's own
    // <style>/<link> rules come after them and win at equal specificity.
    [self ak_sheetChanged];
    self.elementById = [NSMutableDictionary dictionary];
    self.stack = [NSMutableArray array];
    self.failed = NO;
    self.rootView = nil;
    self.pendingMaskViews = [NSMutableArray array];

    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:[html dataUsingEncoding:NSUTF8StringEncoding]];
    parser.delegate = self;
    if (![parser parse]) {
        if (error) {
            NSError *pe = [parser parserError];
            *error = [NSError errorWithDomain:AKErrorDomain code:AKParseError
                                      userInfo:@{NSLocalizedDescriptionKey: pe.debugDescription ?: @"HTML parse failed"}];
        }
        return nil;
    }
    if (self.failed) {
        if (error) *error = [NSError errorWithDomain:AKErrorDomain code:AKParseError
                                            userInfo:@{NSLocalizedDescriptionKey: @"HTML parse failed"}];
        return nil;
    }

    if (self.owner) {
        // Merge into any table the owner already has: a page injected via
        // -ak_loadHTML:intoView: parses with the same owner, and its ids
        // must join the shell's table (not clobber it).
        NSDictionary *existing = (NSDictionary *)objc_getAssociatedObject(self.owner, AKElementByIdKey);
        if (existing.count > 0) {
            NSMutableDictionary *merged = [existing mutableCopy];
            [merged addEntriesFromDictionary:self.elementById];
            objc_setAssociatedObject(self.owner, AKElementByIdKey, merged, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else {
            objc_setAssociatedObject(self.owner, AKElementByIdKey, self.elementById, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    NSView *root = self.rootView ?: [self ak_makeContainer:[AKStyle new] withBorder:NO];
    return root;
}

#pragma mark - NSXMLParserDelegate

/// Push a context for the element and return it (stack bookkeeping in one place).
- (AKCtx *)ak_pushCtx:(NSString *)tag host:(NSView *)host style:(AKStyle *)style classes:(NSArray<NSString *> *)classes {
    AKCtx *ctx = [AKCtx new];
    ctx.host = host;
    ctx.style = style;
    ctx.tag = tag;
    ctx.classes = classes;
    ctx.text = [NSMutableString string];
    [self.stack addObject:ctx];
    return ctx;
}

- (void)parserDidStartDocument:(NSXMLParser *)parser {
    // Everything before <body> attaches to a throw-away host.
    [self ak_pushCtx:nil host:[AKFlippedView new] style:[AKStyle new] classes:nil];
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)name
                                         namespaceURI:(NSString *)namespaceURI
                                          qualifiedName:(NSString *)qName
                                               attributes:(NSDictionary<NSString *, NSString *> *)attributes {
    NSString *tag = name.lowercaseString;
    AKCtx *top = self.stack.lastObject;

    // Inside a display:none subtree: keep the stack balanced, do nothing.
    if (top.skip) {
        AKCtx *ctx = [self ak_pushCtx:tag host:top.host style:[AKStyle new] classes:nil];
        ctx.skip = YES;
        return;
    }

    if ([tag isEqualToString:@"style"]) {
        AKCtx *ctx = [self ak_pushCtx:tag host:top.host style:[AKStyle new] classes:nil];
        ctx.isStyleTag = YES;
        return;
    }

    // <link rel="stylesheet" href="…"> — an external stylesheet, resolved
    // like <img src> (bundle → absolute → document-relative) and merged
    // into the same rule pipeline (page order wins over registered sheets).
    if ([tag isEqualToString:@"link"] &&
        [attributes[@"rel"].lowercaseString containsString:@"stylesheet"]) {
        NSString *href = attributes[@"href"];
        NSString *path = [self ak_resourcePathForSrc:href];
        NSString *css = path ? [NSString stringWithContentsOfFile:path
                                                         encoding:NSUTF8StringEncoding
                                                            error:NULL]
                            : nil;
        if (css.length > 0) {
            [self.pageCSS appendFormat:@"\n/* %@ */\n%@", href, css];
            [self ak_sheetChanged];
        } else {
            NSLog(@"AppKitty: stylesheet '%@' not found or unreadable", href);
        }
        [self ak_pushCtx:tag host:top.host style:[AKStyle new] classes:nil];
        return;
    }

    // Structural tags: transparent pass-through containers.
    if ([tag isEqualToString:@"html"] || [tag isEqualToString:@"head"] || [tag isEqualToString:@"form"] ||
        [tag isEqualToString:@"title"] || [tag isEqualToString:@"meta"] ||
        [tag isEqualToString:@"ul"] || [tag isEqualToString:@"ol"] || [tag isEqualToString:@"option"]) {
        [self ak_pushCtx:tag host:top.host style:[AKStyle new] classes:nil];
        return;
    }

    // Resolve style: stylesheet rules, then inline style attribute.
    NSString *eid = attributes[@"id"];
    NSArray<NSString *> *classes = [[attributes[@"class"] componentsSeparatedByString:@" "]
                                    filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != ''"]];
    AKStyle *style = [self ak_resolveStyle:tag id:eid classes:classes] ?: [AKStyle new];
    [style ak_mergeFrom:[AKStyle ak_styleFromInlineCSS:attributes[@"style"]]];

    // display: none — no view, and the whole subtree is skipped below.
    if (style.displayNone) {
        AKCtx *ctx = [self ak_pushCtx:tag host:top.host style:style classes:classes];
        ctx.skip = YES;
        return;
    }

    if ([tag isEqualToString:@"body"]) {
        self.rootView = [self ak_makeContainer:style withBorder:(style.borderWidth > 0 || style.backgroundColor != nil)];
        [self ak_applyStyle:style toView:self.rootView];
        [self ak_setMeta:tag id:eid classes:classes inlineCSS:attributes[@"style"] onView:self.rootView];
        [self ak_pushCtx:tag host:[self ak_contentHost:self.rootView] style:style classes:classes];
        return;
    }

    // HTML width/height attributes (img, etc.)
    if (!style.hasWidth && attributes[@"width"]) {
        double w = [attributes[@"width"] doubleValue];
        if (w > 0) { style.width = w; style.hasWidth = YES; }
    }
    if (!style.hasHeight && attributes[@"height"]) {
        double h = [attributes[@"height"] doubleValue];
        if (h > 0) { style.height = h; style.hasHeight = YES; }
    }

    // <tr>/<th>/<td> are transparent: they only collect text; the open
    // <table> ctx turns them into column prototypes and rows on close.
    if ([tag isEqualToString:@"tr"] || [tag isEqualToString:@"th"] || [tag isEqualToString:@"td"]) {
        [self ak_pushCtx:tag host:top.host style:style classes:classes];
        if ([tag isEqualToString:@"tr"]) {
            AKCtx *table = [self ak_openTable];
            if (table) table.currentRow = [NSMutableArray array];
        }
        return;
    }

    NSView *view = [self ak_viewForTag:tag attributes:attributes style:style];
    if (!view) {  // unknown tag: treat as transparent container, but still
                  // honor id / outlet / action bindings on the parent host
        NSLog(@"AppKitty: unsupported HTML element '<%@>' — rendered as a transparent container", tag);
        if (eid.length > 0) self.elementById[eid] = top.host;
        [self ak_bindAttributes:attributes toView:top.host];
        [self ak_pushCtx:tag host:top.host style:style classes:classes];
        return;
    }

    [top.host addSubview:view positioned:NSWindowAbove relativeTo:nil];
    [self ak_applyStyle:style toView:view];

    // Record the element metadata so -ak_restyleRoot: can re-resolve this
    // element's style later (registry edits / theme swaps) without re-parsing.
    [self ak_setMeta:tag id:eid classes:classes inlineCSS:attributes[@"style"] onView:view];

    // Register / bind.
    if (eid.length > 0) self.elementById[eid] = view;
    [self ak_bindAttributes:attributes toView:view];

    AKCtx *ctx = [self ak_pushCtx:tag
                           host:[view isKindOfClass:NSBox.class] ? ((NSBox *)view).contentView : view
                          style:style
                        classes:classes];
    if ([tag isEqualToString:@"table"]) [self ak_prepareTable:ctx view:view attributes:attributes];
}

/// Style for the current element, with the ancestor chain (for descendant
/// selectors like ".nav button"). Inline `style=` is merged by the caller.
- (nullable AKStyle *)ak_resolveStyle:(NSString *)tag id:(nullable NSString *)eid classes:(NSArray<NSString *> *)classes {
    return [self.sheet ak_styleForTag:tag id:eid classes:classes ancestorTokens:[self ak_ancestorTokens]];
}

/// Ancestor token chain for the currently open elements: one "tag" token and
/// one ".class" token per ancestor (outermost first) — descendant selectors
/// match against it.
- (NSMutableArray<NSString *> *)ak_ancestorTokens {
    NSMutableArray<NSString *> *anc = [NSMutableArray array];
    for (AKCtx *ctx in self.stack) {
        if (ctx.tag.length > 0) [anc addObject:ctx.tag];
        for (NSString *c in ctx.classes) {
            [anc addObject:[@"." stringByAppendingString:c.lowercaseString]];
        }
    }
    return anc;
}

- (void)ak_setMeta:(NSString *)tag id:(nullable NSString *)eid classes:(NSArray<NSString *> *)classes
          inlineCSS:(nullable NSString *)inlineCSS onView:(NSView *)view {
    AKElementMeta *meta = [AKElementMeta new];
    meta.tag = tag;
    meta.classes = classes;
    meta.elementId = eid;
    meta.ancestorTokens = [self ak_ancestorTokens];
    meta.inlineCSS = inlineCSS;
    objc_setAssociatedObject(view, kAKMetaKey, meta, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

/// Rebuild the merged CSS (registry sheets first, then the page's own
/// <style>/<link> rules) and re-parse the sheet. Called at load, whenever a
/// stylesheet is added, and from -ak_restyleRoot: (registry edits show up
/// on the next refresh without re-parsing the HTML).
- (void)ak_sheetChanged {
    NSMutableString *full = [NSMutableString string];
    // Tier 1: default registry sheets (the page's rules win over these).
    for (NSString *name in AKStyleRegistry.sharedRegistry.sheetNames) {
        NSString *css = [AKStyleRegistry.sharedRegistry cssNamed:name];
        if (css.length > 0) [full appendFormat:@"\n/* %@ */\n%@", name, css];
    }
    if (self.pageCSS.length > 0) [full appendString:self.pageCSS];
    // Tier 2: overriding registry sheets (theme swaps — these win over the page).
    for (NSString *name in AKStyleRegistry.sharedRegistry.overridingSheetNames) {
        NSString *css = [AKStyleRegistry.sharedRegistry cssNamed:name];
        if (css.length > 0) [full appendFormat:@"\n/* %@ */\n%@", name, css];
    }
    self.cssBuffer = full;
    self.sheet = full.length > 0 ? [[AKStylesheet alloc] initWithCSS:full] : nil;
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    AKCtx *ctx = self.stack.lastObject;
    if (ctx.skip) return;
    if (ctx.isStyleTag) {
        [self.pageCSS appendString:string];
    } else {
        [ctx.text appendString:string];
    }
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)name
                                       namespaceURI:(NSString *)namespaceURI
                                        qualifiedName:(NSString *)qName {
    AKCtx *ctx = self.stack.lastObject;
    [self.stack removeLastObject];
    if (ctx.isStyleTag) {
        [self ak_sheetChanged];
        return;
    }

    NSString *tag = name.lowercaseString;
    if ([tag isEqualToString:@"th"] || [tag isEqualToString:@"td"] || [tag isEqualToString:@"tr"] || [tag isEqualToString:@"table"]) {
        [self ak_tableEnd:tag ctx:ctx];
        return;
    }

    NSString *trimmed = [ctx.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    // <option> — append the item to the nearest open <select>.
    if ([tag isEqualToString:@"option"]) {
        for (NSUInteger k = self.stack.count; k-- > 0; ) {
            AKCtx *anc = self.stack[k];
            if (![anc.tag isEqualToString:@"select"]) continue;
            if ([anc.host isKindOfClass:NSPopUpButton.class]) {
                [(NSPopUpButton *)anc.host addItemWithTitle:trimmed];
            }
            return;
        }
        return;
    }

    // <li> — bullet (ul) or running number (ol) from the nearest list.
    NSString *listPrefix = nil;
    if ([tag isEqualToString:@"li"]) {
        for (NSUInteger k = self.stack.count; k-- > 0; ) {
            AKCtx *anc = self.stack[k];
            if ([anc.tag isEqualToString:@"ol"]) {
                anc.listCounter += 1;
                listPrefix = [NSString stringWithFormat:@"%lu.  ", (unsigned long)anc.listCounter];
                break;
            }
            if ([anc.tag isEqualToString:@"ul"]) {
                listPrefix = @"\u2022  ";
                break;
            }
        }
    }

    // <pre> — keep internal whitespace/newlines; only trim the edges.
    NSString *text = [tag isEqualToString:@"pre"]
        ? [ctx.text stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet]
        : trimmed;
    if (listPrefix.length > 0) text = [listPrefix stringByAppendingString:text];

    NSView *view = ctx.host;
    if ([view isKindOfClass:NSTextField.class] && !((NSTextField *)view).editable) {
        NSTextField *tf = (NSTextField *)view;
        if (tf.stringValue.length == 0) [self ak_setLabelText:tf text:text style:ctx.style];
    } else if ([view isKindOfClass:NSButton.class]) {
        NSButton *b = (NSButton *)view;
        if (b.title.length == 0) b.title = trimmed;
        [self ak_applyButtonTitleColor:b fallback:nil];
    } else if ([view isKindOfClass:NSBox.class]) {
        // Text content of a block: render as a label child.
        NSTextField *label = [self ak_makeLabel:text style:ctx.style];
        NSBox *box = (NSBox *)view;
        if (![box.contentView isKindOfClass:AKFlippedView.class]) box.contentView = [AKFlippedView new];
        [box.contentView addSubview:label positioned:NSWindowAbove relativeTo:nil];
    } else if ([view isKindOfClass:AKFlippedView.class]) {
        // Text of an unknown inline tag (b, i, …) under a generic content host.
        NSTextField *label = [self ak_makeLabel:text style:ctx.style];
        [view addSubview:label positioned:NSWindowAbove relativeTo:nil];
    }
}

- (void)parserDidEndDocument:(NSXMLParser *)parser {
    if (!self.sheet) self.sheet = [[AKStylesheet alloc] initWithCSS:self.cssBuffer];
    NSView *root = self.rootView ?: self.stack.firstObject.host;
    if (!root) return;

    AKStyle *rs = [self ak_styleOf:root];
    // Document width: explicit width wins; else the body's min-width; else 480.
    CGFloat rootW = rs.hasWidth ? rs.width : MAX(480.0, rs.minWidth);
    CGFloat contentW = rootW - rs.paddingLeft - rs.paddingRight;
    CGFloat h = [self ak_layoutHost:[self ak_contentHost:root] style:rs contentWidth:contentW fixedAncestor:NO];
    root.frame = NSMakeRect(0, 0, rootW, h + (rs.borderWidth > 0 ? 2 * rs.borderWidth : 0));
    root.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    // Every box is now at its final size, so it is safe to activate the
    // autoresizing masks. Doing it here (rather than mid-layout) avoids the
    // delta-stretch caused by NSBox finalizing its contentView.
    [self ak_applyPendingMasks];
    // Final sizes are in place: resize gradient background sublayers (sized
    // at parse time, when containers were still 0×0) to their containers.
    [self ak_syncGradientLayersIn:root];
    // Expose the document's minimum content size (body { min-width/min-height })
    // to the owner, so an app can adopt it as window.contentMinSize.
    if (self.owner && (rs.hasMinWidth || rs.hasMinHeight)) {
        NSSize min = NSMakeSize(rs.hasMinWidth ? rs.minWidth : 0,
                                rs.hasMinHeight ? rs.minHeight : 0);
        objc_setAssociatedObject(self.owner, AKMinContentSizeKey,
                                 [NSValue valueWithSize:min], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // overflow(-y): scroll — the page becomes the document of an
    // NSScrollView: the window shows a viewport, the full content scrolls.
    // The document stretches with the window width (inner masks still apply)
    // but keeps its full height, so only the vertical scroller is offered.
    if (rs.overflowScrollY) {
        NSScrollView *sv = [AKScrollContainer new];
        sv.hasVerticalScroller = YES;
        sv.hasHorizontalScroller = NO;
        sv.borderType = NSNoBorder;
        root.autoresizingMask = NSViewWidthSizable;
        sv.documentView = root;
        self.rootView = sv;
        return;
    }
    self.rootView = root;
}

// One-shot: glue every "ak.gradient" sublayer to its view's current bounds.
// (AKFlippedView -layout keeps them in sync on later window resizes.)
- (void)ak_syncGradientLayersIn:(NSView *)v {
    if (!v) return;
    if (v.layer) {
        for (CALayer *s in v.layer.sublayers) {
            if ([s.name isEqualToString:@"ak.gradient"]) s.frame = v.bounds;
        }
    }
    if ([v isKindOfClass:NSBox.class]) {
        [self ak_syncGradientLayersIn:((NSBox *)v).contentView];
        return;
    }
    for (NSView *s in v.subviews) [self ak_syncGradientLayersIn:s];
}

- (void)parser:(NSXMLParser *)parser parseErrorOccurred:(NSError *)parseError {
    self.failed = YES;
}

- (void)parser:(NSXMLParser *)parser fatalErrorOccurred:(NSError *)parseError {
    self.failed = YES;
}

#pragma mark - View factory

- (NSView *)ak_viewForTag:(NSString *)tag attributes:(NSDictionary<NSString *, NSString *> *)a style:(AKStyle *)s {
    // div and the semantic block containers become nested boxes (children
    // stay inside them instead of escaping into the parent's flow).
    if ([tag isEqualToString:@"div"] || [tag isEqualToString:@"aside"] ||
        [tag isEqualToString:@"nav"] || [tag isEqualToString:@"main"] ||
        [tag isEqualToString:@"header"] || [tag isEqualToString:@"footer"] ||
        [tag isEqualToString:@"section"] || [tag isEqualToString:@"article"]) {
        return [self ak_makeContainer:s withBorder:(s.borderWidth > 0 || s.backgroundColor != nil)];
    }

    // Text elements → label. Headings get a default size (h1=24 … h6=14);
    // p and headings are block-level, so they force vertical flow in their
    // parent and wrap at the available width.
    NSDictionary<NSString *, NSNumber *> *headingSizes =
        @{ @"h1": @24, @"h2": @22, @"h3": @20, @"h4": @18, @"h5": @16, @"h6": @14 };
    NSNumber *heading = headingSizes[tag];
    if (heading || [tag isEqualToString:@"p"] ||
        [@[@"label", @"span", @"b", @"strong", @"i", @"em", @"li", @"pre", @"code"] containsObject:tag]) {
        if (heading) {
            if (!s.hasFontSize) { s.fontSize = heading.doubleValue; s.hasFontSize = YES; }
            s.bold = YES;
        }
        if ([tag isEqualToString:@"b"] || [tag isEqualToString:@"strong"]) s.bold = YES;
        if ([tag isEqualToString:@"i"] || [tag isEqualToString:@"em"]) s.italic = YES;
        if ([tag isEqualToString:@"pre"] || [tag isEqualToString:@"code"]) s.monospace = YES;
        NSTextField *label = [self ak_makeLabel:@"" style:s];
        if (heading || [tag isEqualToString:@"p"] || [tag isEqualToString:@"li"] || [tag isEqualToString:@"pre"]) {
            objc_setAssociatedObject(label, kAKBlockViewKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return label;
    }

    if ([tag isEqualToString:@"a"]) {
        NSButton *b = [NSButton buttonWithTitle:@"" target:nil action:NULL];
        b.bordered = NO;
        objc_setAssociatedObject(b, kAKButtonKindKey, kAKButtonKindLink, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // Default link appearance — CSS `color` / `text-decoration` still win.
        if (!s.textColor) s.textColor = [NSColor colorWithRed:0.04 green:0.52 blue:1.0 alpha:1.0];
        s.textDecorationUnderline = YES;
        s.cursorPointer = YES;
        return b;
    }

    if ([tag isEqualToString:@"hr"]) {
        if (!s.hasHeight) { s.height = 1; s.hasHeight = YES; }
        if (!s.backgroundColor) s.backgroundColor = [NSColor colorWithWhite:0.82 alpha:1.0];
        NSBox *line = (NSBox *)[self ak_makeContainer:s withBorder:NO];
        objc_setAssociatedObject(line, kAKBlockViewKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return line;
    }

    if ([tag isEqualToString:@"textarea"]) {
        NSTextField *tf = [NSTextField new];
        tf.editable = YES;
        tf.selectable = YES;
        tf.bezeled = YES;
        tf.bezelStyle = NSTextFieldSquareBezel;
        tf.cell.wraps = YES;
        if (a[@"placeholder"].length > 0) tf.placeholderString = a[@"placeholder"];
        if (!s.hasHeight) { s.height = 72; s.hasHeight = YES; }
        objc_setAssociatedObject(tf, kAKBlockViewKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return tf;
    }

    if ([tag isEqualToString:@"select"]) {
        NSPopUpButton *p = [NSPopUpButton new];
        p.pullsDown = NO;
        return p;
    }

    if ([tag isEqualToString:@"button"]) {
        AKFlatButton *b = [[AKFlatButton alloc] initWithFrame:NSZeroRect];
        b.title = @"";
        b.bezelStyle = NSBezelStyleRounded;
        objc_setAssociatedObject(b, kAKButtonKindKey, kAKButtonKindPush, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return b;
    }
    if ([tag isEqualToString:@"input"]) return [self ak_viewForInput:a];
    if ([tag isEqualToString:@"img"]) {
        NSImageView *iv = [NSImageView new];
        iv.imageScaling = NSImageScaleProportionallyUpOrDown;
        iv.image = [self ak_imageForSrc:a[@"src"]];
        return iv;
    }
    if ([tag isEqualToString:@"table"]) return [self ak_makeTableView];
    return nil;
}

/// <input> — type → button builder; anything else is a text field.
/// <input type="checkbox" role="switch"> renders as an NSSwitch (the HTML
/// semantic equivalent — there is no CSS property for a switch; ARIA's
/// role="switch" is the standard way to mark one).
- (NSView *)ak_viewForInput:(NSDictionary<NSString *, NSString *> *)a {
    BOOL isOn = [a[@"value"] isEqualToString:@"true"] || [a[@"value"] isEqualToString:@"checked"] || a[@"checked"] != nil;
    if ([a[@"role"].lowercaseString isEqualToString:@"switch"]) {
        NSSwitch *sw = [[NSSwitch alloc] initWithFrame:NSZeroRect];
        if (isOn) sw.state = NSControlStateValueOn;
        return sw;
    }
    NSButton *(^checkbox)(NSDictionary<NSString *, NSString *> *) = ^(NSDictionary<NSString *, NSString *> *a) {
        NSButton *b = [NSButton checkboxWithTitle:@"" target:nil action:NULL];
        objc_setAssociatedObject(b, kAKButtonKindKey, kAKButtonKindCheckbox, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (isOn) b.state = NSControlStateValueOn;
        return b;
    };
    NSDictionary<NSString *, id> *buttons = @{
        @"checkbox": checkbox,
        @"radio":  ^{ NSButton *b = [NSButton radioButtonWithTitle:@"" target:nil action:NULL];
                      objc_setAssociatedObject(b, kAKButtonKindKey, kAKButtonKindRadio, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                      return b; },
        @"button":  ^{ AKFlatButton *b = [[AKFlatButton alloc] initWithFrame:NSZeroRect]; b.title = @"";
                       objc_setAssociatedObject(b, kAKButtonKindKey, kAKButtonKindPush, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                       return b; },
    };
    NSString *type = (a[@"type"] ?: @"text").lowercaseString;
    id (^build)(NSDictionary<NSString *, NSString *> *) = buttons[type];
    if (build) return build(a);

    // type="password" → NSSecureTextField (bullet rendering); a subclass of
    // NSTextField, so every styling path (layer-drawn surface, placeholder
    // tint, natural-height sizing) applies unchanged.
    NSTextField *tf = [type isEqualToString:@"password"] ? [NSSecureTextField new] : [NSTextField new];
    tf.editable = YES;
    tf.bezeled = YES;
    tf.bezelStyle = NSTextFieldSquareBezel;
    tf.selectable = YES;
    if (a[@"value"].length > 0) tf.stringValue = a[@"value"];
    if (a[@"placeholder"].length > 0) tf.placeholderString = a[@"placeholder"];
    return tf;
}

/// <table> — an NSTableView in an NSScrollView, exactly as in a XIB.
- (NSView *)ak_makeTableView {
    NSScrollView *sv = [NSScrollView new];
    sv.hasVerticalScroller = YES;
    sv.autohidesScrollers = YES;
    sv.borderType = NSNoBorder;
    NSTableView *tv = [NSTableView new];
    tv.usesAlternatingRowBackgroundColors = YES;
    tv.rowHeight = 22;
    tv.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
    tv.autoresizingMask = NSViewWidthSizable;
    NSTableHeaderView *hv = [NSTableHeaderView new];
    hv.tableView = tv;
    tv.headerView = hv;
    sv.documentView = tv;
    return sv;
}

- (NSView *)ak_makeContainer:(AKStyle *)style withBorder:(BOOL)bordered {
    NSBox *box = [AKBox new];
    box.titlePosition = NSNoTitle;
    box.boxType = NSBoxCustom;
    box.borderType = bordered ? NSLineBorder : NSNoBorder;
    AKFlippedView *content = [AKFlippedView new];
    content.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    box.contentView = content;
    return box;
}

/// Set a label's text, honoring text-decoration: underline (which needs an
/// attributed string — plain stringValue can't carry the underline).
- (void)ak_setLabelText:(NSTextField *)tf text:(NSString *)text style:(AKStyle *)s {
    if (s.textDecorationUnderline && text.length > 0) {
        NSMutableDictionary *attrs = [NSMutableDictionary dictionary];
        NSFont *font = [s ak_font];
        if (font) attrs[NSFontAttributeName] = font;
        attrs[NSForegroundColorAttributeName] = s.textColor ?: [NSColor labelColor];
        attrs[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
        tf.attributedStringValue = [[NSAttributedString alloc] initWithString:text attributes:attrs];
    } else {
        tf.stringValue = text;
    }
}

- (NSTextField *)ak_makeLabel:(NSString *)text style:(AKStyle *)style {
    NSTextField *tf = [NSTextField new];
    tf.editable = NO;
    tf.selectable = NO;
    tf.bezeled = NO;
    tf.drawsBackground = style.backgroundColor != nil;
    tf.stringValue = text ?: @"";
    tf.cell.wraps = YES;
    tf.lineBreakMode = NSLineBreakByWordWrapping;
    return tf;
}

#pragma mark - Resources

/// Resolve a resource reference the way <img src> / <link href> do:
/// 1) bundle resources (main bundle, then the framework bundle),
/// 2) absolute paths, 3) paths relative to the HTML document.
- (nullable NSString *)ak_resourcePathForSrc:(NSString *)src {
    if (src.length == 0) return nil;

    // Split only the last path component so dotted directory names
    // (e.g. assets.v2/bg.svg) are not mistaken for the extension.
    NSString *dir = [src stringByDeletingLastPathComponent];
    NSString *last = src.lastPathComponent;
    NSString *stem = last;
    NSString *type = nil;
    NSRange dot = [last rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"."]
                                        options:NSBackwardsSearch];
    if (dot.location != NSNotFound && dot.location > 0) {
        stem = [last substringToIndex:dot.location];
        type = [last substringFromIndex:dot.location + 1];
    }

    // 1) Built-in resources via NSBundle: main bundle first, then the
    //    framework bundle (in case assets ship with the framework).
    if (![src hasPrefix:@"/"]) {
        NSArray<NSBundle *> *bundles = @[[NSBundle mainBundle],
                                         [NSBundle bundleForClass:[AKParser class]]];
        NSArray<NSString *> *exts = @[@"png", @"pdf", @"svg", @"tiff", @"icns", @"css"];
        for (NSBundle *bundle in bundles) {
            NSString *path = nil;
            if (dir.length > 0) {
                if (type) path = [bundle pathForResource:stem ofType:type inDirectory:dir];
                else for (NSString *t in exts) {
                    path = [bundle pathForResource:stem ofType:t inDirectory:dir];
                    if (path) break;
                }
            } else {
                path = type ? [bundle pathForResource:stem ofType:type] : nil;
                if (!path && !type) {
                    for (NSString *t in exts) {
                        path = [bundle pathForResource:stem ofType:t];
                        if (path) break;
                    }
                }
            }
            if (path) return path;
        }
    }

    // 2) Absolute path (explicit file reference outside the bundle).
    if ([src hasPrefix:@"/"] && [NSFileManager.defaultManager fileExistsAtPath:src]) return src;

    // 3) Relative to the HTML document (dev convenience).
    if (self.baseURLString.length > 0) {
        NSString *path = [self.baseURLString stringByAppendingPathComponent:src];
        if ([NSFileManager.defaultManager fileExistsAtPath:path]) return path;
    }
    return nil;
}

- (NSImage *)ak_imageForSrc:(NSString *)src {
    NSString *path = [self ak_resourcePathForSrc:src];
    if (!path) {
        NSLog(@"AppKitty: image resource '%@' not found", src);
        return nil;
    }
    return [[NSImage alloc] initWithContentsOfFile:path];
}

#pragma mark - Styling

// Push button (not a checkbox/radio): the styled-button treatment (flat
// title + CALayer background) and CSS padding sizing apply to these only.
static BOOL AKIsPushButton(NSButton *b) {
    NSString *kind = (NSString *)objc_getAssociatedObject(b, kAKButtonKindKey);
    return kind == nil || [kind isEqualToString:kAKButtonKindPush];
}

// Horizontal CSS padding a push button adds around its fitted title.
static CGFloat AKButtonPadX(NSView *child, AKStyle *cs) {
    if (![child isKindOfClass:NSButton.class] || !AKIsPushButton((NSButton *)child)) return 0;
    return cs.paddingLeft + cs.paddingRight;
}

// Hosted editable fields anchor their glyphs near the top of the frame (fixed
// ~2-3pt inset), so padding-inflated heights push the text off-center; they
// get the control's natural height instead (vertical CSS padding affects
// width only for these fields). Returns <= 0 when the child is not an
// editable field.
static CGFloat AKEditableFieldHeight(NSView *child, AKStyle *cs, NSSize fit) {
    if (![child isKindOfClass:NSTextField.class] || ![(NSTextField *)child isEditable]) return -1;
    return MAX(fit.height, cs.fontSize + 4) + 2 * cs.borderWidth;
}

// sizeToFit for a layout item, with a floor for switches: hosted switch
// controls under-report their intrinsic size, which renders a squashed
// pill — enforce native-switch proportions instead.
static NSSize AKControlFit(NSView *child) {
    if ([child isKindOfClass:NSControl.class]) [(NSControl *)child sizeToFit];
    NSSize fit = child.frame.size;
    BOOL isSwitch = [child isKindOfClass:NSSwitch.class];
    if (isSwitch) fit = NSMakeSize(MAX(fit.width, 40), MAX(fit.height, 24));
    return fit;
}

- (void)ak_applyStyle:(AKStyle *)s toView:(NSView *)v {
    // Publish the style FIRST: later branches (button title coloring) read
    // it back via -ak_styleOf: — applying it last would style with the
    // previous sheet's values on a re-style pass.
    objc_setAssociatedObject(v, (__bridge const void *)kAKStyleKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if ([v isKindOfClass:NSBox.class]) {
        NSBox *box = (NSBox *)v;
        // The border and the rounded corners are drawn by the box's layer,
        // because a CALayer border follows `cornerRadius` whereas the NSBox
        // cell's border is a straight rectangle that leaves artifacts at the
        // corners. The cell only supplies the (solid) fill, which
        // `masksToBounds` clips to the rounded rect.
        box.borderType = NSNoBorder;
        box.borderWidth = 0;
        box.borderColor = [NSColor clearColor];
        box.fillColor = s.backgroundColor ?: [NSColor clearColor];

        box.wantsLayer = YES;
        if (box.layer) {
            if (s.borderWidth > 0) {
                CGColorRef cg = s.borderColor ? [s.borderColor CGColor] : nil;
                box.layer.borderWidth = s.borderWidth;
                box.layer.borderColor = cg;
            } else {
                box.layer.borderWidth = 0;
                box.layer.borderColor = nil;
            }
        }
    }
    if ([v isKindOfClass:NSTextField.class]) {
        NSTextField *tf = (NSTextField *)v;
        tf.font = [s ak_font];
        tf.textColor = s.textColor ?: [NSColor labelColor];
        tf.alignment = s.textAlign;
        if (tf.editable && s.backgroundColor) {
            // Hosted (SwiftUI-backed) editable fields paint their own surface;
            // the CSS surface only shows when BOTH the cell background and a
            // layer fill are set (bezel off) — otherwise the host's white
            // surface wins.
            tf.bezeled = NO;
            tf.drawsBackground = YES;
            tf.backgroundColor = s.backgroundColor;
            tf.wantsLayer = YES;
            tf.layer.backgroundColor = [s.backgroundColor CGColor];
            tf.layer.cornerRadius = s.borderRadius;
            if (s.borderWidth > 0) {
                tf.layer.borderWidth = s.borderWidth;
                tf.layer.borderColor = s.borderColor ? [s.borderColor CGColor] : NULL;
            }
        } else {
            tf.drawsBackground = s.backgroundColor != nil;
            tf.backgroundColor = s.backgroundColor;
            if (s.borderWidth > 0) {
                tf.bezeled = YES;
                tf.bezelStyle = NSTextFieldSquareBezel;
            }
        }
        if (s.whiteSpaceNowrap && !tf.editable) {
            tf.cell.wraps = NO;
            tf.usesSingleLineMode = YES;
        }
        // Placeholders follow the window appearance by default (dark-on-dark
        // on dark fields) — tint them with a muted version of the text color.
        if (tf.placeholderString.length > 0) {
            NSColor *ph = [s.textColor ?: [NSColor placeholderTextColor] colorWithAlphaComponent:0.55];
            tf.placeholderAttributedString =
                [[NSAttributedString alloc] initWithString:tf.placeholderString
                                               attributes:@{ NSForegroundColorAttributeName: ph,
                                                             NSFontAttributeName: tf.font ?: [NSFont systemFontOfSize:13] }];
        }
    }
    if ([v isKindOfClass:NSButton.class]) {
        NSButton *b = (NSButton *)v;
        b.font = [s ak_font];
        if (s.backgroundColor && AKIsPushButton(b)) {
            // Styled push button: the background is drawn on the button's own
            // CALayer with a flat (borderless) title — recent macOS buttons
            // are SwiftUI-hosted and ignore bezelColor/contentTintColor.
            // The button-level `bordered = NO` is the key to suppressing the
            // hosted capsule (cell.bezeled = NO alone does not).
            b.bordered = NO;
            b.cell.bezeled = NO;
            b.wantsLayer = YES;
            if (b.layer) {
                b.layer.backgroundColor = s.backgroundColor.CGColor;
                b.layer.cornerRadius = s.borderRadius;
                if (s.borderWidth > 0) {
                    b.layer.borderWidth = s.borderWidth;
                    b.layer.borderColor = s.borderColor ? [s.borderColor CGColor] : NULL;
                }
                objc_setAssociatedObject(b, kAKStyledButtonKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            [self ak_applyButtonTitleColor:b fallback:[NSColor labelColor]];
        } else {
            if (objc_getAssociatedObject(b, kAKStyledButtonKey)) {
                // A restyle dropped the button's background: restore native
                // chrome (except links, which are intentionally borderless).
                NSString *kind = (NSString *)objc_getAssociatedObject(b, kAKButtonKindKey);
                if (![kind isEqualToString:kAKButtonKindLink]) {
                    b.bordered = YES;
                    b.cell.bezeled = YES;
                }
                if (b.layer) {
                    b.layer.backgroundColor = nil;
                    b.layer.cornerRadius = 0;
                    b.layer.borderWidth = 0;
                    b.layer.borderColor = nil;
                }
                objc_setAssociatedObject(b, kAKStyledButtonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            b.contentTintColor = s.textColor;
            if (s.backgroundColor) b.bezelColor = s.backgroundColor;  // legacy bezel path
            [self ak_applyButtonTitleColor:b fallback:nil];
        }
    }
    if ([v isKindOfClass:NSScrollView.class]) {
        NSScrollView *sv = (NSScrollView *)v;
        sv.borderType = s.borderWidth > 0 ? NSBezelBorder : NSNoBorder;
        if (s.backgroundColor) {
            sv.drawsBackground = YES;
            sv.backgroundColor = s.backgroundColor;
            objc_setAssociatedObject(sv, kAKStyledScrollBgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (objc_getAssociatedObject(sv, kAKStyledScrollBgKey)) {
            sv.drawsBackground = NO;
            sv.backgroundColor = [NSColor clearColor];
            objc_setAssociatedObject(sv, kAKStyledScrollBgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if ([sv.documentView isKindOfClass:NSTableView.class]) {
            ((NSTableView *)sv.documentView).backgroundColor = s.backgroundColor ?: [NSColor controlBackgroundColor];
        }
    }
    // Appearance: background image, gradient background (CAGradientLayer),
    // rounded corners, and the pointing-hand hover cursor.
    if (s.backgroundImageSrc.length > 0) [self ak_applyBackgroundImage:s toView:v];
    else [self ak_removeBackgroundImageInView:[self ak_gradientTarget:v]];  // a restyle may drop the image
    if (s.hasGradient) [self ak_applyGradient:s toView:v];
    if (s.borderRadius > 0) [self ak_applyCornerRadius:s toView:v];
    else [self ak_clearCornerRadius:v];
    if (s.cursorPointer) [self ak_applyPointerCursor:v];
}

static const void *kAKHoverKey = &kAKHoverKey;
static const void *kAKLinkKey = &kAKLinkKey;

- (void)ak_applyPointerCursor:(NSView *)v {
    if (objc_getAssociatedObject(v, kAKHoverKey)) return;
    AKHoverCursor *hc = [AKHoverCursor new];
    hc.view = v;
    NSTrackingArea *ta = [[NSTrackingArea alloc] initWithRect:v.bounds
                                                      options:(NSTrackingMouseEnteredAndExited |
                                                              NSTrackingActiveInKeyWindow |
                                                              NSTrackingInVisibleRect)
                                                        owner:hc
                                                     userInfo:nil];
    [v addTrackingArea:ta];
    objc_setAssociatedObject(v, kAKHoverKey, hc, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (NSView *)ak_gradientTarget:(NSView *)v {
    return [v isKindOfClass:NSBox.class] ? ((NSBox *)v).contentView : v;
}

/// background-image: url(...) — an NSImageView behind the content, stretched
/// to the view (CSS background default is the image's own size; for app UI
/// the useful behavior is fill, like background-size: 100% 100%).
- (void)ak_applyBackgroundImage:(AKStyle *)s toView:(NSView *)v {
    NSImage *image = [self ak_imageForSrc:s.backgroundImageSrc];
    if (!image) {
        NSLog(@"AppKitty: background-image '%@' could not be loaded", s.backgroundImageSrc);
        return;
    }
    NSView *target = [self ak_gradientTarget:v];
    [self ak_removeBackgroundImageInView:target];  // restyles replace, not stack
    NSImageView *iv = [NSImageView new];
    iv.identifier = @"ak.background";
    iv.image = image;
    iv.imageScaling = NSImageScaleAxesIndependently;
    iv.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    iv.frame = target.bounds;
    [target addSubview:iv positioned:NSWindowBelow relativeTo:nil];
}

- (void)ak_removeBackgroundImageInView:(NSView *)v {
    for (NSView *sub in [v.subviews copy]) {
        if ([sub.identifier isEqualToString:@"ak.background"]) [sub removeFromSuperview];
    }
}

- (void)ak_applyGradient:(AKStyle *)s toView:(NSView *)v {
    NSView *target = [self ak_gradientTarget:v];
    // The NSBox cell paints an opaque fill behind the content view; clear it
    // so the gradient (drawn on the content view) is what shows.
    if ([v isKindOfClass:NSBox.class]) ((NSBox *)v).fillColor = [NSColor clearColor];
    target.wantsLayer = YES;
    if (target.layer == nil) return;
    for (CALayer *sub in [target.layer.sublayers copy]) {
        if ([sub.name isEqualToString:@"ak.gradient"]) [sub removeFromSuperlayer];
    }
    CAGradientLayer *g = [CAGradientLayer layer];
    g.name = @"ak.gradient";
    g.frame = target.bounds;
    NSMutableArray<id> *cgColors = [NSMutableArray array];
    for (NSColor *c in s.gradientColors) {
        struct CGColor *cg = [c CGColor];
        if (cg) [cgColors addObject:(__bridge id)cg];
    }
    g.colors = [cgColors copy];
    if (s.gradientIsRadial) {
        g.type = kCAGradientLayerRadial;
        g.startPoint = CGPointMake(0.5, 0.5);
        g.endPoint = CGPointMake(0.5, 0.0);  // radius = half the height
    } else {
        g.type = kCAGradientLayerAxial;
        // CSS angle: 0deg = to top, 90deg = to right (clockwise).
        CGFloat rad = s.gradientAngle * M_PI / 180.0;
        CGFloat dx = sin(rad), dy = -cos(rad);
        g.startPoint = CGPointMake(0.5 - dx / 2, 0.5 - dy / 2);
        g.endPoint = CGPointMake(0.5 + dx / 2, 0.5 + dy / 2);
    }
    [target.layer insertSublayer:g atIndex:0];
}

- (void)ak_applyCornerRadius:(AKStyle *)s toView:(NSView *)v {
    // Round the container itself so the cell-drawn fill/border clip too…
    if ([v isKindOfClass:NSBox.class]) {
        NSBox *box = (NSBox *)v;
        box.wantsLayer = YES;
        if (box.layer) {
            box.layer.cornerRadius = s.borderRadius;
            box.layer.masksToBounds = YES;
        }
    }
    // …and the content view so the gradient sublayer clips as well.
    NSView *target = [self ak_gradientTarget:v];
    target.wantsLayer = YES;
    if (target.layer) {
        target.layer.cornerRadius = s.borderRadius;
        target.layer.masksToBounds = YES;
    }
}

- (void)ak_clearCornerRadius:(NSView *)v {
    // A restyle that drops border-radius must clear the layer's stale corners.
    if ([v isKindOfClass:NSBox.class]) {
        NSBox *box = (NSBox *)v;
        if (box.layer) {
            box.layer.cornerRadius = 0;
            box.layer.masksToBounds = NO;
        }
    }
    NSView *target = [self ak_gradientTarget:v];
    if (target.layer) {
        target.layer.cornerRadius = 0;
        target.layer.masksToBounds = NO;
    }
}

/// A standard NSButton draws its title in the system label color; the only
/// reliable way to recolor it is an attributed title.
- (void)ak_applyButtonTitleColor:(NSButton *)b fallback:(NSColor *)fallback {
    AKStyle *s = [self ak_styleOf:b];
    if (!s) return;
    NSColor *fg = s.textColor ?: fallback;
    if (!fg || b.title.length == 0) return;
    NSMutableDictionary *attrs = [NSMutableDictionary dictionary];
    attrs[NSForegroundColorAttributeName] = fg;
    NSFont *font = [s ak_font];
    if (font) attrs[NSFontAttributeName] = font;
    if (s.textDecorationUnderline) attrs[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
    b.attributedTitle = [[NSAttributedString alloc] initWithString:b.title attributes:attrs];
}

- (AKStyle *)ak_styleOf:(NSView *)v {
    return (AKStyle *)objc_getAssociatedObject(v, (__bridge const void *)kAKStyleKey);
}

- (NSView *)ak_contentHost:(NSView *)v {
    if ([v isKindOfClass:NSBox.class]) {
        NSBox *box = (NSBox *)v;
        if (![box.contentView isKindOfClass:AKFlippedView.class]) {
            AKFlippedView *cv = [AKFlippedView new];
            box.contentView = cv;
        }
        return box.contentView;
    }
    return v;
}

#pragma mark - <table> (NSTableView in an NSScrollView)

// The open <table> ctx (nil when no table is on the stack).
- (AKCtx *)ak_openTable {
    for (AKCtx *c in self.stack) if (c.tableView) return c;
    return nil;
}

- (void)ak_prepareTable:(AKCtx *)ctx view:(NSView *)view attributes:(NSDictionary<NSString *, NSString *> *)a {
    if (![view isKindOfClass:NSScrollView.class]) return;
    NSTableView *tv = [(NSScrollView *)view documentView];
    if (![tv isKindOfClass:NSTableView.class]) return;
    ctx.tableView = tv;
    ctx.header = [NSMutableArray array];
    ctx.headerStyles = [NSMutableArray array];
    ctx.tableRows = [NSMutableArray array];
    // Presence-based bindings: `data-datasource` / `data-delegate` (boolean
    // attributes) point the table's dataSource/delegate at the owner.
    ctx.wantsOwnerDataSource = [a objectForKey:@"data-datasource"] != nil;
    ctx.wantsOwnerDelegate = [a objectForKey:@"data-delegate"] != nil;
    // Tables are block-level: force vertical flow in their parent.
    objc_setAssociatedObject(view, kAKBlockViewKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // id refers to the table itself (the scroll view is just its XIB wrapper).
    NSString *eid = a[@"id"];
    if (eid.length > 0) self.elementById[eid] = tv;
}

- (void)ak_tableEnd:(NSString *)tag ctx:(AKCtx *)ctx {
    // For </table>, ctx is the table ctx (already popped); for th/td/tr,
    // the table ctx is still open on the stack.
    AKCtx *table = ctx.tableView ? ctx : [self ak_openTable];
    if (!table) return;
    NSString *text = [ctx.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([tag isEqualToString:@"th"]) {
        [table.header addObject:text];
        [table.headerStyles addObject:ctx.style ?: [AKStyle new]];
    } else if ([tag isEqualToString:@"td"]) {
        if (table.currentRow) [table.currentRow addObject:text];
    } else if ([tag isEqualToString:@"tr"]) {
        if (table.currentRow.count > 0) [table.tableRows addObject:[table.currentRow copy]];
        table.currentRow = [NSMutableArray array];
    } else if ([tag isEqualToString:@"table"]) {
        [self ak_finishTable:table];
    }
}

- (void)ak_finishTable:(AKCtx *)ctx {
    NSScrollView *sv = (NSScrollView *)ctx.host;
    NSTableView *tv = ctx.tableView;

    NSArray<NSString *> *header = (ctx.header.count > 0) ? ctx.header : nil;
    NSInteger n = (NSInteger)header.count;
    if (n == 0 && ctx.tableRows.count > 0) n = (NSInteger)ctx.tableRows.firstObject.count;
    if (n == 0) n = 1;

    for (NSInteger i = 0; i < n; i++) {
        // Identifier = the <th> title when present (controllers match columns
        // by identifier), else a stable generated name.
        NSString *ident = (header && i < (NSInteger)header.count && header[i].length > 0)
            ? header[i]
            : [NSString stringWithFormat:@"ak.col%ld", (long)(i + 1)];
        NSTableColumn *col = [[NSTableColumn alloc]
            initWithIdentifier:ident];
        col.title = (header && i < (NSInteger)header.count) ? header[i]
            : [NSString stringWithFormat:@"Column %ld", (long)(i + 1)];
        AKStyle *cs = (i < (NSInteger)ctx.headerStyles.count) ? ctx.headerStyles[i] : nil;
        if (cs) {
            // Column prototype from the <th> cell's CSS (font, color, width).
            if ([col.dataCell isKindOfClass:NSTextFieldCell.class]) {
                NSTextFieldCell *cell = (NSTextFieldCell *)col.dataCell;
                NSFont *font = [cs ak_font];
                if (font) cell.font = font;
                if (cs.textColor) cell.textColor = cs.textColor;
            }
            if (cs.hasWidth) {
                col.width = cs.width;
                col.minWidth = MIN(40, cs.width / 2);
            } else {
                col.width = 100;
            }
        } else {
            col.width = 100;
        }
        [tv addTableColumn:col];
    }

    if (ctx.wantsOwnerDataSource) {
        if (self.owner && [self.owner respondsToSelector:@selector(numberOfRowsInTableView:)]) {
            tv.dataSource = self.owner;
        } else {
            NSLog(@"AppKitty: data-datasource on <table> but the owner does not implement "
                  @"numberOfRowsInTableView: — the table will be empty");
        }
    } else if (ctx.tableRows.count > 0) {
        // Static mode: feed the table from the HTML rows.
        AKTableDataSource *src = [[AKTableDataSource alloc] initWithRows:ctx.tableRows];
        tv.dataSource = src;
        // dataSource is not retaining — keep the source alive on the scroll view.
        objc_setAssociatedObject(sv, kAKTableSourceKey, src, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (ctx.wantsOwnerDelegate && self.owner) tv.delegate = self.owner;

    // The header was created 0×0 before the columns existed; give it its
    // height now (it keeps the width via the table's auto-layout of the
    // header strip).
    if ([tv.headerView isKindOfClass:NSTableHeaderView.class]) {
        NSTableHeaderView *hv = (NSTableHeaderView *)tv.headerView;
        hv.frameSize = NSMakeSize(MAX(hv.frame.size.width, 100), 24);
    }
}

#pragma mark - Owner bindings (data-outlet / data-action)

// Binding attributes use the unified `data-` names (HTML5-valid custom
// attributes): data-outlet="<ivar>" and data-action="<selector>:").
- (void)ak_bindAttributes:(NSDictionary<NSString *, NSString *> *)a toView:(NSView *)v {
    if (!self.owner) return;

    NSString *outlet = a[@"data-outlet"];
    if (outlet.length > 0) {
        SEL setter = NSSelectorFromString(
            [NSString stringWithFormat:@"set%@%@:", [outlet substringToIndex:1].uppercaseString, [outlet substringFromIndex:1]]);
        if ([self.owner respondsToSelector:setter]) {
            // A <table> binds to the NSTableView inside its scroll-view wrapper.
            id target = v;
            if ([v isKindOfClass:NSScrollView.class]) {
                id doc = [(NSScrollView *)v documentView];
                if ([doc isKindOfClass:NSTableView.class]) target = doc;
            }
            @try {
                [self.owner setValue:target forKey:outlet];
            } @catch (NSException *e) {
                NSLog(@"AppKitty: outlet binding failed for '%@': %@", outlet, e.reason);
            }
        } else {
            NSLog(@"AppKitty: owner has no outlet '%@'", outlet);
        }
    }

    NSString *action = a[@"data-action"];
    BOOL bound = NO;
    if (action.length > 0) {
        SEL sel = NSSelectorFromString(action);
        if ([self.owner respondsToSelector:sel]) {
            if ([v isKindOfClass:NSControl.class]) {
                ((NSControl *)v).target = self.owner;
                ((NSControl *)v).action = sel;
                bound = YES;
            } else {
                NSLog(@"AppKitty: action='%@' on <%@> is not bindable (only controls are supported)",
                      action, NSStringFromClass([v class]));
            }
        } else {
            NSLog(@"AppKitty: action='%@' is not implemented by %@ — the control will do nothing on click",
                  action, NSStringFromClass([self.owner class]));
        }
    }

    // <a href="..."> (or any control with an href) without a bound action:
    // open the URL in the default browser.
    if (!bound && a[@"href"].length > 0 && [v isKindOfClass:NSControl.class]) {
        AKLinkTarget *lt = [AKLinkTarget new];
        lt.urlString = a[@"href"];
        ((NSControl *)v).target = lt;
        ((NSControl *)v).action = @selector(open:);
        objc_setAssociatedObject(v, kAKLinkKey, lt, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - Layout (vertical flow for block children, single line for inline)

- (BOOL)ak_hostFlowsVertically:(NSView *)host {
    for (NSView *child in [host subviews]) {
        if ([child isKindOfClass:NSBox.class]) return YES;
        if (objc_getAssociatedObject(child, kAKBlockViewKey)) return YES;
    }
    return NO;
}

- (CGFloat)ak_layoutInlineHost:(NSView *)host style:(AKStyle *)s {
    // Single line, left to right. Simplification: every element gets a fixed
    // left margin (its CSS margin, or a default 8px gap) and is
    // non-resizable — no WidthSizable masks, no re-layout on window resize.
    CGFloat x = s.paddingLeft;
    CGFloat top = s.paddingTop;
    CGFloat maxH = 0;
    BOOL first = YES;
    for (NSView *child in [host subviews]) {
        AKStyle *cs = [self ak_styleOf:child];
        if (!cs) continue;

        if ([child isKindOfClass:NSControl.class]) {
            [(NSControl *)child sizeToFit];
        }
        NSSize fit = AKControlFit(child);
        CGFloat w = cs.hasWidth ? cs.width : fit.width + AKButtonPadX(child, cs);
        if (cs.hasMaxWidth) w = MIN(w, cs.maxWidth);
        CGFloat h = cs.hasHeight ? cs.height : MAX(fit.height, cs.fontSize + cs.paddingTop + cs.paddingBottom + 4);
        CGFloat eh = AKEditableFieldHeight(child, cs, fit);
        if (eh > 0) h = eh;
        if ([child isKindOfClass:NSImageView.class]) {
            if (!cs.hasWidth && !cs.hasHeight) {
                NSImage *img = [(NSImageView *)child image];
                if (img && img.size.width > 0) { w = img.size.width; h = img.size.height; }
            }
            if (w <= 0 || h <= 0) { w = 100; h = 100; }
        }
        child.frameSize = NSMakeSize(w, h);

        CGFloat leftMargin = first ? 0 : (cs.marginLeft > 0 ? cs.marginLeft : 8.0);
        CGFloat marginTop = cs.marginTop > 0 ? cs.marginTop : 0;
        child.frameOrigin = NSMakePoint(x + leftMargin, top + marginTop);
        x += leftMargin + w + (cs.marginRight > 0 ? cs.marginRight : 0);
        maxH = MAX(maxH, h + marginTop + (cs.marginBottom > 0 ? cs.marginBottom : 0));
        first = NO;

        // Fixed size, pinned top-left; recorded (not applied) like the
        // vertical layout, and applied in the single final pass.
        objc_setAssociatedObject(child, kAKPendingMaskKey,
                                 @(NSViewMaxXMargin | NSViewMaxYMargin),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.pendingMaskViews addObject:child];
    }
    return top + maxH + s.paddingBottom;
}

/// Shrink-to-fit width of a flex-row item (boxes: widest child + padding).
- (CGFloat)ak_naturalWidth:(NSView *)child cs:(AKStyle *)cs {
    if ([child isKindOfClass:NSScrollView.class]) return cs.hasWidth ? cs.width : 300;
    if ([child isKindOfClass:NSBox.class]) {
        NSView *chost = [self ak_contentHost:child];
        if (cs.isFlex && !cs.flexDirectionColumn) {
            // Flex ROW: natural width is the SUM of the items plus the gaps
            // (the max-of-children rule below is for column/vertical boxes).
            CGFloat sum = 0;
            NSUInteger n = 0;
            for (NSView *c in [chost subviews]) {
                AKStyle *ccs = [self ak_styleOf:c];
                if (!ccs) continue;
                sum += [self ak_naturalWidth:c cs:ccs];
                n++;
            }
            if (n > 1) sum += cs.gap * (n - 1);
            return sum + cs.paddingLeft + cs.paddingRight + (cs.borderWidth > 0 ? 2 * cs.borderWidth : 0);
        }
        CGFloat maxChild = 0;
        for (NSView *c in [chost subviews]) {
            AKStyle *ccs = [self ak_styleOf:c];
            if (ccs) maxChild = MAX(maxChild, [self ak_naturalWidth:c cs:ccs]);
        }
        return maxChild + cs.paddingLeft + cs.paddingRight + (cs.borderWidth > 0 ? 2 * cs.borderWidth : 0);
    }
    NSSize fit = AKControlFit(child);
    if (cs.hasWidth) return cs.width;
    if ([child isKindOfClass:NSImageView.class]) {
        NSImage *img = [(NSImageView *)child image];
        if (img && img.size.width > 0) return img.size.width;
    }
    return MAX(10, fit.width + AKButtonPadX(child, cs));
}

/// Shared sizing for vertical / flex-column items (NSBox recurses).
// Reserved default height for a <table> when CSS gives no height:
// header + N rows, clamped to a sensible band (the scroll view keeps it
// stable on resize — no re-layout).
- (CGFloat)ak_defaultTableHeight:(NSView *)child {
    if (![child isKindOfClass:NSScrollView.class]) return 140;
    NSTableView *tv = (NSTableView *)[(NSScrollView *)child documentView];
    if (![tv isKindOfClass:NSTableView.class] || !tv.dataSource) return 140;
    NSInteger rows = [tv numberOfRows];
    if (rows < 1) rows = 4;
    return MIN(240, MAX(120, 30 + tv.rowHeight * rows + 6));
}

- (NSSize)ak_measureVerticalChild:(NSView *)child cs:(AKStyle *)cs contentWidth:(CGFloat)contentW fixedAncestor:(BOOL)fixed {
    if ([child isKindOfClass:NSScrollView.class]) {
        CGFloat w = cs.hasWidth ? cs.width : MAX(10, contentW - cs.marginLeft - cs.marginRight);
        CGFloat h = cs.hasHeight ? cs.height : [self ak_defaultTableHeight:child];
        child.frameSize = NSMakeSize(w, h);
        return NSMakeSize(w, h);
    }
    if ([child isKindOfClass:NSBox.class]) {
        CGFloat w = cs.hasWidth ? cs.width : MAX(0, contentW - cs.marginLeft - cs.marginRight);
        if (cs.hasMaxWidth) w = MIN(w, cs.maxWidth);
        child.frameSize = NSMakeSize(w, 0);
        NSView *chost = [self ak_contentHost:child];
        CGFloat innerW = w - cs.paddingLeft - cs.paddingRight;
        CGFloat h = [self ak_layoutHost:chost style:cs contentWidth:innerW fixedAncestor:(fixed || cs.hasWidth)];
        h += (cs.borderWidth > 0 ? 2 * cs.borderWidth : 0);
        h = MAX(h, cs.hasHeight ? cs.height : 0);  // explicit height wins (e.g. <hr>)
        child.frameSize = NSMakeSize(w, h);
        return NSMakeSize(w, h);
    }
    if ([child isKindOfClass:NSControl.class]) {
        [(NSControl *)child sizeToFit];
    }
    NSSize fit = AKControlFit(child);
    // Labels are block-level: start at the container's available
    // width (minus margins) so the WidthSizable mask can then shrink
    // or grow them purely via autoresizing — no re-layout needed.
    // (Editable fields marked block-level — <textarea> — count as labels.)
    BOOL isLabel = [child isKindOfClass:NSTextField.class]
        && (![(NSTextField *)child isEditable] || objc_getAssociatedObject(child, kAKBlockViewKey));
    CGFloat w;
    CGFloat buttonPadX = AKButtonPadX(child, cs);
    if (cs.hasWidth) w = cs.width;
    else if (isLabel && cs.whiteSpaceNowrap) w = MAX(10, fit.width);  // natural width, no wrap
    else if (isLabel) w = MAX(10, contentW - cs.marginLeft - cs.marginRight);
    else w = cs.positionAbsolute ? fit.width + buttonPadX : MIN(fit.width + buttonPadX, MAX(10, contentW - cs.marginLeft - cs.marginRight));
    if (cs.hasMaxWidth) w = MIN(w, cs.maxWidth);
    CGFloat h;
    if (cs.hasHeight) h = cs.height;
    else {
        CGFloat eh = AKEditableFieldHeight(child, cs, fit);
        h = eh > 0 ? eh : MAX(fit.height, cs.fontSize + cs.paddingTop + cs.paddingBottom + 4);
    }
    if (isLabel && !cs.hasHeight && !cs.whiteSpaceNowrap) {
        // Wrapped height: let the cell measure itself at the target width.
        NSSize need = [((NSTextField *)child).cell
                       cellSizeForBounds:NSMakeRect(0, 0, w, CGFLOAT_MAX)];
        if (need.height > h) h = need.height;
    }
    if ([child isKindOfClass:NSImageView.class]) {
        if (!cs.hasWidth && !cs.hasHeight) {
            NSImage *img = [(NSImageView *)child image];
            if (img && img.size.width > 0) { w = img.size.width; h = img.size.height; }
        }
        if (w <= 0 || h <= 0) { w = 100; h = 100; }
    }
    child.frameSize = NSMakeSize(w, h);
    return NSMakeSize(w, h);
}

/// Sizing for flex-row items: natural (shrink-to-fit) width, no wrapping.
- (NSSize)ak_measureRowItem:(NSView *)child cs:(AKStyle *)cs contentWidth:(CGFloat)contentW fixedAncestor:(BOOL)fixed {
    if ([child isKindOfClass:NSScrollView.class]) {
        CGFloat w = cs.hasWidth ? cs.width : 300;
        CGFloat h = cs.hasHeight ? cs.height : [self ak_defaultTableHeight:child];
        child.frameSize = NSMakeSize(w, h);
        return NSMakeSize(w, h);
    }
    if ([child isKindOfClass:NSBox.class]) {
        CGFloat w = cs.hasWidth ? cs.width : [self ak_naturalWidth:child cs:cs];
        w = MIN(w, MAX(10, contentW - cs.marginLeft - cs.marginRight));
        child.frameSize = NSMakeSize(w, 0);
        NSView *chost = [self ak_contentHost:child];
        CGFloat innerW = w - cs.paddingLeft - cs.paddingRight;
        CGFloat h = [self ak_layoutHost:chost style:cs contentWidth:innerW fixedAncestor:(fixed || cs.hasWidth)];
        h += (cs.borderWidth > 0 ? 2 * cs.borderWidth : 0);
        // An explicit height wins (e.g. the app shell's fixed content column,
        // which starts empty and gets pages injected into it later).
        h = MAX(h, cs.hasHeight ? cs.height : 0);
        child.frameSize = NSMakeSize(w, h);
        return NSMakeSize(w, h);
    }
    if ([child isKindOfClass:NSControl.class]) {
        [(NSControl *)child sizeToFit];
    }
    NSSize fit = AKControlFit(child);
    CGFloat w = cs.hasWidth ? cs.width : fit.width + AKButtonPadX(child, cs);
    if (cs.hasMaxWidth) w = MIN(w, cs.maxWidth);
    CGFloat h = cs.hasHeight ? cs.height : MAX(fit.height, cs.fontSize + cs.paddingTop + cs.paddingBottom + 4);
    CGFloat eh = AKEditableFieldHeight(child, cs, fit);
    if (eh > 0) h = eh;
    if ([child isKindOfClass:NSImageView.class]) {
        if (!cs.hasWidth && !cs.hasHeight) {
            NSImage *img = [(NSImageView *)child image];
            if (img && img.size.width > 0) { w = img.size.width; h = img.size.height; }
        }
        if (w <= 0 || h <= 0) { w = 100; h = 100; }
    }
    child.frameSize = NSMakeSize(w, h);
    return NSMakeSize(w, h);
}

#pragma mark - Flexbox (display: flex)
//
// Supported subset: flex-direction row|column, justify-content
// flex-start|center|flex-end|space-between, align-items
// flex-start|center|flex-end (stretch is the implicit default), gap,
// flex-wrap: wrap (multi-line rows; each line is justified and
// cross-aligned on its own). Not supported: flex-grow, reverse directions,
// flex-basis, column wrapping, align-content.

- (CGFloat)ak_layoutFlexRow:(NSView *)host style:(AKStyle *)s contentWidth:(CGFloat)contentW fixedAncestor:(BOOL)fixed {
    NSArray *subs = [host subviews];
    NSEdgeInsets (^marginsAt)(NSUInteger) = ^(NSUInteger k) {
        AKStyle *cs = [self ak_styleOf:subs[k]];
        return cs ? NSEdgeInsetsMake(cs.marginTop, cs.marginLeft, cs.marginBottom, cs.marginRight)
                  : NSEdgeInsetsZero;
    };
    // Pass 1: measure every item (including its margins as part of its outer box).
    NSMutableArray *sizes = [NSMutableArray array];
    CGFloat itemsW = 0, maxOuterH = 0;
    NSUInteger n = 0;
    for (NSUInteger k = 0; k < subs.count; k++) {
        NSView *child = subs[k];
        AKStyle *cs = [self ak_styleOf:child];
        if (!cs) { [sizes addObject:[NSNull null]]; continue; }
        NSSize sz = [self ak_measureRowItem:child cs:cs contentWidth:contentW fixedAncestor:fixed];
        NSEdgeInsets m = marginsAt(k);
        [sizes addObject:[NSValue valueWithSize:sz]];
        itemsW += sz.width + m.left + m.right;
        maxOuterH = MAX(maxOuterH, sz.height + m.top + m.bottom);
        n++;
    }
    if (n == 0) return s.paddingTop + s.paddingBottom;

    CGFloat gap = s.gap;  // CSS default: 0 (matches flex-column)
    CGFloat avail = MAX(0, contentW - s.paddingLeft - s.paddingRight);

    // flex-wrap: wrap — pack items into lines that fit the available width;
    // each line is justified and cross-aligned on its own (CSS semantics).
    // Wrapping replaces the shrink heuristic below. (wrap-reverse, column
    // wrapping and align-content are not implemented.)
    if (s.flexWrap) {
        NSMutableArray<NSMutableArray<NSNumber *> *> *lines = [NSMutableArray array];
        NSMutableArray<NSNumber *> *cur = [NSMutableArray array];
        CGFloat curW = 0;
        for (NSUInteger k = 0; k < sizes.count; k++) {
            if (sizes[k] == [NSNull null]) continue;
            NSSize sz = [(NSValue *)sizes[k] sizeValue];
            NSEdgeInsets m = marginsAt(k);
            CGFloat outerW = sz.width + m.left + m.right;
            if (cur.count > 0 && curW + gap + outerW > avail) {
                [lines addObject:cur];
                cur = [NSMutableArray array];
                curW = 0;
            }
            [cur addObject:@(k)];
            curW += (cur.count > 1 ? gap : 0) + outerW;
        }
        if (cur.count > 0) [lines addObject:cur];

        AKAlignItems align = s.hasAlignItems ? s.alignItems : AKAlignFlexStart;
        CGFloat y = s.paddingTop;
        for (NSArray<NSNumber *> *line in lines) {
            CGFloat itemsSum = 0, lineH = 0;
            for (NSNumber *k in line) {
                NSSize sz = [(NSValue *)sizes[k.integerValue] sizeValue];
                NSEdgeInsets m = marginsAt(k.integerValue);
                itemsSum += sz.width + m.left + m.right;
                lineH = MAX(lineH, sz.height + m.top + m.bottom);
            }
            // Per-line justify-content (same rules as the single-line path).
            CGFloat free = contentW - itemsSum - gap * (line.count - 1);
            CGFloat x = s.paddingLeft, between = gap;
            switch (s.justifyContent) {
                case AKJustifyFlexStart:  x = s.paddingLeft; break;
                case AKJustifyCenter:     x = s.paddingLeft + MAX(0, free * 0.5); break;
                case AKJustifyFlexEnd:    x = s.paddingLeft + MAX(0, free); break;
                case AKJustifySpaceBetween:
                    x = s.paddingLeft;
                    if (line.count > 1) between = gap + MAX(0, free / (line.count - 1));
                    break;
            }
            for (NSNumber *k in line) {
                NSView *child = subs[k.integerValue];
                NSSize sz = [(NSValue *)sizes[k.integerValue] sizeValue];
                NSEdgeInsets m = marginsAt(k.integerValue);
                CGFloat outerH = sz.height + m.top + m.bottom;
                CGFloat dy;
                switch (align) {
                    case AKAlignFlexStart: dy = 0; break;
                    case AKAlignCenter:    dy = (lineH - outerH) * 0.5; break;
                    case AKAlignFlexEnd:   dy = lineH - outerH; break;
                }
                child.frameOrigin = NSMakePoint(x + m.left, y + m.top + dy);
                objc_setAssociatedObject(child, kAKPendingMaskKey,
                                         @(NSViewMaxXMargin | NSViewMaxYMargin),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [self.pendingMaskViews addObject:child];
                x += sz.width + m.left + m.right + between;
            }
            y += lineH + gap;   // gap doubles as the line spacing (row-gap)
        }
        return y - gap + s.paddingBottom;
    }

    // Flex-shrink approximation: if the row is wider than the available
    // width, shrink the widest wrappable label so it fits (it wraps).
    if (itemsW + gap * (n - 1) > avail) {
        NSUInteger victim = NSNotFound;
        CGFloat victimW = 0;
        for (NSUInteger k = 0; k < sizes.count; k++) {
            AKStyle *cs = [self ak_styleOf:subs[k]];
            if (!cs || cs.hasWidth) continue;
            if (![subs[k] isKindOfClass:NSTextField.class]) continue;
            if ([(NSTextField *)subs[k] isEditable]) continue;
            CGFloat w = [(NSValue *)sizes[k] sizeValue].width;
            if (victim == NSNotFound || w > victimW) { victim = k; victimW = w; }
        }
        if (victim != NSNotFound) {
            NSView *child = subs[victim];
            AKStyle *cs = [self ak_styleOf:child];
            NSEdgeInsets m = marginsAt(victim);
            NSSize old = [(NSValue *)sizes[victim] sizeValue];
            CGFloat newW = MAX(24, old.width - (itemsW + gap * (n - 1) - avail));
            NSSize need = [((NSTextField *)child).cell
                           cellSizeForBounds:NSMakeRect(0, 0, newW, CGFLOAT_MAX)];
            CGFloat newH = MAX(need.height, cs.fontSize + cs.paddingTop + cs.paddingBottom + 4);
            ((NSTextField *)child).frameSize = NSMakeSize(newW, newH);
            sizes[victim] = [NSValue valueWithSize:NSMakeSize(newW, newH)];
            itemsW = itemsW - old.width + newW;
            maxOuterH = MAX(maxOuterH, newH + m.top + m.bottom);
        }
    }

    // Main axis: starting x + spacing, per justify-content.
    CGFloat free = contentW - itemsW - gap * (n - 1);
    CGFloat x0 = s.paddingLeft, between = gap;
    switch (s.justifyContent) {
        case AKJustifyFlexStart:  x0 = s.paddingLeft; break;
        case AKJustifyCenter:     x0 = s.paddingLeft + MAX(0, free * 0.5); break;
        case AKJustifyFlexEnd:    x0 = s.paddingLeft + MAX(0, free); break;
        case AKJustifySpaceBetween:
            x0 = s.paddingLeft;
            if (n > 1) between = gap + MAX(0, free / (n - 1));
            break;
    }

    // Cross axis: vertical alignment of each item's margin box.
    AKAlignItems align = s.hasAlignItems ? s.alignItems : AKAlignFlexStart;
    CGFloat x = x0;
    NSUInteger i = 0;
    for (NSView *child in [host subviews]) {
        id entry = sizes[i];
        if (entry == [NSNull null]) { i++; continue; }
        NSSize sz = [(NSValue *)entry sizeValue];
        NSEdgeInsets m = marginsAt(i);
        i++;
        CGFloat outerH = sz.height + m.top + m.bottom;
        CGFloat dy;
        switch (align) {
            case AKAlignFlexStart: dy = 0; break;
            case AKAlignCenter:    dy = (maxOuterH - outerH) * 0.5; break;
            case AKAlignFlexEnd:   dy = maxOuterH - outerH; break;
        }
        child.frameOrigin = NSMakePoint(x + m.left, s.paddingTop + m.top + dy);
        // Fixed size, pinned top-left; recorded and applied in the final pass.
        objc_setAssociatedObject(child, kAKPendingMaskKey,
                                 @(NSViewMaxXMargin | NSViewMaxYMargin),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.pendingMaskViews addObject:child];
        x += sz.width + m.left + m.right + between;
    }
    return s.paddingTop + maxOuterH + s.paddingBottom;
}

- (CGFloat)ak_layoutFlexColumn:(NSView *)host style:(AKStyle *)s contentWidth:(CGFloat)contentW fixedAncestor:(BOOL)fixed {
    AKAlignItems align = s.hasAlignItems ? s.alignItems : AKAlignFlexStart;

    // Pass 1: size every item. Blocks (boxes, and labels when align is the
    // default stretch) fill the width; labels under center/flex-end shrink
    // to their natural width so they can be aligned on the cross axis.
    NSMutableArray *sizes = [NSMutableArray array];
    NSMutableArray *natural = [NSMutableArray array]; // BOOL per child
    CGFloat totalH = 0;
    NSUInteger n = 0;
    for (NSView *child in [host subviews]) {
        AKStyle *cs = [self ak_styleOf:child];
        if (!cs) { [sizes addObject:[NSNull null]]; [natural addObject:@(NO)]; continue; }
        BOOL label = [child isKindOfClass:NSTextField.class]
            && (![(NSTextField *)child isEditable] || objc_getAssociatedObject(child, kAKBlockViewKey));
        BOOL shrink = label && (align == AKAlignCenter || align == AKAlignFlexEnd);
        NSSize sz = shrink
            ? [self ak_measureRowItem:child cs:cs contentWidth:contentW fixedAncestor:fixed]
            : [self ak_measureVerticalChild:child cs:cs contentWidth:contentW fixedAncestor:fixed];
        [sizes addObject:[NSValue valueWithSize:sz]];
        [natural addObject:@(shrink)];
        totalH += sz.height;
        n++;
    }
    if (n == 0) return s.paddingTop + s.paddingBottom;

    CGFloat gap = s.gap;  // flex: no implicit gap (CSS gap: 0)
    CGFloat contentH = totalH + gap * (n - 1);

    // Main axis: vertical start + spacing per justify-content. Free space
    // only exists when the container declares an explicit height.
    CGFloat y0 = s.paddingTop, between = gap;
    if (s.hasHeight) {
        CGFloat availH = s.height - s.paddingTop - s.paddingBottom;
        switch (s.justifyContent) {
            case AKJustifyFlexStart:  y0 = s.paddingTop; break;
            case AKJustifyCenter:     y0 = s.paddingTop + MAX(0, (availH - contentH) * 0.5); break;
            case AKJustifyFlexEnd:    y0 = s.paddingTop + MAX(0, availH - contentH); break;
            case AKJustifySpaceBetween:
                y0 = s.paddingTop;
                if (n > 1) between = MAX(0, (availH - totalH) / (n - 1));
                break;
        }
    }

    // Cross axis: block-level items stretch (default); natural-width items
    // honor align-items.
    CGFloat y = y0;
    NSUInteger i = 0;
    for (NSView *child in [host subviews]) {
        id entry = sizes[i];
        BOOL isNatural = [natural[i] boolValue];
        i++;
        if (entry == [NSNull null]) continue;
        NSSize sz = [(NSValue *)entry sizeValue];
        AKStyle *cs = [self ak_styleOf:child];
        BOOL block = [child isKindOfClass:NSBox.class] ||
                     ([child isKindOfClass:NSTextField.class]
                      && (![(NSTextField *)child isEditable] || objc_getAssociatedObject(child, kAKBlockViewKey))
                      && !isNatural);
        CGFloat x;
        if (block || align == AKAlignFlexStart) {
            x = s.paddingLeft + (cs.marginLeft > 0 ? cs.marginLeft : 0);
        } else if (align == AKAlignCenter) {
            x = s.paddingLeft + MAX(0, (contentW - sz.width) * 0.5);
        } else {
            x = s.paddingLeft + MAX(0, contentW - sz.width);
        }
        child.frameOrigin = NSMakePoint(x, y + (cs.marginTop > 0 ? cs.marginTop : 0));
        // Blocks stretch horizontally; natural-width items stay pinned.
        NSUInteger mask = block ? (NSViewWidthSizable | NSViewMaxYMargin)
                               : (NSViewMaxXMargin | NSViewMaxYMargin);
        objc_setAssociatedObject(child, kAKPendingMaskKey, @(mask), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.pendingMaskViews addObject:child];
        y += sz.height + (cs.marginBottom > 0 ? cs.marginBottom : 0) + between;
    }
    return y + s.paddingBottom;
}

- (CGFloat)ak_layoutHost:(NSView *)host style:(AKStyle *)s contentWidth:(CGFloat)contentW fixedAncestor:(BOOL)fixed {
    if (s.isFlex) {
        return s.flexDirectionColumn
            ? [self ak_layoutFlexColumn:host style:s contentWidth:contentW fixedAncestor:fixed]
            : [self ak_layoutFlexRow:host style:s contentWidth:contentW fixedAncestor:fixed];
    }
    if (![self ak_hostFlowsVertically:host]) {
        return [self ak_layoutInlineHost:host style:s];
    }

    CGFloat x0 = s.paddingLeft;
    CGFloat y = s.paddingTop;
    for (NSView *child in [host subviews]) {
        AKStyle *cs = [self ak_styleOf:child];
        if (!cs) continue;

        NSSize sz = [self ak_measureVerticalChild:child cs:cs contentWidth:contentW fixedAncestor:fixed];
        CGFloat w = sz.width, h = sz.height;

        if (cs.positionAbsolute && (cs.hasTop || cs.hasLeft)) {
            child.frameOrigin = NSMakePoint(cs.hasLeft ? cs.left : x0, cs.hasTop ? cs.top : y);
        } else {
            child.frameOrigin = NSMakePoint(x0 + cs.marginLeft, y + cs.marginTop);
            y += cs.marginTop + h + cs.marginBottom;
        }
        // Autoresizing: an element may only stretch if it has no explicit
        // width AND no ancestor that fixes the available width. Fixed-size
        // elements (buttons, images, explicit CSS width, or anything inside a
        // fixed-width container) stay put and remain pinned top-left in the
        // flipped coordinate space (flexible bottom margin).
        //
        // The mask is recorded, not applied: NSBox resizes its contentView
        // once the box reaches its final size, and autoresizing is
        // delta-based, so a mask active at that moment would be stretched by
        // the delta. Apply everything in one pass after layout (see
        // parserDidEndDocument:).
        BOOL childFixed = fixed || cs.hasWidth;
        NSUInteger mask;
        if ([child isKindOfClass:NSButton.class] || [child isKindOfClass:NSImageView.class] || childFixed) {
            mask = NSViewMaxXMargin | NSViewMaxYMargin;
        } else {
            mask = NSViewWidthSizable | NSViewMaxYMargin;
        }
        objc_setAssociatedObject(child, kAKPendingMaskKey, @(mask), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self.pendingMaskViews addObject:child];
    }
    return y + s.paddingBottom;
}

#pragma mark - Autoresizing (applied once, after the tree is final-sized)

/// Re-layout pass for the current root size: re-measure everything (wrapped
/// label heights, flex rows, container heights) and reset the root's height.
/// The autoresizing masks are re-asserted so later window resizes delta from
/// the new frames, exactly as after the initial layout.
/// Re-resolve every styled element from the CURRENT stylesheets (registry
/// sheets, <link>/<style> rules, inline styles) and re-apply it — the style
/// half of -[NSViewController(AppKitty) ak_relayout]. Structural properties
/// (display:none, overflow:scroll, min-width/height) are NOT re-evaluated:
/// they describe how the tree was built, not how it looks.
- (void)ak_restyleRoot:(NSView *)root {
    [self ak_sheetChanged];
    [self ak_restyleInView:root];
}

- (void)ak_restyleInView:(NSView *)view {
    AKElementMeta *m = (AKElementMeta *)objc_getAssociatedObject(view, kAKMetaKey);
    if (m) {
        AKStyle *s = [self.sheet ak_styleForTag:m.tag id:m.elementId classes:m.classes
                                 ancestorTokens:m.ancestorTokens] ?: [AKStyle new];
        [s ak_mergeFrom:[AKStyle ak_styleFromInlineCSS:m.inlineCSS]];
        [self ak_applyStyle:s toView:view];
    }
    for (NSView *sub in [view.subviews copy]) [self ak_restyleInView:sub];
}

- (void)ak_relayoutRoot:(NSView *)root {
    if (![root isKindOfClass:NSBox.class]) return;
    AKStyle *rs = [self ak_styleOf:root];
    if (!rs) return;
    [self.pendingMaskViews removeAllObjects];
    CGFloat rootW = MAX(10.0, root.frame.size.width);
    CGFloat contentW = rootW - rs.paddingLeft - rs.paddingRight;
    NSView *host = [self ak_contentHost:root];
    CGFloat h = [self ak_layoutHost:host style:rs contentWidth:contentW fixedAncestor:NO];
    if (rs.borderWidth > 0) h += 2 * rs.borderWidth;
    root.frame = NSMakeRect(root.frame.origin.x, root.frame.origin.y, rootW, h);
    [self ak_applyPendingMasks];
    [self ak_syncGradientLayersIn:root];
}

- (void)ak_applyPendingMasks {
    for (NSView *v in self.pendingMaskViews) {
        NSNumber *mask = (NSNumber *)objc_getAssociatedObject(v, kAKPendingMaskKey);
        if (mask) v.autoresizingMask = mask.unsignedIntegerValue;
    }
}

@end
