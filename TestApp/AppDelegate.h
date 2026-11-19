#import <Cocoa/Cocoa.h>

@class TestViewController;

NS_ASSUME_NONNULL_BEGIN

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property (strong) NSWindow *window;
@property (strong) TestViewController *controller;
@end

NS_ASSUME_NONNULL_END
