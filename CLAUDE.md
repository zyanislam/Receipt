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
- A bill can be in another currency (SPLIT_RULES.md §12): its printed total, items and calculator inputs are in the bill's, everything else in the hangout's. Never convert without the user's rate or cost, and never store the rate.
- Your year in receipts hides names by looking for them in typed titles too (`NameHider`). Anything new that prints a title there goes through it, and `YearTests` must be able to see it.
- A shared story is public: draw only what `ShareCard.story` leaves in. The photo behind a receipt is never kept.
- A sheet with something to type in gets `.id(…)` from its own item, with a new id each time it's opened. SwiftUI otherwise keeps what was typed when it's opened while still closing: a new bill replaced the last one (0.25.1).
- Never bind a field to `$list[index]`: use `$list.following(value)`. A field that's still being typed in reads its text once more when it closes, and crashed when its row had just gone (0.25.2).
- A page that saves something new and closes does it through `Once`: its buttons still work while it slides away, and a quick second press saved it again (0.27.2). "Mark paid" checks `isOpen` first.
- Archive people, don't delete them.
- Changing the JSON export format means bumping `ExportArchive.version` and teaching `ImportService` to read the old one.
- Models are versioned: never edit a shipped schema (`SchemaV1.swift` to `SchemaV7.swift`). To change a model, freeze the current version in its own file, add the next one and a migration stage, and add a store made by the old app to `ReceiptTests/Fixtures`.
- The email service (`server/`) is optional and sends personal data online: only on the user's tap, only what one payment needs. No keys or addresses in the repo. A claim isn't a payment; only `MailService` turns a confirmed request into one, using the request's id so it can't count twice.
- What friends tick on a bill (`MailService+Picks`) is a suggestion: never save it to the bill before the user taps "Use these". An answer may only change that person's own part, and nothing about a bill goes online without a tap on the link button.
- Something that changes while it's open (friends' answers) is a pushed page or a sheet from `RootView`, not a sheet from a page that shows the same data: on the Mac such a sheet closed and opened itself again (25 December 2026).
- Notifications are local (`App/Notifier.swift`): a free Apple team can't use push. `MailService.onNews` reports each answer once; your own answers aren't news. Keep the completion-handler delegate methods, the `async` ones crash on tap.
- Emails must go out under the sending account's own name (`MAIL_NAME`), not the name set in the app: with another name they landed in spam (tested 22 December 2026). Change one thing at a time when testing delivery.
- Photos go through `PhotoData` only: small JPEGs with no location. Receipts are read on the phone, and a `ReceiptRecord` is a keepsake: never calculate from it. An expense with `itemsDecide` works people's parts out from its items each time (SPLIT_RULES.md §11): never store those parts as rules, or they're charged twice. They never leave the phone except in the user's own backups.
- Backups must never destroy a good copy: an empty store isn't backed up, a file is read back before old ones go, and only files matching `BackupService.isBackup` are deleted.
- The store stays in the app's own folder: keep `groupContainer: .none` in `AppEnvironment`, or updating hides everyone's data (checked on an iPhone 24 December 2026).
- The widget (`Widget/`) can't open the store: it reads `WidgetBalance`, the two totals as text. Never put names, hangouts or a locked app's amounts in it. iOS limits redraws, so ask for one only when the file changed.
- Never work on `main`. Each piece of work gets its own branch (`face-id-lock`), pushed to GitHub as it goes. Bring it up to date with `main` and pass every test on the Mac and the iPhone before it's merged, and merge only when the user says so. Once it's in `main`, delete the branch on GitHub and here (`git branch -d`, never `-D`).
- `APP_BUNDLE_ID` in `project.yml` is the app's identity on the phone and the only place the old name is left. Never change it without a plan for the user's data; everything else that needs it reads it from the bundle.
- Commits: no AI co-author or attribution lines.

## Commands
- The Xcode project is generated: edit `project.yml`, then `xcodegen generate`. Never hand-edit `Receipt.xcodeproj`.
- Engine tests: `swift test --package-path Packages/SplitKit`
- App logic tests on macOS (models, mapper, services; no simulator): `scripts/test-core-on-mac.sh`
- Email service: `cd server && npm run check && npm test`; the user puts it online with `server/setup.sh`
- Install on the connected iPhone: `scripts/install-on-iphone.sh` (a stripped release build; signing team is set in `project.yml`; the build number is the git commit count)
- Version: raise `MARKETING_VERSION` in `project.yml` with each roadmap milestone (M9 = 0.9.0)
- Redraw the mark (app icons, launch mark, nav-bar vector) into the asset catalog: `swiftc -O scripts/render-mark.swift -o /tmp/render-mark && /tmp/render-mark`. Don't hand-edit those images.
- App tests: `scripts/test-core-on-mac.sh`, then a real iPhone on the latest iOS (27 now), after asking. **Don't test on iOS 18** (decided 24 December 2026); it's still the minimum version, so don't use newer API without a check.
  - On the iPhone, use a separate copy with another bundle ID and made-up data, never the installed app, and remove it afterwards. A free Apple account allows 3 apps on a phone, so there's no room for the UI test runner: `ReceiptUITests` only builds.
  - The iOS 27 simulator never settles on an 8 GB Mac.
- The on-device model (`ReceiptHelper`) makes things up: from a photo alone it reported dishes that weren't there. So give it text, not pictures; only the names when it fixes spelling (with more, it translates them); and never use an answer `ReceiptChecker` can't confirm on the receipt. Everything must work without it: it's missing on older iPhones and on this Mac.
- The model says it's sure of nonsense and Vision's confidence is 1.00 even for misread words (iPhone, 24 December 2026). So only a one-letter slip is corrected unasked, and the app claims the sums, never the names.
- Never claim to be sure of a scan that isn't: an unread name, a gap or a second receipt is a question (`ScanModel.questions`), not a guess.
- Reading receipts: run one Vision job at a time on the Mac; two at once make it fail. A reading is judged by whether its items add up to the printed total.
- Screenshots, for the README or anywhere else: from the latest iOS, with made-up people shown as the app shows them (a letter, never a drawn face). They live in `docs/screenshots`; when they change a lot, give the banner a new name so browsers don't show an old copy.
