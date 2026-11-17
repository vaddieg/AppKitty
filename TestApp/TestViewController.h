#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Test controller: ivars bound from web.html via data-outlet="..." attributes,
/// IBActions bound via data-action="..." attributes.
@interface TestViewController : NSViewController

@property (weak) IBOutlet NSButton *navHome;
@property (weak) IBOutlet NSButton *signUpBtn;
@property (weak) IBOutlet NSTextField *emailField;
@property (weak) IBOutlet NSButton *termsCheck;
@property (weak) IBOutlet NSTextField *statusLabel;

- (IBAction)navHome:(id)sender;
- (IBAction)navDocs:(id)sender;
- (IBAction)navPricing:(id)sender;
- (IBAction)signUp:(id)sender;
- (IBAction)subscribe:(id)sender;
- (IBAction)emailEdited:(id)sender;  // <input> action: fires when editing ends

@end

NS_ASSUME_NONNULL_END
