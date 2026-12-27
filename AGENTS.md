# AppKitty — agent notes

## Tooling rules (learned the hard way)

- **NEVER use the `read` tool on PNG/image files.** Reading a PNG via `read`
  crashes the vision/image pipeline server (observed repeatedly during the
  Light/Dark + button-render sessions — the server died and sessions had to
  be restarted). Use the `describe_image` tool for all image analysis
  (screenshots, snapshots, diagrams).
  - For crops/zooms of an existing PNG, crop with `sips` first
    (`sips -c H W --cropOffset Y X in.png --out crop.png`), then run
    `describe_image` on the crop.
  - `screencapture` is unavailable in this environment; use the app's
    headless snapshot hook instead (`AK_SNAPSHOT=/tmp/x.png`). The pilot also
    supports `AK_PAGE=web|modern|login|app`, `AK_NAV=Reports|Settings`,
    `AK_TOGGLED=1`, and `AK_TYPE=secret`; SwiftDemo supports `AK_DARK=1`,
    `AK_SCREENSHOT=1`, and `AK_TYPE=1` — see README "Build & run".

## Project quick facts

- macOS/Cocoa framework: HTML + CSS instead of XIB. `AppKitty/` = framework,
  `TestApp/` = Objective-C demo ("AppKitty Pilot"), `SwiftDemo/` = Swift MVC demo.
- Build both demos with:
  `xcodebuild -project AppKitty.xcodeproj -target AppKittyTest -configuration Debug build`
  and `xcodebuild -project AppKitty.xcodeproj -target SwiftDemo -configuration Debug build`.
  `-target` builds land in `build/Debug`; the schemes are AppKitty, AppKittyTest,
  and SwiftDemo (scheme builds may use DerivedData).
- HTML must be XML-well-formed — even `<` / unquoted attributes inside CSS
  comments inside `<style>` break the parse (silently: empty page).
- Vision tool (`describe_image`) may be misconfigured (`model not found`);
  if so, report it rather than falling back to `read` on PNGs.
