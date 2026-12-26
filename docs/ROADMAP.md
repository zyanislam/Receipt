# Roadmap

Each milestone ends with something that works on a phone.

## M0 — Setup
- [x] Xcode project (SwiftUI, iOS 18, Swift 6 strict concurrency)
- [x] Local package `Packages/SplitKit` with a test target
- [x] Folder layout from ARCHITECTURE §3, placeholder `Tokens.swift`
- [x] SwiftData `VersionedSchema` v1 with the models in DATA_MODEL.md

## M1 — Split engine (no UI)
- [x] `Money` type
- [x] Parsing/formatting helpers (`Money(decimal:exponent:)`, app `MoneyFormatter`)
- [x] Weighted split + rounding (SPLIT_RULES §5), E7 and E8
- [x] Expense splitter: equal, excluded, fixed, extra (E1–E4), validation (E13)
- [x] Coverage + chains/cycles (E5, E12), combined case E6
- [x] Hangout totals + fixed-for-hangout (E9)
- [x] Settlement simplified + direct, payments, edit-after-payment (E10, E11)
- [x] Explanation lines, property tests

**Done when:** every worked example passes and property tests are green.

## M2 — The basic loop
- [x] People: add, edit, archive; "Me" created on first launch
- [x] New hangout: title, date, pick people
- [x] Add expense: amount, title, payer, participants (equal split only)
- [x] Hangout detail: per-person totals
- [x] Settle: transfers, check off / uncheck

**Done when:** you can use it at a real hangout with an equal split.

## M3 — Exceptions
- [x] Member rule sheet: fixed, excluded, weight, extra items, covered by
- [x] Hangout-scope rules (excluded all night, covered all night, fixed for the night)
- [x] Live preview + inline validation errors in the expense editor
- [x] Breakdown view (explanation lines)
- [x] Amount calculator: subtotal + tax % + tip %

## M4 — Memory and tracking
- [x] Home list: Open / Settled, "3 of 5 paid"
- [x] Partial payments, payment method + note
- [x] Coverage IOUs
- [x] People tab: outstanding per person across hangouts, history
- [x] Friend groups
- [x] Search and filter (unpaid only)

## M5 — Sharing and settings
- [x] Share text summary (whole hangout / per person)
- [x] Settings: currency, rounding unit, settlement style, payment instructions
- [x] Export data (JSON/CSV)
- [x] Import a JSON backup (add to what's here, or replace everything)

## M6 — Your design
- [x] Apply your visual design to `DesignSystem` (tokens + components): C · Receipt, see DESIGN.md
- [x] Settle-up style switch on Settle up
- [x] App icon (light, dark, tinted), launch screen + splash, mark in the nav bar (`scripts/render-mark.swift`)
- [x] Empty states, haptics, animations

## M7 — Polish
- [x] Renamed the app to Receipt (the code followed in 0.17.2)
- [x] Accessibility pass: Dynamic Type (rows and buttons stack at accessibility sizes), VoiceOver
      labels in words for amounts, check boxes and arrows (`SpokenText`), contrast (all text ≥ 4.5:1,
      Increase Contrast colours)
- [x] Share as image card: a torn-paper receipt PNG from the hangout's Share menu and Settle up

## M8 — Friendlier to use
- [x] Amounts never wrap; whole amounts drop ".00"
- [x] Settle up: Mark paid, Paid part and Remind on every row, Undo bar, "All square" at the end
- [x] Save buttons say what's missing; payer and name chips in the expense editor
- [x] First-run screen, All/Unpaid filter, paid meter, swipe or long-press to settle
- [x] Appearance setting: System, Light or Dark
- [x] People, person and breakdown screens in the Receipt style

## M9 — Email and confirming
- [x] Emails on people (schema version 2, backup format 2; version 1 of both still opens)
- [x] `server/`: emails who owes, "I've paid" and "Yes, I got it" pages, reminders, stop emails
- [x] Settle up: Email, Email all, Say I paid, and a "Says paid" section to confirm in the app
- [x] A payment counts only once the receiver (or you) confirms it
- [x] Put the service online (`server/setup.sh`, sends through Gmail) and try it with a real email
- [x] 0.9.1: pop-ups, icon badge, a bell with Activity, and payments to confirm on the home screen
- [x] 0.9.1: emails written as short notes with a visible link, so fewer land in spam
- [x] 0.9.2: "Did it arrive?" is a bold blue card, on Hangouts, in the hangout, in Settle up and in Activity
- [x] 0.9.3: a sample hangout to add and remove from Settings
- [x] 0.9.4: an original logo, "The exception"

## M10 — A livelier home
- [x] Balance on a torn ink-black slip; friends with something open in a strip, one tap from their page
- [x] Hangouts as cards with a picture (guessed from the words), who came, and where things stand
- [x] People as profile circles, ringed by who owes whom, with photos (schema version 3, backup format 3)
- [x] 0.10.1: a slower splash with the maker's name, and an empty home page that matches the full one
- [x] 0.10.2: calmer: colour only for money and photos, less on each card, and the maker's name at the foot of the splash

## M11 — Receipts
- [x] Scan one receipt or several with the camera or from photos; read on the phone (`ReceiptReader`, `ReceiptParser`)
- [x] Say who had what; tax, tip and discounts follow it (`ReceiptSplit`, SPLIT_RULES.md §11)
- [x] Each receipt becomes an expense; its photo and text are kept with the hangout and can be searched (schema version 4, backup format 4)

## M12 — Backups
- [x] Automatic backups to a folder you choose (iCloud Drive): after changes, one a day, ten kept (`BackupService`)
- [x] An empty app never replaces a backup, each file is read back, and home says when backups have stopped working

## M13 — Lock
- [x] Optional Face ID, Touch ID or passcode lock; hides the app in the app switcher (`AppLock`, `LockWindow`)

## M14 — Several payers
- [x] More than one person can pay an expense; one of them covers the rest (SPLIT_RULES.md §6, schema version 5, backup format 5)

## M15 — Send link
- [x] Send a friend's "I've paid" page through any app, with no email address (`MailService.link`, `AskMenu`)
- [x] Update the online service (`npx wrangler deploy`)
- [ ] Try a link in WhatsApp and Messenger

## M16 — Spending
- [x] What hangouts cost you, by month or year, with what for and who with (`SpendingService`, `SpendingView`)
- [x] 0.16.1: reads long, small and awkward receipts: tries several ways until the items add up (`ReceiptReader`, `ReceiptParser`)

## M17 — Widget
- [x] A small Home Screen widget with your balance, hidden while the lock is on (`WidgetService`, `Widget/`)
- [x] 0.17.1: the store stays where it was when the app gained a shared folder

## M18 — What was on the receipt
- [x] A scanned expense keeps every item and price, and shows them (`ExpenseItem`, schema version 6, backup format 6)
- [x] 0.18.1: items can be fixed, added and removed after saving, next to the photo; balances never move

## M19 — Items decide
- [x] A scan stores who had what, not what it comes to: fixing a price, who had it or the total moves everyone's part (`ReceiptSplit.rules`, schema version 7, backup format 7)
- [x] Older scans keep the parts they stored

## M20 — Items without a photo
- [x] Type in items and who had them; on a new expense the total fills itself in until you type your own

## M21 — Smart scan
- [x] A camera that shoots only when you press the button (`ReceiptCamera`)
- [x] All photos of one go become one receipt; two different ones are asked about (`ReceiptStitcher`)
- [x] Apple's on-device model fixes spelling and helps when things don't add up; nothing it says is used unless the receipt agrees (`ReceiptHelper`, `ReceiptChecker`)
- [x] Says what it isn't sure about, and goes through it with you next to that line of the photo (`ScanQuestionsView`)
- [x] Asks about every name the model isn't sure of, the shop's too, and claims the sums but never the names (0.21.1)

## M22 — Bills in another currency
- [x] Pick a currency on one bill, and type the rate or what the bank charged (`BillCost`, SPLIT_RULES.md §12)
- [x] The next bill in that currency starts from the last rate
- [x] A scanned receipt's currency is read from it, and it can't be saved until you've said what it cost
- [x] Schema version 8, backup format 8
- [x] On the home page and under a friend, every currency has a line of its own, so no amount is cut off (0.26.1)

## M23 — Receipts worth posting
- [x] Ten designs for the shared receipt, each with its own shape, lettering and words (`ReceiptDesign`, `ReceiptLook`, `DesignedReceipt`)
- [x] A story size (1080 × 1920) without who came or who owes whom, and amounts you can hide (`ShareCard.story`)
- [x] Your own photo behind it; save to Photos or share. Each hangout remembers its design

## M24 — Spending on paper
- [x] Spending looks like the home page: the total and its bars on the black slip, cards on grey, friends as capsules. Tap a friend or a hangout to open it

## M25 — Swipe to settle
- [x] Swipe a friend to the left in a hangout, or hold their row, to mark everything they owe there as paid, with Undo
- [x] Their row shows it's paid, and bits of receipt fall when the last one pays. With Reduce Motion nothing moves or falls
- [x] Pressing a save button twice in a row saves once: it could make two hangouts, or count a payment twice (0.27.2)
- [x] A round tick that draws itself takes the place of the PAID and "All square" stamps, and the seals elsewhere are plain ticks (0.27.1)
- [x] A bill started while the last one is still closing no longer replaces it; a friend's name that's typed but not added still comes along (0.25.1)
- [x] Saving a scanned receipt with the keyboard still open no longer closes the app (0.25.2)

## M26 — Your year in receipts
- [x] Up to six story-sized receipts about a year: the numbers, the big one, who you saw most, the usual, the fastest payer and goodbye (`YearService`, `YearPage`, `YearView`)
- [x] On the home page from 20 December through January, and under Spending → Year at any time
- [x] Names and amounts are off until you turn them on, also inside titles people typed. Worked out from what's saved; nothing new is stored

## M27 — Friends pick their items
- [x] One link for the whole group: friends tap their name and tick what they had, with no app or account (`server/src/bill.ts`, `MailService+Picks`)
- [x] Nothing changes until you've looked at it: tick your own, fix what's wrong, see what everyone's part comes to, then use it (`BillPicks`, `PicksModel`, `PicksPage`)
- [x] An answer changes only that person's part. Sending a fixed bill again keeps the link and the other answers
- [x] What was online is deleted once the picks are used, or after 30 days
- [x] The online service has it (26 December 2026). Requests and links made by the version before keep working

## M28 — Who's paying?
- [x] Everyone round the table: a ring goes round and stops at whoever gets this bill (`WhoPaysModel`, `WhoPaysView`)
- [x] By luck, the same chance for everyone, or whoever owes the most. When people owe the same, or nobody owes anything, it says that luck decides
- [x] Tap someone to leave them out. The new bill starts with them paying; nothing is saved until you save it

## Later
- iCloud sync across your devices
- Settling up in another currency
