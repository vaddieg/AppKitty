#import "NSViewController+AppKitty.h"
#import "AKParser.h"
#import <objc/runtime.h>

static NSString * const kAKRootViewKey = @"ak.rootView";
static NSString * const kAKViewDidLoadKey = @"ak.viewDidLoadSent";
static IMP _akOriginalViewIMP = NULL;

// Element-by-id table: stored as an associated object on the view
// controller itself. AKParser writes it; the category reads it.
static NSString * const _AKElementByIdKey = @"ak.elementById";
const void *const AKElementByIdKey = (__bridge const void *)_AKElementByIdKey;

// Minimum content size (NSValue-wrapped NSSize): same ownership pattern.
static NSString * const _AKMinContentSizeKey = @"ak.minContentSize";
const void *const AKMinContentSizeKey = (__bridge const void *)_AKMinContentSizeKey;

@implementation NSViewController (AppKitty)

+ (void)load {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // Category methods are prepended to the class's method list, so the
        // LAST 'view' entry is the original NSViewController implementation.
        unsigned int count = 0;
        Method *methods = class_copyMethodList(self, &count);
        for (unsigned int i = 0; i < count; i++) {
            if (sel_isEqual(method_getName(methods[i]), @selector(view))) {
                _akOriginalViewIMP = method_getImplementation(methods[i]);
            }
        }
        free(methods);
    });
}

#pragma mark - Init

- (instancetype)initWithHTML:(NSString *)resourceName {
    self = [self init];
    if (self) {
        [self ak_loadHTMLResource:resourceName];
    }
    return self;
}

- (instancetype)initWithHTMLString:(NSString *)html {
    self = [self init];
    if (self) {
        [self ak_loadHTMLString:html];
    }
    return self;
}

#pragma mark - Loading

static const void *kAKParserKey = &kAKParserKey;

- (NSView *)ak_loadHTMLResource:(NSString *)resourceName {
    NSString *name = resourceName, *type = nil;
    NSRange dot = [resourceName rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"."]
                                                 options:NSBackwardsSearch];
    if (dot.location != NSNotFound) {
        name = [resourceName substringToIndex:dot.location];
        type = [resourceName substringFromIndex:dot.location + 1];
    }
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *path = type ? [bundle pathForResource:name ofType:type]
                         : [bundle pathForResource:name ofType:@"html"];
    if (!path) {
        NSLog(@"AppKitty: HTML resource '%@' not found in main bundle", resourceName);
        return nil;
    }
    return [self ak_loadHTMLFile:path];
}

- (NSView *)ak_loadHTMLFile:(NSString *)path {
    AKParser *parser = [AKParser new];
    NSView *view = [parser ak_loadHTMLFile:path owner:self error:NULL];
    if (view) {
        objc_setAssociatedObject(self, (__bridge const void *)kAKRootViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // Kept for -ak_relayout (the re-layout pass needs the parser's
        // layout machinery and the per-view styles).
        objc_setAssociatedObject(self, kAKParserKey, parser, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return view;
}

- (NSView *)ak_loadHTMLString:(NSString *)html {
    AKParser *parser = [AKParser new];
    NSView *view = [parser ak_loadHTML:html owner:self error:NULL];
    if (view) {
        objc_setAssociatedObject(self, (__bridge const void *)kAKRootViewKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(self, kAKParserKey, parser, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return view;
}

- (NSView *)ak_rootView {
    return (NSView *)objc_getAssociatedObject(self, (__bridge const void *)kAKRootViewKey);
}

#pragma mark - Element access

- (NSView *)ak_viewForId:(NSString *)elementId {
    return [self.ak_elementById objectForKey:elementId];
}

- (NSDictionary<NSString *, NSView *> *)ak_elementById {
    // Stored on the view controller itself (see AKElementByIdKey in
    // AKParser.h); no AKParser indirection needed.
    return (NSDictionary<NSString *, NSView *> *)objc_getAssociatedObject(self, AKElementByIdKey) ?: @{};
}

- (NSSize)ak_minimumContentSize {
    NSValue *v = (NSValue *)objc_getAssociatedObject(self, AKMinContentSizeKey);
    return v ? [v sizeValue] : NSZeroSize;
}

- (void)ak_relayout {
    NSView *root = [self ak_rootView];
    if (!root) return;
    AKParser *parser = (AKParser *)objc_getAssociatedObject(self, kAKParserKey);
    if (!parser) return;

    // Style refresh first (registry edits / theme swaps) over the FULL tree
    // (the scroll container included — body styles live there), then layout:
    // the re-style pass may change paddings, fonts and sizes, so it must run
    // before the layout block re-measures the tree.
    [parser ak_restyleRoot:root];

    // A scrollable page: the re-layout target is the scroll document.
    if ([root isKindOfClass:NSScrollView.class]) root = ((NSScrollView *)root).documentView;
    if (!root) return;

    // Weak capture: the block lives on the view tree, which the parser also
    // retains (elementById) — a strong capture would be a permanent cycle.
    __weak AKParser *wp = parser;
    objc_setAssociatedObject(root, AKRelayoutBlockKey, ^{
        if (wp) [wp ak_relayoutRoot:root];
    }, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Run the standard AppKit layout pass; AKBox.layout consumes the block.
    root.needsLayout = YES;
    [root layoutSubtreeIfNeeded];
}

#pragma mark - View override
// Category method wins at dispatch: serve the HTML-built view when present,
// otherwise fall back to the original NSViewController implementation.

- (NSView *)view {
    NSView *root = [self ak_rootView];
    if (root) {
        // AppKit normally invokes -viewDidLoad as part of its view-load
        // sequence; we pre-build the view, so trigger it exactly once here.
        if (!objc_getAssociatedObject(self, (__bridge const void *)kAKViewDidLoadKey)) {
            objc_setAssociatedObject(self, (__bridge const void *)kAKViewDidLoadKey,
                                     @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [self viewDidLoad];
        }
        return root;
    }
    if (_akOriginalViewIMP) {
        return ((NSView *(*)(id, SEL))_akOriginalViewIMP)(self, @selector(view));
    }
    return nil;
}

@end
