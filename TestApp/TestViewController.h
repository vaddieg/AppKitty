#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Test controller: ivars bound from web.html via data-outlet="..." attributes,
/// IBActions bound via data-action="..." attributes.
///
/// Also the dataSource/delegate of the dynamic <table> (data-datasource /
/// data-delegate attributes); the static table feeds itself from its HTML rows.
@interface TestViewController : NSViewController <NSTableViewDataSource, NSTableViewDelegate>

@property (weak) IBOutlet NSButton *navHome;
@property (weak) IBOutlet NSButton *signUpBtn;
@property (weak) IBOutlet NSTextField *emailField;
@property (weak) IBOutlet NSButton *termsCheck;
@property (weak) IBOutlet NSTextField *statusLabel;
@property (weak) IBOutlet NSTableView *regionTable;  // static: rows from web.html
@property (weak) IBOutlet NSTableView *liveTable;    // dynamic: owner-fed
@property (weak) IBOutlet NSTextField *modernStatus; // modern.html status line

- (IBAction)navHome:(id)sender;
- (IBAction)navDocs:(id)sender;
- (IBAction)navPricing:(id)sender;
- (IBAction)signUp:(id)sender;
- (IBAction)subscribe:(id)sender;
- (IBAction)navModern:(id)sender;      // web.html -> modern.html (same window)
- (IBAction)signIn:(id)sender;         // login.html -> app shell
- (IBAction)openApp:(id)sender;        // example pages -> app shell

// Actions used by modern.html (its owner is a fresh TestViewController):
- (IBAction)backToPilot:(id)sender;    // modern.html -> web.html
- (IBAction)modernGetStarted:(id)sender;
- (IBAction)modernDocs:(id)sender;
- (IBAction)modernToggle:(id)sender;
- (IBAction)emailEdited:(id)sender;  // <input> action: fires when editing ends

@end

NS_ASSUME_NONNULL_END
