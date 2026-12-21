# Kitty

A clean, personal iOS app for splitting hangout costs with friends: equal splits, exceptions (pay more, not sharing, fixed amounts, someone covering someone), saved history, and check-offs for who has paid.

*Kitty is a working name. Other options: Pitch In, Chip, Evenly, Square Up, Halves, Fairshare, Spot Me.*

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

## Status
M0 and M1 done: project setup, and the split engine with every worked example and property tests passing. Next: M2, the basic loop (people, hangouts, equal split, check-off).
