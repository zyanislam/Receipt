# Receipt

A clean, personal iOS app for splitting hangout costs with friends: equal splits, exceptions (pay more, not sharing, fixed amounts, someone covering someone), saved history, and check-offs for who has paid.

*The app is called **Receipt**. The code, Xcode project, bundle ID (`app.kitty.Kitty`) and repo keep the working name Kitty.*

## Docs
| File | What's in it |
|---|---|
| [docs/PRODUCT.md](docs/PRODUCT.md) | What the app does, scenarios, screens, open questions |
| [docs/SPLIT_RULES.md](docs/SPLIT_RULES.md) | Exact split maths, rounding, settlement, worked examples (= tests) |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Stack, layers, folders, SplitKit API, testing |
| [docs/DATA_MODEL.md](docs/DATA_MODEL.md) | SwiftData models |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Milestones M0–M6 and later |
| [docs/DESIGN.md](docs/DESIGN.md) | Placeholder for the visual design |

## Stack
SwiftUI · Observation · SwiftData · Swift 6 · iOS 18+ · local `SplitKit` package for all money maths · Swift Testing.

## Getting started
```bash
brew install xcodegen
xcodegen generate
open Kitty.xcodeproj
```
Engine tests: `swift test --package-path Packages/SplitKit`
App logic tests without the simulator: `scripts/test-core-on-mac.sh`
Install on a connected iPhone: `scripts/install-on-iphone.sh` (with a free Apple ID, run it again every 7 days; your data is kept)

## Status
M0–M5 done: project setup, the split engine, the basic loop, exceptions in the UI, memory and tracking, and sharing and settings (share summaries, defaults, per-hangout settings, JSON/CSV export and JSON import). Next: M6, your visual design.
