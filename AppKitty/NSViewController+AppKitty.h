#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface NSViewController (AppKitty)

/// Initialize the controller and build its view hierarchy from a built-in
/// resource (e.g. @"pivot" or @"pivot.html") looked up in the main bundle
/// via the NSBundle API.
- (nullable instancetype)initWithHTML:(NSString *)resourceName;

/// Initialize the controller and build its view hierarchy from an HTML
/// string (useful for tests).
- (nullable instancetype)initWithHTMLString:(NSString *)html;

/// The view registered with the given element id (nil if not found).
- (nullable NSView *)ak_viewForId:(NSString *)elementId;

/// The full elementById table (id -> NSView).
- (NSDictionary<NSString *, NSView *> *)ak_elementById;

/// The document's minimum content size, declared in HTML as
/// `body { min-width: 480px; min-height: 400px; }`.
/// NSZeroSize when the document declares none. Apps typically adopt it:
///     window.contentMinSize = controller.ak_minimumContentSize;
- (NSSize)ak_minimumContentSize;

/// Re-run the HTML layout pass for the root view's CURRENT size.
///
/// The initial layout is computed once at parse time; afterwards, window
/// resizes are absorbed by autoresizing masks (widths stretch, text re-wraps,
/// but container heights are not recomputed). Call this when you want the
/// page re-measured at its present width — e.g. from windowDidResize: — and
/// the root (or its scroll-document) height is reset to fit the content.
///
/// Implemented through the standard NSView layout pass: the re-layout runs
/// inside AKBox.layout, triggered via needsLayout + layoutSubtreeIfNeeded.
- (void)ak_relayout;

/// Load an HTML resource INTO |container|, replacing whatever was injected
/// there before — the master-detail pattern: a shell page keeps a container
/// view (e.g. `id="contentHost" data-outlet="contentHost"`) and each sidebar
/// choice parses another page into it.
///
/// The page is laid out at parse time; give the container a fixed width (and
/// let content pages declare the same `min-width`) so no resize is needed.
/// Pages with `overflow-y: scroll` become the container's scrollable
/// document. Bindings (data-outlet / data-action / id) resolve against THIS
/// controller, like any other page.
///
/// Note: a restyle pass (theme swap) covers the shell's own tree; re-inject
/// the current screen after swapping palettes if the content should follow.
- (nullable NSView *)ak_loadHTML:(NSString *)resourceName intoView:(NSView *)container;

@end

NS_ASSUME_NONNULL_END
