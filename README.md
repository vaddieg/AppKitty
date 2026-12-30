# AppKitty

HTML + CSS instead of XIB — a Cocoa/AppKit extension that parses well-formed
HTML documents into native `NSView`/`NSControl` hierarchies.

## Progress

A working pilot: the framework parses a document, builds the view tree, wires
bindings, and the demo app renders it in a live `NSWindow`. Ordinary resizing
uses autoresizing masks; explicit re-layout is available when needed.

**Implemented**
- View construction: `div` and semantic block containers (`aside`, `nav`,
  `main`, `header`, `footer`, `section`, `article`) → `NSBox`;
  `label`/`span`/`p`→`NSTextField`, `button`→`NSButton`, `input`
  (text/password/checkbox/radio, plus `role="switch"`), `img`, `h1`–`h6`,
  `table`→`NSTableView` (in an `NSScrollView`, XIB-style) with
  `th` column prototypes and static or owner-fed rows (see Tables below).
- CSS: colors, fonts, box model (padding/margin/border), `border-radius`,
  `linear-gradient`/`radial-gradient`, text alignment; tag / `.class` / `#id`
  and descendant selectors (`.nav button`); inline `style="…"` (wins).
- Layout: default vertical flow + `position:absolute`; **flexbox**
  (`display:flex`, `flex-direction`, `justify-content`, `align-items`, `gap`)
  with flex-row text shrink/wrap on overflow.
- Window fit: autoresizing masks for ordinary resizing (no Auto Layout);
  explicit `ak_relayout` is available for a full re-measurement.
  `body { min-width/min-height }` → `ak_minimumContentSize`;
  `overflow-y: scroll` on the body → the page is the document of a
  width-pinned `NSScrollView` (vertical scroller).
- Re-layout: `-[NSViewController(AppKitty) ak_relayout]` re-runs the HTML
  layout pass at the page's current width (wrapped heights, flex rows,
  container heights, document height). Runs inside the standard NSView layout
  pass (`AKBox.layout`, via `needsLayout` + `layoutSubtreeIfNeeded`). The pilot
  calls it from navigation/theme actions; apps can also call it from
  `windowDidResize:` when needed.
- Bindings: `data-outlet` (KVC) and `data-action` (target/action; buttons on
  click, `<input type=text>` on end-of-editing); `id` → `ak_elementById`;
  tables additionally take boolean `data-datasource` / `data-delegate`
  bindings that point the table's dataSource/delegate at the owner.
- Diagnostics: log unsupported elements and `data-action` selectors the owner
  doesn't implement.

**Verified** by rendering the demo against a Chrome headless screenshot and
diffing layout (nav distribution, row alignment, text wrapping, centering).

**Not yet implemented**
- Per-item `flex-grow`/`flex-shrink` factors, `flex-basis`,
  `row-reverse`/`column-reverse`, column wrapping, `align-content`.
- View-based (custom cell views) tables — current tables are cell-based;
  forms beyond simple inputs; `:hover`/pseudo-states; external `@import`
  stylesheets.

## Layout

- `AppKitty/` — the framework (Objective-C, ARC)
  - `AKStyle.{h,m}` — CSS parsing: colors, fonts, box model (padding/margin/border,
    `border-radius`), `background: linear-gradient(...)` / `radial-gradient(...)`,
    text alignment; stylesheet rules for tag / `.class` / `#id` selectors (incl.
    descendant selectors like `.nav button`) plus inline `style="..."` merging
    (inline wins).
  - `AKParser.{h,m}` — `NSXMLParser`-based SAX parser that builds the view
    hierarchy on the fly:
    - `div` and semantic block containers (`aside`, `nav`, `main`, `header`,
      `footer`, `section`, `article`) → `NSBox` (border/fill when styled) with
      a flipped content view
    - `label`/`span`/`p` → non-editable `NSTextField`
    - `button` → `NSButton`
    - `input[type=text]` → editable `NSTextField`, `type=password` →
      `NSSecureTextField` (bullets), `type=checkbox`/`radio` → `NSButton`;
      `role="switch"` (ARIA) → `NSSwitch` — the HTML semantic equivalent of a
      switch, since CSS has no property for one
    - `a` → borderless `NSButton` (link color + underline by default;
      `data-action` binds to the owner, `href="…"` opens in the default browser,
      hover shows the pointing hand)
    - `select` / `option` → `NSPopUpButton` with items
    - `textarea` → wrapping editable `NSTextField` (default height 72px,
      `placeholder` supported)
    - `ul` / `ol` / `li` → labels with a bullet or running number prefix
    - `pre` / `code` → monospaced (Menlo) labels; `pre` keeps newlines
    - `hr` → a 1px divider line
    - `img` → `NSImageView` (loads from the bundle, an absolute path, or
      relative to the HTML file; PNG/PDF/**SVG**/TIFF/ICNS — NSImage decodes
      SVG natively)
    - `table` → `NSTableView` inside an `NSScrollView` (exactly as a XIB
      pairs them): `th` cells define the columns (title, font, color, width);
      `td` rows are captured as static data; boolean `data-datasource` /
      `data-delegate` attributes point the table's dataSource/delegate at the
      owner (dynamic mode); without them an internal `AKTableDataSource`
      feeds the table from the HTML rows (static mode). The table's `id` and
      `data-outlet` resolve to the `NSTableView` itself.
    - registers `id="..."` elements in the owner's `elementById` table
    - binds `data-outlet="ivar"` to the owner's ivars/properties (KVC)
    - binds `data-action="selector:"` to the owner as target/action
      (fires on click for buttons, and when editing ends for `<input type=text>`)
    - `background: linear-gradient(...)` / `radial-gradient(...)` → `CAGradientLayer`
    - `background-image: url(...)` / `background: url(...)` → an `NSImageView`
      pinned behind the container's content (stretched to fill, like
      `background-size: 100% 100%`); the file is resolved exactly like `<img>`
    - `display: none` — the element and its whole subtree are skipped
    - `cursor: pointer` — pointing-hand cursor on hover (NSTrackingArea)
    - `text-decoration: underline`, `white-space: nowrap`, `max-width`
    - `overflow-y: scroll` (or `overflow: scroll|auto`) on `body` — the page
      becomes the document of an `NSScrollView` (`AKScrollContainer`): the
      window shows a viewport, the full content scrolls vertically, and the
      document width is pinned to the viewport on every resize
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
    - `AKTable.{h,m}` — `AKTableDataSource`, the `NSTableViewDataSource`
    that feeds a table from its captured HTML rows (static mode).
  - `NSViewController+AppKitty.{h,m}` — category with
    `initWithHTML:`, `initWithHTMLString:`, `ak_viewForId:`, `ak_elementById`,
    `ak_minimumContentSize` and `ak_relayout` (explicit re-layout of the page
    at its current size, run through the standard NSView layout pass), plus a
    `view` override so `vc.view` serves the HTML-built hierarchy
    (original implementation preserved and used as fallback).

- `TestApp/` — demo app ("AppKitty Pilot")
  - **Showcase flow** (the default launch): `login.html` (fake sign-in) →
    `shell.html` — an app shell with a sidebar (Dashboard / Reports /
    Settings, example links, Dark switch, Log out) and a fixed content host.
    Each sidebar choice parses another page INTO the host via
    `-ak_loadHTML:intoView:` (`dashboard.html`, `reports.html`,
    `settings.html`) — the sidebar never re-parses. `ShowcaseViewController`
    owns the flow; the window swap is the same `contentViewController`
    trick as page switching.
  - `TestViewController` declares `IBOutlet` ivars + `IBAction`s exactly as it
    would for a XIB; they are wired purely from the HTML.
  - `web.html` — the pilot page: nav bar, two-column flex layout, static and
    dynamic tables, inputs, status label.
  - `modern.html` — a modern-dashboard page built from HTML/CSS alone: a
    135° gradient hero card, pill badges, stat cards with progress bars (two
    nested `<div>`s), toggle rows and circular avatars (`img` +
    `border-radius`). No layout code — the style block plus the markup are
    the whole implementation.
  - `theme.css` — shared structure plus the default **dark** palette; linked
    by the pilot pages so they also render standalone in a browser.
  - `theme-light.css` — the light override palette. Light mode registers it
    as the overriding `"mode"` sheet; dark mode removes that sheet. Both paths
    call `ak_relayout` (re-style + re-layout).
  - `AppDelegate` also registers a tiny sheet through `AKStyleRegistry`
    (`.brand { font-style: italic; }`) to demonstrate the app-wide API.
  - Page switching: the **Modern** button in `web.html` (and the **← Pilot
    page** button in `modern.html`) load the other page into the same window.
    The entire navigation is one small action — build a fresh controller with
    `initWithHTML:` and set `window.contentViewController` to it; the page's
    `body { min-width; min-height }` re-sizes the window
    (`-[TestViewController ak_showPage:]` is the whole mechanism).

## Project logo

Three lightweight SVG variants in `Assets/` (all XML-well-formed, no external
fonts or filters):

- `logo-classic.svg` — flat pastel: pencil (left) + paintbrush (right) +
  ruler (crossbar) form an “A” around a Sanrio-inspired cat face.
- `logo-badge.svg` — dark rounded badge with the same motif, whiskers and
  bow outside/inside the badge.
- `logo-monoline.svg` — single-color `currentColor` line art for favicons and
  light/dark headers (cat head above the tool “A”).

## Build & run

```sh
xcodebuild -project AppKitty.xcodeproj -target AppKittyTest -configuration Debug build
open build/Debug/AppKittyTest.app
```

The app prints the built hierarchy, the `elementById` table and the root frame
to the log. On the pilot page, typing in the email field and clicking **Subscribe** updates the status label; the **Modern** button swaps the window
to the modern dashboard, and **← Pilot page** switches back.

For render verification (screenshots without a display), the pilot supports:

- `AK_PAGE=login|web|modern|app` — initial page (default: `login`).
- `AK_SNAPSHOT=/tmp/x.png` — render the content view to PNG and exit.
- `AK_TOGGLED=1` — flip the page's Light/Dark switch before snapshotting;
  without `AK_NAV`, this writes a `*-toggled.png` snapshot.
- `AK_TYPE=secret` — synthesize typing into the secure field, then send Return.
- `AK_NAV=Reports|Settings` — press a sidebar button before snapshotting;
  combine with `AK_TOGGLED=1` to toggle after navigation.

```sh
AK_PAGE=modern AK_SNAPSHOT=/tmp/modern.png build/Debug/AppKittyTest.app/Contents/MacOS/AppKittyTest
```

## Swift demo app (SwiftDemo)

A second, Swift-only demo of the same framework, structured as MVC:

- `SwiftDemo/Models.swift` — **Model**: `Invoice`/`Customer` structs and the
  `InvoiceStore` singleton (queries + mutations).
- `SwiftDemo/AppController.swift` — **Controller**: owns the shell window's
  controller, swaps child screen controllers into `#content`, owns the
  Light/Dark switch (registers/removes the overriding `dark` sheet, then
  `ak_relayout` and reattaches the cached current screen), and caches one
  controller per screen.
- `SwiftDemo/InvoicesController.swift`, `CustomersController.swift` —
  **Controllers**: screen outlets + `NSTableView` data sources over the store.
- `SwiftDemo/Resources/*.html` — **View**: tiny, commented markup; every
  modern style lives in the global `app.css` (light default) with `dark.css`
  as the overriding dark sheet.

The Swift markup stays small because all presentation is external CSS, e.g.
`invoices.html` is a heading, a toolbar and a `<table>` skeleton with
`data-datasource`/`data-delegate` hooks.

```sh
xcodebuild -project AppKitty.xcodeproj -target SwiftDemo -configuration Debug build
open build/Debug/SwiftDemo.app
```

Headless render checks: `AK_SNAPSHOT=/tmp/x.png`, `AK_DARK=1` (flip the dark
switch first), `AK_SCREENSHOT=1` (capture the on-screen window instead of the
content view — layer-backed table rows do not survive `cacheDisplay`),
`AK_TYPE=1` (sets the search to `ada` and sends a text-change notification).

Note for controllers that own tables: AppKit holds `dataSource`/`delegate`
**weakly**, so a screen controller must be retained by its parent for the
table to render rows — `AppController` keeps one retained controller per
screen, which also preserves each screen's state across swaps.

## Shared stylesheets & Light/Dark mode

Application views normally follow one design, so styles can live in one place —
and the pages stay **standalone-renderable**: `theme.css` carries the full
default (dark) palette, so opening a page directly in a browser shows the
styled dark UI (registry sheets are AppKitty-only).

```html
<head>
  <!-- structure + default (dark) palette; renders standalone in a browser -->
  <link rel="stylesheet" href="theme.css" />
  <style>
    /* page-specific STRUCTURE */
  </style>
</head>
```

**Two registry tiers** (`AKStyleRegistry` in `AKStyle.h`):

```objc
// before page CSS — the page wins at equal specificity (defaults, tweaks):
[AKStyleRegistry.sharedRegistry registerCSS:@".brand { font-style: italic; }"
                                      named:@"pilot-tweaks"];
// after page CSS — wins over the page (theme swaps like Light mode):
[AKStyleRegistry.sharedRegistry registerCSS:lightCss named:@"mode" overridingPageCSS:YES];
```

- Cascade order: default registry sheets → `<link>`/`<style>` in document
  order → overriding registry sheets → inline `style="…"` (inline always wins).
- Sheets are keyed by name; re-registering replaces the sheet. Changes take
  effect on the next parse **or** the next `ak_relayout` of a built page
  (`ak_relayout` re-parses the merged CSS, re-resolves every element from the
  metadata recorded at parse time, re-applies and re-layouts; structural CSS
  — `display:none`, `overflow`, `min-width/min-height` — is not re-evaluated).
- `background-image: none` clears an image inherited from an earlier sheet
  (needed when a light palette must drop a dark texture).

**Light/Dark in the demo:** dark is the baked-in `theme.css` default, so the
switch is: dark = `removeSheetNamed:@"mode"`, light = register
`theme-light.css` as the overriding `"mode"` sheet, then `ak_relayout`.
The switch is `<input type="checkbox" role="switch">` → `NSSwitch`.

- Specificity is approximate (as everywhere else in AppKitty): rules are
  merged in stream order, so a descendant selector like `.nav button` can
  beat a plain class from an earlier sheet — use a more specific selector
  (`.nav .btn-primary`) or repeat the rule later in the cascade.

## Tables

```html
<table data-outlet="regionTable">
  <tr><th>Region</th><th>Uptime</th></tr>
  <tr><td>us-east</td><td>99.98%</td></tr>
  <!-- …more rows… -->
</table>
```

- `<table>` becomes an `NSTableView` wrapped in an `NSScrollView` (the same
  pairing as a XIB). It is block-level, takes the container's available width,
  and reserves a default height (header + N rows, clamped 120–240 px) that
  CSS `height` can override; it resizes via autoresizing masks, no re-layout.
- `<th>` cells become the column prototypes: title text, plus `font`/`color`/
  `width` from the cell's CSS (e.g. `th { font-weight: bold; }` and
  `<th style="width: 70px;">`).
- **Static mode** (no `data-datasource`): the `<td>` rows feed the table
  through an internal `AKTableDataSource` — the owner never implements a
  data source.
- **Dynamic mode**: add `data-datasource` to use the owner's data source and/or
  `data-delegate` to use the owner's delegate. The owner implements
  `numberOfRowsInTableView:` and `tableView:objectValueForTableColumn:row:`
  (and delegate callbacks such as `tableViewSelectionDidChange:`).
- `data-outlet` and `id` on the `<table>` resolve to the `NSTableView` inside
  the scroll view (the wrapper is just the XIB-style container).

## Notes / PoC scope

- **Styled buttons** (`background-color` on a push `<button>`): drawn as a
  flat (`bordered = NO` — which also suppresses the hosted SwiftUI capsule)
  `NSButton` whose background, rounded corners and border are painted on the
  button's own `CALayer`, with the title recolored via an attributed title.
  Recent macOS hosts `NSButton` in a SwiftUI-backed view that ignores
  `bezelColor`/`contentTintColor` and paints its own capsule even when the
  cell is bezeled — `bordered = NO` is the reliable suppression.
  CSS `padding` on buttons enlarges the fitted title rect
  (clickable pill, centered title); checkboxes/radios keep native chrome.
  Press feedback is drawn by the framework (`AKFlatButton` darkens the layer
  fill for the duration of the press — the suppressed hosted capsule no
  longer provides one).
- **Browser parity**: `theme.css` normalizes the browser's UA button chrome
  (`border: none; box-shadow: none;` plus explicit padding/radius/font on
  `button`) so the standalone render matches the app's flat, layer-drawn
  buttons pixel-for-pixel (AppKitty ignores `border:none`/`box-shadow` and
  applies the padding/radius through its own paths).

- A text field's `data-action` fires when editing ends — for example,
  pressing **Return** in the field (e.g. the login password field
  bound to `signIn:`), or moving focus away.
- Binding attributes use the unified, HTML5-valid names `data-outlet` /
  `data-action` (plus the table-only `data-datasource` / `data-delegate`).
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
  align-items, gap, `flex-wrap: wrap`).
- Not implemented: `flex-grow`/`flex-shrink` factors, `flex-basis`, the
  `*-reverse` directions, column wrapping, `align-content`. Without
  `flex-wrap`, an overflowing row shrinks its widest label (a
  flex-shrink approximation); with `flex-wrap: wrap`, items instead pack
  into lines that fit, each line justified and cross-aligned on its own
  (gap doubles as the line spacing).
- HTML must be well-formed (XML-compatible); `<style>` blocks are collected and
  applied to following elements. Beware: `<` / unquoted attribute values inside
  CSS comments still break the XML parse.
- CSS selector lists (`.btn-primary, .btn-ghost { … }`) are supported — one
  rule per comma-separated part, stream order preserved.
- `elementById` is stored on the owner via `objc_setAssociatedObject`, so no
  `NSViewController` subclassing is required.
- Static framework + `-ObjC` link flag ensure the category is loaded.

## Known cosmetic gaps

- The Reports table shows a ~5px sliver below the last row (bottom inset of
  the modern NSTableView style); harmless.
- Native controls (checkbox glyphs, pop-up buttons) follow the window
  appearance, not the page palette — on dark pages a light checkbox is
  low-contrast until the OS appearance switches. Placeholders are tinted
  with a muted version of the field's text color; typed text renders on
  dark fields, but AppKit does not paint the placeholder *hint* itself in
  the dark-appearance configuration (light theme is unaffected).
- Styled editable fields (text/textarea with `background-color`) draw
  their CSS surface via cell background + layer fill with the bezel off;
  the hosted SwiftUI field surface wins over either one alone.
- Hosted editable fields anchor their glyphs at a fixed ~2-3pt top inset,
  so they get the control's natural height (vertical CSS padding
  affects width only for these fields) — padding-inflated frames
  pushed the text off-center.
- Injected screens: `ak_relayout` recursively re-styles attached subviews, but
  its explicit layout pass is rooted at the controller's root. The showcase
  re-injects the current screen on theme swaps so that page also gets a fresh
  parse/layout; structural CSS changes are not re-evaluated by a restyle.
