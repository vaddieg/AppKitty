# AppKitty is an extension to Cocoa/AppKit framework 
designed as a replacement for XIB files

## Functionality
AppKitty parses HTML and CSS (reasonable subset of it) to create an equivalent
hierarchy of NSViews and NSControls, which are then rendered using the standard
AppKit layout system. Elements can be accessed from the code by their id.

## Architecture
1. AppKitty uses Objective-C categories to extend the functionality of NSViewController
class: -[NSViewController initWithHTML:]
2. `objc_getAssociatedObject` and `objc_setAssociatedObject` are used to attach
   an element-by-id dictionary to `NSViewController` instances without subclassing.
3. `-[AKParser ak_loadHTML:owner:error:]` returns the root-level `NSView` object.
   The owner is normally an `NSViewController` instance. The parser fills the
   owner's element-by-id table and binds owner outlets/actions.
E.g. `IBOutlet NSButton *startButton` =>
`<button type="button" data-outlet="startButton">Start!</button>`;
`-(IBAction)closeWindow:(id)sender` =>
`<button type="button" data-action="closeWindow:">Close</button>`.
4. AKParser uses NSXMLParser (SAX approach), it loads referenced resources e.g. images when
needed, sets view frames and NSAutoresizingMask and constructs the view hierarchy on the fly

## Original proof-of-concept plan (historical)

The current API and supported elements are described in `README.md`; this is
the original plan, retained for context.
1. Test Cocoa application with a single NSViewController initialized with pivot HTML.
Actual layout can be probed in runtime and compared with expectations
2. For proof of concept it's enough to implement basic styling and basic tags like:
input, label, button, div, img
3. NSBox class is used for the bordered or filled shapes
