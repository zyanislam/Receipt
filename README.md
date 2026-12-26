<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-dark.svg">
  <img src="docs/images/logo-light.svg" alt="Receipt logo: an asterisk with one of its six arms pulled away" height="96">
</picture>

# Receipt

**Split the night, not the friendship.**

An iPhone app for splitting hangout costs with friends, including the awkward bits:<br>
the extra cocktail, the friend who left early, and who has *actually* paid.

![iOS 18+](https://img.shields.io/badge/iOS-18%2B-111111?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI and SwiftData](https://img.shields.io/badge/SwiftUI-SwiftData-2747D9)
![No app dependencies](https://img.shields.io/badge/third--party_code_in_the_app-none-111111)
[![MIT licence](https://img.shields.io/badge/licence-MIT-2747D9)](LICENSE)

[Features](#features) · [How the maths works](#how-the-maths-works) · [Get it running](#get-it-running) · [Under the hood](#under-the-hood) · [Contributing](CONTRIBUTING.md)

<br>

<img src="docs/screenshots/banner.png" alt="Three iPhones showing Receipt: friends as profile circles, the home page with a payment to confirm and a balance on torn paper, and the home page in dark mode">

</div>

## Why

Splitting a bill equally is easy. Real nights out aren't equal. Someone had their own drink, someone is paying for someone else, someone only joined for dessert, and two weeks later nobody remembers who still owes what.

Receipt treats those exceptions as normal, shows its working for every number, and keeps track until everyone is square. **Only you need the app.** Your friends just get a receipt.

## Features

<div align="center">
<img src="docs/screenshots/designs.png" alt="Friday dinner as six story-sized receipts: a cosy bistro bill, a ticket, a crumpled red slip, a diner check, an arcade game over screen and a newspaper front page">

**Ten receipts to pick from.** Send the full one to your friends, or post a story with your own photo behind it.<br>
A story leaves out who came and who owes whom.
</div>

<table>
<tr>
<td width="33%" align="center"><img src="docs/screenshots/expense.png" alt="Editing a $180 dinner split between five people, with a cocktail added for Maya and a fixed $20 for Sam" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/breakdown.png" alt="Maya's share explained line by line: a $12 cocktail, a $37 equal share and $10 of dessert" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/settle.png" alt="Settle up, with a blue card asking whether Maya's $59 arrived" width="250"></td>
</tr>
<tr>
<td valign="top"><b>Exceptions in one tap</b><br>Fixed amounts, extra items, double portions, not sharing, or someone else paying. For one bill or the whole night.</td>
<td valign="top"><b>Every number explained</b><br>Tap a name to see exactly why they owe what they owe.</td>
<td valign="top"><b>Settle up in fewer payments</b><br>Debts are netted. Check people off, record part payments, and undo mistakes.</td>
</tr>
<tr>
<td width="33%" align="center"><img src="docs/screenshots/share.png" alt="Picking a design for the shared receipt, with Bistro chosen: items, shares, who pays whom and a small smiling receipt" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/people.png" alt="Friends as round profile circles, ringed in blue if they owe you and orange if you owe them" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/home-dark.png" alt="The home page in dark mode" width="250"></td>
</tr>
<tr>
<td valign="top"><b>Send a real receipt</b><br>Pick a design, then save it or share it in any app. Or send it as text.</td>
<td valign="top"><b>It remembers</b><br>Balances follow people across hangouts. A ring round each friend shows who owes whom.</td>
<td valign="top"><b>Made with care</b><br>Dark mode, VoiceOver in plain words, large text and high contrast.</td>
</tr>
<tr>
<td width="33%" align="center"><img src="docs/screenshots/splash.png" alt="The splash screen: the logo alone in the middle, with Arizona in small letters at the bottom" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/empty.png" alt="The home page before the first hangout: a torn slip saying nothing to split yet, and an outlined card for the first one" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/detail.png" alt="A hangout: a payment to confirm, what was bought, the total and each person's share" width="250"></td>
</tr>
<tr>
<td valign="top"><b>A quiet start</b><br>Just the mark, and Arizona, who made it.</td>
<td valign="top"><b>Nothing to set up</b><br>No account. Add your first hangout, or look around with a sample.</td>
<td valign="top"><b>One page per night out</b><br>What was bought, who owes what, and anything waiting for you.</td>
</tr>
<tr>
<td width="33%" align="center"><img src="docs/screenshots/scan-review.png" alt="A scanned receipt from Green Garden: everything adds up, with its items and who had what" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/scan-question.png" alt="The app asking what a worn line says, next to that line cut out of the photo" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/scan-list.png" alt="Two scanned receipts, Green Garden and Corner Cafe, with their totals and a button to add both" width="250"></td>
</tr>
<tr>
<td valign="top"><b>Scan the receipt</b><br>Take one photo, or several of a long one: they become one receipt. Then tap who had what; tax and tip follow what each person ordered.</td>
<td valign="top"><b>It asks when it can't tell</b><br>A line it couldn't read is shown next to the photo for you to fix. If the items don't add up to what's printed, it says so.</td>
<td valign="top"><b>The whole evening's</b><br>Add as many receipts as you have. All of it is read on the iPhone, and each photo is kept, so you can search for "pizza" a year from now.</td>
</tr>
<tr>
<td width="33%" align="center"><img src="docs/screenshots/paid.png" alt="A hangout with a blue tick on Leo's row, who just paid" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/spending.png" alt="Spending: December's total and a bar for each month on a torn black slip, then what it went on and who with" width="250"></td>
<td width="33%" align="center"><img src="docs/screenshots/story.png" alt="A story-sized receipt that looks like a boarding pass from home to Friday dinner" width="250"></td>
</tr>
<tr>
<td valign="top"><b>Swipe to settle</b><br>Swipe a friend's row and a tick shows it's paid. When the last one pays, bits of receipt fall down the page.</td>
<td valign="top"><b>See where it goes</b><br>Your own share by month or year: what it was for, and who you were with.</td>
<td valign="top"><b>Made for stories</b><br>Full screen, with your photo behind it if you like. Hide the amounts and the total is "Priceless".</td>
</tr>
</table>

**Also in there:** "Who's paying?" picks who gets the next bill, by luck or by who owes the most · every scanned item and its price kept with the expense · a Home Screen widget · payment links for WhatsApp or any other app · friends tick what they had on their own phone, with one link · several payers on one bill · bills in another currency, at your own rate · your year in receipts · Face ID lock · automatic backups to iCloud Drive · profile photos · tax and tip calculator · saved groups · rounding to whole amounts · search · pop-ups and an activity list · JSON backup and restore · CSV export · a sample hangout to play with (Settings → Try it out).

### Optional: payments both sides agree on

Connect the small [email service](server/README.md) in this repo, and friends can answer without installing anything. A payment only counts once the person who's owed says it arrived.

```mermaid
flowchart LR
    A["You send a link<br>or an email"] --> B["Friend gets<br>their share"]
    B --> C["They tap<br><b>I've paid</b>"]
    C --> D{"Did it<br>arrive?"}
    D -- "Yes, I got it" --> E["Paid ✓"]
    D -- "Not yet" --> B
```

The same service lets friends say what they had: scan the bill, drop one link in the group chat, and everyone ticks their own items. You check it before anything changes.

It runs on your own free Cloudflare account and sends from your own Gmail.

## How the maths works

A real one from the screenshots. Dinner was **$180**. Maya had a $12 cocktail, and Sam said he'd put in exactly $20.

| | | |
|---|---|---:|
| Maya's cocktail | hers alone | $12 |
| Sam | fixed | $20 |
| What's left | $180 − $12 − $20 | $148 |
| **You, Maya, Leo and Priya** | $148 ÷ 4 | **$37 each** |
| **Maya in total** | $37 + $12 | **$49** |

- **No cent goes missing.** Money is whole cents, never floating point, and shares always add up to the bill.
- **Same input, same answer.** Leftover cents are handed out by a fixed rule, never at random.
- **Nothing calculated is stored.** Only facts are saved: expenses, rules and payments. Edit an old bill and everything after it is right.

The full specification, with worked examples that double as tests, is in [SPLIT_RULES.md](docs/SPLIT_RULES.md).

## Get it running

You need a Mac with a recent Xcode and [Homebrew](https://brew.sh). A free Apple ID is enough.

```bash
git clone https://github.com/zyanislam/Receipt.git
cd Receipt
brew install xcodegen
xcodegen generate
open Receipt.xcodeproj
```

Pick an iPhone simulator and press Run. Then try **Settings → Try it out → Add a sample hangout**.

**On your own iPhone:** set `DEVELOPMENT_TEAM` in `project.yml` to your team ID, change `APP_BUNDLE_ID` there if Xcode says it's taken, connect the phone and run `scripts/install-on-iphone.sh`. With a free Apple ID the app stops opening after 7 days; run the script again and your data is still there.

**The email service** is optional: `server/setup.sh` walks you through it. See [server/README.md](server/README.md).

## Under the hood

```mermaid
flowchart TD
    UI["<b>Features</b><br>SwiftUI screens"] --> S["<b>Services</b><br>use cases, no UI code"]
    UI -.-> DS["<b>DesignSystem</b><br>tokens and components"]
    S --> P["<b>Persistence</b><br>SwiftData, facts only"]
    S --> K["<b>SplitKit</b><br>all money maths, Foundation only"]
    S -. optional .-> M["<b>server</b><br>Cloudflare Worker + SQLite"]
```

- **SplitKit** is a separate Swift package with no idea there's an app around it, so every rule can be tested in milliseconds.
- **The phone is the source of truth.** The email service only ever holds the payments you asked about.
- **Upgrades are tested against a real old database**, so updating the app never costs you your history.

| Tests | Run them |
|---|---|
| Split engine | `swift test --package-path Packages/SplitKit` |
| App logic, no simulator needed | `scripts/test-core-on-mac.sh` |
| Email service | `cd server && npm ci && npm test` |

<details>
<summary><b>Docs</b></summary>

| | |
|---|---|
| [PRODUCT.md](docs/PRODUCT.md) | What it does, and every kind of exception |
| [SPLIT_RULES.md](docs/SPLIT_RULES.md) | The exact maths, rounding and settling up |
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | Layers, folders, data flow |
| [DATA_MODEL.md](docs/DATA_MODEL.md) | What's stored, and the backup format |
| [DESIGN.md](docs/DESIGN.md) | The receipt look and the interaction rules |
| [ROADMAP.md](docs/ROADMAP.md) | What's done and what's next |

</details>

> **The logo** is the asterisk printed on receipts: six friends round a table, and one who pays differently.
>

## Privacy

No account, no ads, no tracking. Everything stays on your iPhone, receipt photos included. If you connect the email service, only what you ask friends about goes online, to your own server. Payments are deleted 30 days after they're settled, or after 90 days without an answer. A bill friends pick from (its items, prices and their names, never the photo) is deleted as soon as you use their picks, or after 30 days.

## Contributing

Ideas, bug reports and pull requests are welcome. Start with the [guidelines](CONTRIBUTING.md); they're short.

## Licence

[MIT](LICENSE). Use it, change it and share it; just keep the copyright notice.
