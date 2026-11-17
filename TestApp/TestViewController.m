#import "TestViewController.h"

@implementation TestViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    // viewDidLoad: outlets are already bound — tweak a few properties
    // programmatically to prove the two-way relationship works.
    self.statusLabel.stringValue = @"Ready. (viewDidLoad ran)";
    self.statusLabel.textColor = [NSColor systemGreenColor];

    self.navHome.toolTip = @"Back to the front page";
    self.signUpBtn.bezelColor = [NSColor systemGreenColor];

    [self.emailField setPlaceholderString:@"ada@lovelace.dev"];
    self.emailField.toolTip = @"Your e-mail, for the newsletter";

    NSLog(@"AppKitty Test: viewDidLoad — tweaked statusLabel/navHome/signUpBtn/emailField via bound outlets");
}

- (IBAction)navHome:(id)sender {
    NSLog(@"AppKitty Test: navHome: from %@", sender);
    self.statusLabel.stringValue = @"Home page (stub).";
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

@end
