<p align="center">
  <img src="Assets/logo.svg" alt="AppKitty" width="128" height="128">
</p>

# AppKitty

**Design macOS UI in HTML + CSS. Ship native AppKit views.**

AppKitty replaces XIB files with well-formed HTML and a practical subset of
CSS. Every element becomes a real Cocoa control — `NSButton`, `NSTextField`,
`NSSecureTextField`, `NSSwitch`, `NSTableView`, `NSImageView` — that you wire
to your code with `data-outlet` and `data-action`, just like outlets and
actions in a XIB.

## Not Electron. Not a WebView. Not SwiftUI.

AppKitty is **none of those**:

- **Not Electron / not a browser** — no Chromium, no WebKit, no JavaScript
  runtime, no web process, no bundled browser engine.
- **Not a WebView** — nothing is rendered as HTML on screen; there is no DOM
  painting a web page inside your window.
- **Not SwiftUI** — no SwiftUI view tree or hosting wrapper. The result is a
  plain `NSView` / `NSControl` hierarchy created by an Objective-C parser and
  laid out with frames and autoresizing masks.

The HTML is a declarative description of your view tree, not a web page.

## Edit HTML in Xcode. See the UI immediately.

![Editing an AppKitty HTML view in Xcode with a live preview](Assets/xcode-preview.png)

Write your interface as `.html` and `.css` files right in Xcode and preview
the UI beside the editor as you type. No XIBs to wire by hand, no browser
devtools round-trip, no separate design tool — markup and styles are the design.
The same HTML/CSS that previews in Xcode is parsed by AppKitty into native
AppKit views at runtime, so your pages also open standalone in a browser.

```html
<div class="card">
  <h1>Welcome back</h1>
  <input type="password" data-outlet="passwordField" data-action="signIn:">
  <button data-action="signIn:">Sign in</button>
</div>
```

`passwordField` is an `NSSecureTextField`, the button is an `NSButton`, and
`signIn:` is an ordinary `IBAction` on your controller.

## Run your app

Build and launch it — you get a real macOS window with real AppKit controls,
not a browser view:

![AppKitty Pilot running as a native macOS app](Assets/app-run.png)

```sh
xcodebuild -project AppKitty.xcodeproj -target AppKittyTest -configuration Debug build
open build/Debug/AppKittyTest.app
```

Type into the fields, press **Sign in**, and the UI responds through the same
`data-outlet` / `data-action` bindings you would use in a XIB.

## Try the demos

- **AppKitty Pilot** (`AppKittyTest`) — login screen, dashboard shell with
  injected screens, Light/Dark themes, modern dashboard and classic pilot pages.
- **SwiftDemo** — a Swift-only MVC app with global CSS, tables, search filtering
  and theme switching.

## Documentation

- [Technical reference](TECHNICAL.md) — supported tags and CSS, bindings,
  tables, flexbox, stylesheets, themes, layout and headless render hooks.

## License

MIT — see [LICENSE](LICENSE).
