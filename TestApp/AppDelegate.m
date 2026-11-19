#import "AppDelegate.h"
#import "TestViewController.h"
#import "NSViewController+AppKitty.h"

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    TestViewController *vc = [[TestViewController alloc] initWithHTML:@"web"];
    if (!vc.view) {
        NSLog(@"AppKitty Test: failed to build view from HTML");
        [NSApp terminate:nil];
        return;
    }
    self.controller = vc;

    // The document declares its minimum size: body { min-width; min-height }.
    NSSize minSize = vc.ak_minimumContentSize;
    if (minSize.width == 0 || minSize.height == 0) minSize = NSMakeSize(480, 400);

    NSRect frame = NSMakeRect(0, 0,
                              MAX(minSize.width, vc.view.frame.size.width),
                              MAX(minSize.height, vc.view.frame.size.height));
    self.window = [[NSWindow alloc] initWithContentRect:frame
                                               styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                                                 backing:NSBackingStoreBuffered
                                                   defer:NO];
    self.window.contentMinSize = minSize;
    self.window.title = @"AppKitty Pilot";
    self.window.delegate = self;
    self.window.contentViewController = vc;
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];

    // Runtime probe: dump the built view hierarchy for comparison with expectations.
    NSLog(@"AppKitty Test: elementById table = %@", [vc ak_elementById]);
    [self ak_dumpView:vc.view indent:0];
    NSLog(@"AppKitty Test: root frame = %@", NSStringFromRect(vc.view.frame));
}

- (void)ak_dumpView:(NSView *)v indent:(NSUInteger)indent {
    NSMutableString *pad = [NSMutableString string];
    for (NSUInteger i = 0; i < indent; i++) [pad appendString:@"  "];
    NSString *extra = @"";
    if ([v isKindOfClass:NSTextField.class]) extra = [NSString stringWithFormat:@" text='%@'", ((NSTextField *)v).stringValue];
    if ([v isKindOfClass:NSImageView.class]) extra = [NSString stringWithFormat:@" image=%@", (((NSImageView *)v).image != nil) ? @"OK" : @"MISSING"];
    if ([v isKindOfClass:NSButton.class]) extra = [NSString stringWithFormat:@" title='%@' target=%@ action=%@",
                                                 ((NSButton *)v).title,
                                                 ((NSButton *)v).target,
                                                 NSStringFromSelector(((NSButton *)v).action)];
    NSLog(@"%@<%@ frame=%@%@", pad, NSStringFromClass([v class]),
          NSStringFromRect(v.frame), extra);
    if ([v isKindOfClass:NSBox.class]) {
        NSView *content = ((NSBox *)v).contentView;
        if (content) [self ak_dumpView:content indent:indent + 1];
        return;
    }
    for (NSView *sub in v.subviews) {
        [self ak_dumpView:sub indent:indent + 1];
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return YES;
}

#pragma mark - NSWindowDelegate

// Explicit re-layout: the initial layout was computed at parse time and window
// resizes are absorbed by autoresizing masks; asking the controller to re-run
// the HTML layout pass re-measures wrapped text and container heights against
// the window's current width (the scroll document grows/shrinks to match).
- (void)windowDidResize:(NSNotification *)notification {
    [self.controller ak_relayout];
}

@end
