#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// SAX-based HTML/CSS-to-NSView parser (see DRAFT.md).
///
/// AKParser builds an NSView/NSControl hierarchy from a (well-formed) HTML
/// document, applies referenced <link>/<style> rules and inline style
/// attributes, positions views with AppKit's frame system and:
///   - registers every element with an "id" in owner's elementById table
///   - binds elements with data-outlet="<ivar>" to owner's ivars (KVC)
///   - binds elements with data-action="<selector>:" to owner's IBActions
///
/// Elements include div and semantic block containers, label/span/p,
/// h1–h6, button, input (text/password/checkbox/radio and role=switch),
/// select/textarea, img, lists, and <table> (an NSTableView in an
/// NSScrollView; th = column prototypes, td rows = static data, or
/// data-datasource/data-delegate to feed it from the owner).
@interface AKParser : NSObject

/// Parse |html| (must be well-formed XML-compatible HTML).
/// |owner| is normally the NSViewController that will display the result.
- (nullable NSView *)ak_loadHTML:(NSString *)html
                           owner:(nullable id)owner
                           error:(NSError **)error;

/// Convenience: load an HTML file (paths relative to |baseURL|).
- (nullable NSView *)ak_loadHTMLFile:(NSString *)path
                              owner:(nullable id)owner
                              error:(NSError **)error;

/// Associated-object key under which the element-by-id table is attached to
/// the owner (normally the NSViewController). The key is owned by the
/// NSViewController (AppKitty) category, which reads the table directly;
/// AKParser only writes to it.
extern const void *const AKElementByIdKey;

/// Associated-object key under which the document's minimum content size
/// (an NSValue-wrapped NSSize from `body { min-width/min-height }`) is
/// attached to the owner. Zero size when the document declares none.
extern const void *const AKMinContentSizeKey;

/// Associated-object key under which a `^(void)` re-layout block is attached
/// to the root view. -[NSViewController(AppKitty) ak_relayout] installs the
/// block and runs the standard layout pass (needsLayout + layoutSubtreeIfNeeded);
/// AKBox.layout consumes it, re-running the HTML layout for the current size.
extern const void *const AKRelayoutBlockKey;

/// Re-run the HTML layout pass for |root|'s CURRENT size: recompute wrapped
/// label heights, flex rows, container heights, and set the root's final
/// height. Called by the category's ak_relayout (via the layout hook) — apps
/// normally don't call this directly.
- (void)ak_relayoutRoot:(NSView *)root;

/// Re-resolve every element's style from the current stylesheets (registry
/// sheets / <link> / <style> / inline) and re-apply it. Called by the
/// category's ak_relayout before the layout pass; structural CSS
/// (display:none, overflow, min-width/height) is not re-evaluated.
- (void)ak_restyleRoot:(NSView *)root;

/// Resize the `ak.gradient` CAGradientLayers inside |v| (and its subviews)
/// to their container's current frame — gradients are sized at parse time
/// (when containers are still 0×0) and re-synced at parse end; call this
/// after re-framing an already-parsed page (e.g. container injection).
- (void)ak_syncGradientLayersIn:(NSView *)v;

@end

NS_ASSUME_NONNULL_END
