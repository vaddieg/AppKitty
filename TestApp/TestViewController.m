#import "TestViewController.h"
#import "NSViewController+AppKitty.h"

@implementation TestViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    // viewDidLoad: outlets are already bound — tweak a few properties
    // programmatically to prove the two-way relationship works.
    self.statusLabel.stringValue = @"Ready. (viewDidLoad ran)";
    self.statusLabel.textColor = [NSColor systemGreenColor];

    self.navHome.toolTip = @"Back to the front page";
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
