# AppKitty

HTML + CSS instead of XIB — a Cocoa/AppKit extension that parses well-formed
HTML documents into native `NSView`/`NSControl` hierarchies.

## Progress

A working pilot: the framework parses a document, builds the view tree, wires
bindings, and the demo app renders it in a live `NSWindow` that resizes with
no re-layout code.

**Implemented**
- View construction: `div`→`NSBox`, `label`/`span`/`p`→`NSTextField`,
  `button`→`NSButton`, `input` (text/checkbox/radio), `img`, `h1`–`h6`.
- CSS: colors, fonts, box model (padding/margin/border), `border-radius`,
  `linear-gradient`/`radial-gradient`, text alignment; tag / `.class` / `#id`
  and descendant selectors (`.nav button`); inline `style="…"` (wins).
- Layout: default vertical flow + `position:absolute`; **flexbox**
  (`display:flex`, `flex-direction`, `justify-content`, `align-items`, `gap`)
  with flex-row text shrink/wrap on overflow.
- Window fit: autoresizing masks only (no Auto Layout, no re-layout on
  resize); `body { min-width/min-height }` → `ak_minimumContentSize`.
- Bindings: `data-outlet` (KVC) and `data-action` (target/action; buttons on
  click, `<input type=text>` on end-of-editing); `id` → `ak_elementById`.
- Diagnostics: log unsupported elements and `data-action` selectors the owner
  doesn't implement.

**Verified** by rendering the demo against a Chrome headless screenshot and
diffing layout (nav distribution, row alignment, text wrapping, centering).

**Not yet implemented**
- `flex-wrap`, per-item `flex-grow`/`flex-shrink` factors, `flex-basis`,
  `row-reverse`/`column-reverse`.
- Tables, forms beyond simple inputs, `:hover`/pseudo-states, external
  `@import` stylesheets.

## Layout

- `AppKitty/` — the framework (Objective-C, ARC)
  - `AKStyle.{h,m}` — CSS parsing: colors, fonts, box model (padding/margin/border,
    `border-radius`), `background: linear-gradient(...)` / `radial-gradient(...)`,
    text alignment; stylesheet rules for tag / `.class` / `#id` selectors (incl.
    descendant selectors like `.nav button`) plus inline `style="..."` merging
    (inline wins).
  - `AKParser.{h,m}` — `NSXMLParser`-based SAX parser that builds the view
    hierarchy on the fly:
    - `div` → `NSBox` (border/fill when styled) with a flipped content view
    - `label`/`span`/`p` → non-editable `NSTextField`
    - `button` → `NSButton`
    - `input[type=text]` → editable `NSTextField`, `type=checkbox`/`radio` → `NSButton`
    - `img` → `NSImageView` (loads relative to the HTML file's directory)
    - registers `id="..."` elements in the owner's `elementById` table
    - binds `data-outlet="ivar"` to the owner's ivars/properties (KVC)
    - binds `data-action="selector:"` to the owner as target/action
      (fires on click for buttons, and when editing ends for `<input type=text>`)
    - `background: linear-gradient(...)` / `radial-gradient(...)` → `CAGradientLayer`
    - `border` + `border-radius` → drawn on the container's `CALayer`
      (`borderWidth`/`borderColor`/`cornerRadius`), so the border follows the
      rounded corners; the `NSBox` cell only supplies the solid fill, clipped by
      `masksToBounds`
    - `body { min-width / min-height }` → exposed as `ak_minimumContentSize`
      for apps to adopt as `window.contentMinSize`
    - **Flexbox**: `display:flex` with `flex-direction` (row/column),
      `justify-content` (flex-start/center/flex-end/space-between),
      `align-items` (flex-start/center/flex-end) and `gap`. A flex-row that
      overflows shrinks its widest wrappable label, which reflows to the
      measured wrapped height (mirroring how a browser reflows text in a flex
      row).
  - `NSViewController+AppKitty.{h,m}` — category with
    `initWithHTMLFile:`, `initWithHTMLString:`, `ak_viewForId:`, `ak_elementById`
    and a `view` override so `vc.view` serves the HTML-built hierarchy
    (original implementation preserved and used as fallback).

- `TestApp/` — demo app ("AppKitty Pilot")
  - `TestViewController` declares `IBOutlet` ivars + `IBAction`s exactly as it
    would for a XIB; they are wired purely from `pivot.html`.
  - `pivot.html` — sample document with a `<style>` block, cards, an input,
    a checkbox, buttons (`action="onStart:"` / `action="closeWindow:"`) and an
    `img` with `width`/`height` attributes.

## Build & run

```sh
xcodebuild -project AppKitty.xcodeproj -target AppKittyTest -configuration Debug build
open build/Debug/AppKittyTest.app
```

The app prints the built hierarchy, the `elementById` table and the root frame
to the log. Clicking **Start!** updates the status label from the name field
and checkbox state; **Close** closes the window via `closeWindow:`.

## Notes / PoC scope

- Binding attributes use the unified, HTML5-valid names `data-outlet` /
  `data-action`.
- Minimum window size: declare `body { min-width: 480px; min-height: 400px; }`
  in the HTML and adopt it via `window.contentMinSize = vc.ak_minimumContentSize;`
  (the parser also lays the document out at `min-width` when no explicit
  `width` is set).
- Gradients are drawn with `CAGradientLayer` (linear + radial). Container
  borders and rounded corners are drawn on the view's `CALayer` (a `CALayer`
  border follows `cornerRadius`, unlike the `NSBox` cell's straight border);
  the solid fill comes from the `NSBox` and is clipped by `masksToBounds`.
- Layout: default is a simple vertical flow (top-left origin via a flipped
  container) plus absolute positioning via `position:absolute; left/top`.
  `display:flex` opts into the flexbox engine (row/column, justify-content,
  align-items, gap).
- `flex-wrap`, `flex-grow`/`flex-shrink` factors, `flex-basis` and the
  `*-reverse` directions are not implemented.
- HTML must be well-formed (XML-compatible); `<style>` blocks are collected and
  applied to following elements.
- `elementById` is stored on the owner via `objc_setAssociatedObject`, so no
  `NSViewController` subclassing is required.
- Static framework + `-ObjC` link flag ensure the category is loaded.
