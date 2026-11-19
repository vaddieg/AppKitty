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

@end

NS_ASSUME_NONNULL_END
