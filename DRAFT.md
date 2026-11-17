# AppKitty is an extension to Cocoa/AppKit framework 
designed as a replacement for XIB files

## Functionality
AppKitty parses HTML and CSS (reasonable subset of it) to create an equivalent
hierarchy of NSViews and NSControls, which are then rendered using the standard
AppKit layout system. Elements can be accessed from the code by their id.

## Architecture
1. AppKitty uses Objective-C categories to extend the functionality of NSViewController
class: -[NSViewController initWithHTML:]
2. objc_getAssociatedObject and objc_setAssociatedObject are used to add the 
NSMutableDictionary *elementById member to NSViewController instances without subclassing
3. [AKParser loadHTML:owner:] returns the root-level NSView object. Owner is normally a
NSViewController instance. AKParser fills owner's "elementById" table, also binds owner's
ivars to HTML elements, and HTML active elements back to IBActions 
E.g. IBOutlet NSButton *startButton  => <button type="button" outlet="startButton">Start!</button>
-(IBAction)closeWindow:(id)sender => <button type="button" action="closeWindow:">Close</button>
4. AKParser uses NSXMLParser (SAX approach), it loads referenced resources e.g. images when
needed, sets view frames and NSAutoresizingMask and constructs the view hierarchy on the fly

## Draft implementation
1. Test Cocoa application with a single NSViewController initialized with pivot HTML.
Actual layout can be probed in runtime and compared with expectations
2. For proof of concept it's enough to implement basic styling and basic tags like:
input, label, button, div, img
3. NSBox class is used for the bordered or filled shapes
