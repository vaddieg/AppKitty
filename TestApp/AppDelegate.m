#import "AppDelegate.h"
#import "TestViewController.h"
#import "NSViewController+AppKitty.h"

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    // Temporary vision-verification hook: AK_SNAPSHOT=/path.png [AK_PAGE=web|modern]
    const char *pageEnv = getenv("AK_PAGE");
    NSString *initialPage = pageEnv ? [NSString stringWithUTF8String:pageEnv] : @"web";
    TestViewController *vc = [[TestViewController alloc] initWithHTML:initialPage];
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
    self.window.contentViewController = vc;
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];

    if (getenv("AK_SNAPSHOT")) {
        NSString *out = [NSString stringWithUTF8String:getenv("AK_SNAPSHOT")];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            NSView *content = self.window.contentView;
            NSBitmapImageRep *rep = [content bitmapImageRepForCachingDisplayInRect:content.bounds];
            [content cacheDisplayInRect:content.bounds toBitmapImageRep:rep];
            NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            [png writeToFile:out atomically:YES];
            NSLog(@"AppKitty Test: snapshot written to %@ (%@)", out, png.length ? @"ok" : @"EMPTY");
            [NSApp terminate:nil];
        });
        return;
    }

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


@end
