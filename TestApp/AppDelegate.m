#import "AppDelegate.h"
#import "TestViewController.h"
#import "ShowcaseViewController.h"
#import "NSViewController+AppKitty.h"
#import "AKStyle.h"

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    // App-wide stylesheets, applied to every page parsed from here on:
    // the default palette is baked into theme.css (so pages also render
    // standalone in a browser); the Light/Dark switch registers/removes the
    // overriding "mode" sheet. This tiny sheet proves the registry API.
    [AKStyleRegistry.sharedRegistry registerCSS:@".brand { font-style: italic; }"
                                          named:@"pilot-tweaks"];

    // Temporary vision-verification hook: AK_SNAPSHOT=/path.png
    // [AK_PAGE=login|web|modern|app] [AK_TOGGLED=1]
    const char *pageEnv = getenv("AK_PAGE");
    NSString *initialPage = pageEnv ? [NSString stringWithUTF8String:pageEnv] : @"login";
    NSViewController *vc;
    if ([initialPage isEqualToString:@"app"]) {
        vc = [[ShowcaseViewController alloc] initWithHTML:@"shell"];   // shell.html + injected dashboard
    } else {
        vc = [[TestViewController alloc] initWithHTML:initialPage];
    }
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
        void (^snap)(NSString *) = ^(NSString *path) {
            NSView *content = self.window.contentView;
            NSBitmapImageRep *rep = [content bitmapImageRepForCachingDisplayInRect:content.bounds];
            [content cacheDisplayInRect:content.bounds toBitmapImageRep:rep];
            NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            [png writeToFile:path atomically:YES];
            NSLog(@"AppKitty Test: snapshot written to %@ (%@)", path, png.length ? @"ok" : @"EMPTY");
        };
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            // AK_TYPE=secret: synthesize typing into the password field so
            // bullet rendering can be verified headlessly.
            if (getenv("AK_TYPE")) {
                NSSecureTextField *pw = [self ak_findSecureFieldInView:vc.view];
                if (pw) {
                    [pw.window makeFirstResponder:pw];
                    NSString *chars = [NSString stringWithUTF8String:getenv("AK_TYPE")];
                    for (NSUInteger i = 0; i < chars.length; i++) {
                        NSString *c = [chars substringWithRange:NSMakeRange(i, 1)];
                        NSEvent *e = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                                       location:NSZeroPoint
                                                  modifierFlags:0
                                                      timestamp:0
                                                   windowNumber:pw.window.windowNumber
                                                       context:nil
                                                     characters:c
                                      charactersIgnoringModifiers:c
                                                     isARepeat:NO
                                                       keyCode:0];
                        [pw.window sendEvent:e];
                    }
                    NSLog(@"AppKitty Test: typed into secure field");
                    // Return in the field commits editing and fires the
                    // field's action (data-action="signIn:").
                    NSEvent *ret = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                                     location:NSZeroPoint
                                                modifierFlags:0
                                                    timestamp:0
                                                 windowNumber:pw.window.windowNumber
                                                     context:nil
                                                   characters:@"\r"
                                    charactersIgnoringModifiers:@"\r"
                                                   isARepeat:NO
                                                     keyCode:36];
                    [pw.window sendEvent:ret];
                    NSLog(@"AppKitty Test: sent Return to secure field");
                }
            }
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            // AK_NAV=Reports|Settings: press the sidebar button, then snapshot.
            const char *navEnv = getenv("AK_NAV");
            if (navEnv) {
                NSButton *b = [self ak_findButtonWithTitle:[NSString stringWithUTF8String:navEnv] inView:vc.view];
                if (b) [NSApp sendAction:[b action] to:[b target] from:b];
                if (getenv("AK_TOGGLED")) {
                    NSControl *sw = (NSControl *)[vc ak_viewForId:@"modeSwitch"];
                    if ([sw isKindOfClass:NSControl.class]) {
                        BOOL on = [[sw valueForKey:@"state"] integerValue] == NSControlStateValueOn;
                        [sw setValue:@(on ? NSControlStateValueOff : NSControlStateValueOn) forKey:@"state"];
                        [NSApp sendAction:[sw action] to:[sw target] from:sw];
                    }
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    snap(out);
                    [NSApp terminate:nil];
                });
                return;
            }
            snap(out);
            if (!getenv("AK_TOGGLED")) { [NSApp terminate:nil]; return; }
            // Exercise the Light/Dark switch: flip it and fire its
            // toggleMode: action, then snapshot the restyled result.
            NSControl *modeSwitch = (NSControl *)[vc ak_viewForId:@"modeSwitch"];
            if (![modeSwitch isKindOfClass:NSControl.class]) {
                NSLog(@"AppKitty Test: modeSwitch not found");
                [NSApp terminate:nil];
                return;
            }
            BOOL on = [[modeSwitch valueForKey:@"state"] integerValue] == NSControlStateValueOn;
            [modeSwitch setValue:@(on ? NSControlStateValueOff : NSControlStateValueOn) forKey:@"state"];
            [NSApp sendAction:[modeSwitch action] to:[modeSwitch target] from:modeSwitch];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                NSString *toggled = [out stringByDeletingPathExtension];
                snap([toggled stringByAppendingString:@"-toggled.png"]);
                [NSApp terminate:nil];
            });
        });
        return;
    }

    // Runtime probe: dump the built view hierarchy for comparison with expectations.
    NSLog(@"AppKitty Test: elementById table = %@", [vc ak_elementById]);
    [self ak_dumpView:vc.view indent:0];
    NSLog(@"AppKitty Test: root frame = %@", NSStringFromRect(vc.view.frame));
}

- (NSSecureTextField *)ak_findSecureFieldInView:(NSView *)v {
    if ([v isKindOfClass:NSSecureTextField.class]) return (NSSecureTextField *)v;
    for (NSView *sub in v.subviews) {
        NSSecureTextField *f = [self ak_findSecureFieldInView:sub];
        if (f) return f;
    }
    return nil;
}

- (NSButton *)ak_findButtonWithTitle:(NSString *)title inView:(NSView *)v {
    if ([v isKindOfClass:NSButton.class] && [[(NSButton *)v title] isEqualToString:title]) return (NSButton *)v;
    for (NSView *sub in v.subviews) {
        NSButton *b = [self ak_findButtonWithTitle:title inView:sub];
        if (b) return b;
    }
    return nil;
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
