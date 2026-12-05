#import "ShowcaseViewController.h"
#import "NSViewController+AppKitty.h"
#import "TestViewController.h"
#import "AKStyle.h"

// Mode state lives in the registry itself: dark = no overriding "mode" sheet
// (theme.css is the dark default); light = the sheet is registered. Deriving
// it here keeps every controller in the app consistent after page swaps.
BOOL AKModeIsDark(void) {
    return ![AKStyleRegistry.sharedRegistry.overridingSheetNames containsObject:@"mode"];
}

void AKApplyMode(BOOL dark) {
    if (dark) {
        [AKStyleRegistry.sharedRegistry removeSheetNamed:@"mode"];
        return;
    }
    NSString *path = [[NSBundle mainBundle] pathForResource:@"theme-light" ofType:@"css"];
    NSString *css = path ? [NSString stringWithContentsOfFile:path
                                                     encoding:NSUTF8StringEncoding
                                                        error:NULL]
                        : nil;
    if (css.length > 0) {
        [AKStyleRegistry.sharedRegistry registerCSS:css named:@"mode" overridingPageCSS:YES];
    }
}

@implementation ShowcaseViewController {
    NSString *_currentScreen;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // The shell's content host is laid out by the time viewDidLoad runs —
    // inject the first screen into it.
    [self ak_nav:@"dashboard"];
    // Sync the Dark switch with the registry (a previous page may have swapped).
    NSControl *sw = (NSControl *)[self ak_viewForId:@"modeSwitch"];
    if ([sw isKindOfClass:NSControl.class]) {
        [sw setValue:@(AKModeIsDark() ? NSControlStateValueOn : NSControlStateValueOff) forKey:@"state"];
    }
}

- (void)ak_nav:(NSString *)screen {
    _currentScreen = screen;
    [self ak_loadHTML:screen intoView:self.contentHost];
}

- (IBAction)navDashboard:(id)sender { [self ak_nav:@"dashboard"]; }
- (IBAction)navReports:(id)sender   { [self ak_nav:@"reports"]; }
- (IBAction)navSettings:(id)sender  { [self ak_nav:@"settings"]; }

/// Dark switch: swap the override sheet, re-style the shell, and RE-INJECT
/// the current screen so its content picks up the new palette too (a restyle
/// pass only covers the shell's own tree).
- (IBAction)toggleMode:(id)sender {
    if (sender) {
        BOOL dark = [[sender valueForKey:@"state"] integerValue] == NSControlStateValueOn;
        AKApplyMode(dark);
    }
    [self ak_relayout];
    if (_currentScreen) [self ak_nav:_currentScreen];
    NSLog(@"AppKitty Test: showcase toggleMode -> %@", AKModeIsDark() ? @"dark" : @"light");
}

#pragma mark - Examples / logout

- (void)ak_showController:(NSViewController *)next {
    NSWindow *window = self.view.window;
    if (!next.view || !window) return;
    NSSize minSize = next.ak_minimumContentSize;
    NSSize content = next.view.frame.size;
    NSSize target = NSMakeSize(MAX(minSize.width, content.width),
                               MAX(minSize.height, content.height));
    window.contentMinSize = minSize;
    [window setContentSize:target];
    [window setContentView:nil];
    window.contentViewController = next;
}

- (IBAction)showWeb:(id)sender {
    [self ak_showController:[[TestViewController alloc] initWithHTML:@"web"]];
}
- (IBAction)showModern:(id)sender {
    [self ak_showController:[[TestViewController alloc] initWithHTML:@"modern"]];
}
- (IBAction)logout:(id)sender {
    [self ak_showController:[[TestViewController alloc] initWithHTML:@"login"]];
}

@end
