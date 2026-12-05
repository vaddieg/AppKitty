#import "TestViewController.h"
#import "NSViewController+AppKitty.h"
#import "AKStyle.h"

@implementation TestViewController

// Light/Dark mode lives in the app-wide registry, not in this controller —
// it survives page switches (a freshly parsed page picks up the current
// "mode" sheet automatically).
static BOOL sDarkMode = YES;

- (void)viewDidLoad {
    [super viewDidLoad];

    // viewDidLoad: outlets are already bound — tweak a few properties
    // programmatically to prove the two-way relationship works.
    self.statusLabel.stringValue = @"Ready. (viewDidLoad ran)";
    self.statusLabel.textColor = [NSColor systemGreenColor];

    self.navHome.toolTip = @"Back to the front page";
    // Programmatic styling through a bound outlet. (bezelColor is ignored by
    // the hosted NSButton on recent macOS — the CSS layer-drawn path is what
    // renders styled buttons; this line proves outlet access, nothing more.)
    self.signUpBtn.bezelColor = [NSColor systemGreenColor];

    self.emailField.placeholderString = @"ada@lovelace.dev";
    self.emailField.toolTip = @"Your e-mail, for the newsletter";

    NSLog(@"AppKitty Test: viewDidLoad — tweaked statusLabel/navHome/signUpBtn/emailField via bound outlets");
}

- (IBAction)navHome:(id)sender {
    NSLog(@"AppKitty Test: navHome: from %@ — re-laying out at current size", sender);
    [self ak_relayout];
    self.statusLabel.stringValue = @"Home page (re-laid out at current width).";
}

- (IBAction)navDocs:(id)sender {
    NSLog(@"AppKitty Test: navDocs: from %@", sender);
    self.statusLabel.stringValue = @"Docs page (stub).";
}

- (IBAction)navPricing:(id)sender {
    NSLog(@"AppKitty Test: navPricing: from %@", sender);
    self.statusLabel.stringValue = @"Pricing page (stub).";
}

- (IBAction)signUp:(id)sender {
    NSLog(@"AppKitty Test: signUp: from %@", sender);
    self.statusLabel.stringValue = @"Sign up clicked.";
}

- (IBAction)subscribe:(id)sender {
    NSString *email = self.emailField.stringValue.length > 0 ? self.emailField.stringValue : @"world@example.com";
    self.statusLabel.stringValue =
        [NSString stringWithFormat:@"Subscribed %@ (terms: %@)",
         email,
         self.termsCheck.state == NSControlStateValueOn ? @"accepted" : @"not accepted"];
    NSLog(@"AppKitty Test: subscribe: email=%@ terms=%@", email, @(self.termsCheck.state));
}

// <input> action: AppKit fires it when the user ends editing the field
// (Return, or focus moving away) — not on every keystroke.
- (IBAction)emailEdited:(id)sender {
    NSString *email = [(NSTextField *)sender stringValue];
    self.statusLabel.stringValue =
        email.length > 0 ? [NSString stringWithFormat:@"Editing ended — email: %@", email]
                        : @"Editing ended — email cleared.";
    NSLog(@"AppKitty Test: emailEdited: '%@'", email);
}

#pragma mark - Light / Dark mode

/// Swap the app-wide "mode" sheet and re-apply. Dark is the default palette
/// baked into theme.css (so the pages also render standalone in a browser):
/// dark mode = no override sheet; light mode = theme-light.css registered as
/// an OVERRIDING sheet (applied after the page/theme CSS, so it wins).
/// ak_relayout re-styles the whole tree from the current sheets, then
/// re-layouts.
- (IBAction)toggleMode:(id)sender {
    if (sender) {
        // NSControl doesn't declare -state (NSButton/NSSwitch do); KVC covers both.
        sDarkMode = [[sender valueForKey:@"state"] integerValue] == NSControlStateValueOn;
    }
    if (sDarkMode) {
        [AKStyleRegistry.sharedRegistry removeSheetNamed:@"mode"];  // theme.css = dark default
    } else {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"theme-light" ofType:@"css"];
        NSString *css = path ? [NSString stringWithContentsOfFile:path
                                                         encoding:NSUTF8StringEncoding
                                                            error:NULL]
                            : nil;
        if (css.length == 0) {
            sDarkMode = !sDarkMode;  // roll back; nothing changed
            NSLog(@"AppKitty Test: mode sheet 'theme-light.css' not found");
            return;
        }
        [AKStyleRegistry.sharedRegistry registerCSS:css named:@"mode" overridingPageCSS:YES];
    }
    [self ak_relayout];

    NSString *msg = [NSString stringWithFormat:@"%@ palette applied — one sheet swap + ak_relayout.",
                     sDarkMode ? @"Dark" : @"Light"];
    if (self.statusLabel) self.statusLabel.stringValue = msg;
    if (self.modernStatus) self.modernStatus.stringValue = msg;
    NSLog(@"AppKitty Test: toggleMode: -> %@", sDarkMode ? @"dark" : @"light");
}

#pragma mark - Page switching (web.html <-> modern.html)

/// The whole "navigation" is: build a new HTML page into a fresh controller
/// (one line) and swap it into the window's contentViewController.
/// The page's body { min-width; min-height } sizes the window — no other
/// window/layout code.
- (void)ak_showPage:(NSString *)resourceName {
    TestViewController *next = [[TestViewController alloc] initWithHTML:resourceName];
    if (!next.view) {
        NSLog(@"AppKitty Test: failed to build page '%@'", resourceName);
        return;
    }
    NSWindow *window = self.view.window;
    NSSize minSize = next.ak_minimumContentSize;
    NSSize content = next.view.frame.size;
    NSSize target = NSMakeSize(MAX(minSize.width, content.width),
                               MAX(minSize.height, content.height));
    window.contentMinSize = minSize;
    [window setContentSize:target];
    [window setContentView:nil];          // detach the current controller's view
    window.contentViewController = next;  // adopt the new HTML-built view
    NSLog(@"AppKitty Test: switched to page '%@' (min %@, content %@)",
          resourceName, NSStringFromSize(minSize), NSStringFromSize(content));
}

- (IBAction)navModern:(id)sender {
    [self ak_showPage:@"modern"];
}

- (IBAction)backToPilot:(id)sender {
    [self ak_showPage:@"web"];
}

#pragma mark - modern.html actions

- (IBAction)modernGetStarted:(id)sender {
    self.modernStatus.stringValue = @"Project created — the button bound to this action, from HTML.";
    NSLog(@"AppKitty Test: modernGetStarted: from %@", sender);
}

- (IBAction)modernDocs:(id)sender {
    self.modernStatus.stringValue = @"Docs (stub) — a second action on the same page.";
}

// <input> target/action: sender is the checkbox; read its state as usual.
- (IBAction)modernToggle:(id)sender {
    NSButton *check = (NSButton *)sender;
    // id="betaCheck" was registered in the owner's elementById table by the
    // parser, so the sender can be identified without any extra code.
    NSString *name = [self ak_viewForId:@"betaCheck"] == check ? @"Beta features" : @"Setting";
    self.modernStatus.stringValue =
        [NSString stringWithFormat:@"%@: %@", name,
         check.state == NSControlStateValueOn ? @"on" : @"off"];
}

#pragma mark - NSTableView (dynamic table: data-datasource / data-delegate)

// Owner-fed rows for liveTable (regionTable keeps its own HTML-backed source).
- (NSArray<NSArray<NSString *> *> *)ak_liveBuilds {
    return @[
        @[@"#1042", @"Passing", @"2 min ago"],
        @[@"#1041", @"Failing", @"1 h ago"],
        @[@"#1040", @"Passing", @"3 h ago"],
        @[@"#1039", @"Passed", @"yesterday"],
    ];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    if (tableView != self.liveTable) return 0;
    return (NSInteger)[self ak_liveBuilds].count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                        row:(NSInteger)row {
    if (tableView != self.liveTable) return @"";
    NSArray<NSString *> *r = [self ak_liveBuilds][row];
    NSInteger idx = 0;
    NSArray<NSTableColumn *> *cols = tableView.tableColumns;
    for (NSInteger i = 0; i < (NSInteger)cols.count; i++) {
        if (cols[i] == tableColumn) { idx = i; break; }
    }
    return idx < (NSInteger)r.count ? r[idx] : @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if (notification.object != self.liveTable) return;
    NSInteger row = self.liveTable.selectedRow;
    if (row < 0) {
        self.statusLabel.stringValue = @"Build selection cleared.";
        return;
    }
    NSArray<NSString *> *r = [self ak_liveBuilds][row];
    self.statusLabel.stringValue = [NSString stringWithFormat:@"Selected %@ — %@ (%@)", r[0], r[1], r[2]];
    NSLog(@"AppKitty Test: tableViewSelectionDidChange: row %ld %@", (long)row, r);
}

@end
