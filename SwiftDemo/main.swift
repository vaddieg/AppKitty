import AppKit

// Bootstrap without a storyboard: create the app, delegate, run.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
