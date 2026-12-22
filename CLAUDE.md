# CLAUDE.md

iOS app (SwiftUI + SwiftData) for splitting hangout costs. Read `docs/` before changing behaviour.

## Rules
- All money is `Int64` minor units (`Money`). Never `Double`. Parse input with `Decimal`.
- All split/settlement maths lives in `Packages/SplitKit` (Foundation only). `docs/SPLIT_RULES.md` is the spec; change the spec and its worked-example tests together.
- Store facts only (expenses, rules, payments). Never persist computed shares, balances or "paid" flags.
- Views use `DesignSystem` tokens/components only: no hard-coded colours, fonts or spacing.
- Views go through `AppServices` (from the environment), not `ModelContext`. Reading with `@Query` is fine.
- Anything in `Persistence/` and `Services/` must stay Foundation/SwiftData only (no SwiftUI), so it runs in the macOS test script.
- Keep view models and form state in `Features/` free of SwiftUI where possible: the macOS test script picks up every `Features/` file that doesn't `import SwiftUI`.
- SwiftData models stay CloudKit-compatible: optional/defaulted attributes, no `.unique`, optional relationships.
- Archive people, don't delete them.
- Changing the JSON export format means bumping `ExportArchive.version` and teaching `ImportService` to read the old one.
- Models are versioned: never edit a shipped schema (`SchemaV1.swift`). To change a model, freeze the current version in its own file, add the next one and a migration stage, and add a store made by the old app to `KittyTests/Fixtures`.
- The email service (`server/`) is optional and sends personal data online: only on the user's tap, only what one payment needs. No keys or addresses in the repo. A claim isn't a payment; only `MailService` turns a confirmed request into one, using the request's id so it can't count twice.
- Notifications are local (`App/Notifier.swift`): a free Apple team can't use push. `MailService.onNews` reports each answer once; your own answers aren't news. Keep the completion-handler delegate methods, the `async` ones crash on tap.
- Emails must go out under the sending account's own name (`MAIL_NAME`), not the name set in the app: with another name they landed in spam (tested 22 December 2026). Change one thing at a time when testing delivery.
- Commits: no AI co-author or attribution lines.

## Commands
- The Xcode project is generated: edit `project.yml`, then `xcodegen generate`. Never hand-edit `Kitty.xcodeproj`.
- Engine tests: `swift test --package-path Packages/SplitKit`
- App logic tests on macOS (models, mapper, services; no simulator): `scripts/test-core-on-mac.sh`
- Email service: `cd server && npm run check && npm test`; the user puts it online with `server/setup.sh`
- Install on the connected iPhone: `scripts/install-on-iphone.sh` (signing team is set in `project.yml`; the build number is the git commit count)
- Version: raise `MARKETING_VERSION` in `project.yml` with each roadmap milestone (M9 = 0.9.0)
- Redraw the mark (app icons, launch mark, nav-bar vector) into the asset catalog: `swiftc -O scripts/render-mark.swift -o /tmp/render-mark && /tmp/render-mark`. Don't hand-edit those images.
- App tests: `xcodebuild test -scheme Kitty -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`. On an 8 GB Mac the iOS 27 simulator starves everything else; use an iOS 18 one (UI tests take about 25 seconds there).
