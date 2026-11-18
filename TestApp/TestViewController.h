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

- (IBAction)navHome:(id)sender;
- (IBAction)navDocs:(id)sender;
- (IBAction)navPricing:(id)sender;
- (IBAction)signUp:(id)sender;
- (IBAction)subscribe:(id)sender;
- (IBAction)emailEdited:(id)sender;  // <input> action: fires when editing ends

@end

NS_ASSUME_NONNULL_END
