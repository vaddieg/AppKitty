#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Light/Dark mode state lives in the AKStyleRegistry: dark = no overriding
/// "mode" sheet (theme.css is the dark default); light = the sheet is
/// registered. Shared helpers so every controller agrees after page swaps.
BOOL AKModeIsDark(void);
void AKApplyMode(BOOL dark);

/// The app-shell controller: shell.html keeps a sidebar + a content host;
/// each sidebar choice parses another page INTO the host via
/// -[NSViewController(AppKitty) ak_loadHTML:intoView:].
@interface ShowcaseViewController : NSViewController

@property (weak) IBOutlet NSView *contentHost;   // id="contentHost" in shell.html

- (IBAction)navDashboard:(id)sender;
- (IBAction)navReports:(id)sender;
- (IBAction)navSettings:(id)sender;
- (IBAction)toggleMode:(id)sender;   // Dark switch: swap the override sheet + re-inject
- (IBAction)showWeb:(id)sender;      // open the old web.html example
- (IBAction)showModern:(id)sender;   // open the old modern.html example
- (IBAction)logout:(id)sender;       // back to the login screen

@end

NS_ASSUME_NONNULL_END
