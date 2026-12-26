# Design

> **Chosen: C · Receipt** (21 Dec 2026). Paper and ink, monospaced figures and capitals, dashed rules, dotted leaders, drawn check boxes (typed `[x]` until M8). Tokens in `DesignSystem/Tokens.swift`, pieces in `DesignSystem/Components/Receipt.swift`. Dark mode is the same receipt reversed.

## Direction (so far)
Simple, aesthetically very clean. Calm, lots of space, numbers as the hero.

## M6 candidate directions (C chosen)
Mock-ups of Hangouts, Hangout and Settle up in three directions, all using the same example (Dhanmondi dinner, ৳6,400): https://claude.ai/artifact/GRw78nfz5bKZBmggT41nGU (private to the owner).

| | A · Paper | B · Night | C · Receipt |
|---|---|---|---|
| Feel | Warm, quiet, iOS-native | Dark, bold tiles | Till slip, monospaced |
| Ground / surface | `#F6F4EF` / white cards | `#0E0F11` / `#1A1B1F` tiles | White, dashed rules |
| Ink / secondary | `#17171A` / `#6B6A66` | `#F3F3F1` / `#9A9CA3` | `#111111` / `#5E5E5E` |
| Owed to you / you owe | `#1F5FA6` / `#A84E0A` | `#8AB8FF` / `#FFB36B` | `#2747D9` / `#B5470F` |
| Type (mock-up → iOS) | Inter → SF Pro | Space Grotesk + Inter → SF Pro Rounded + SF Pro | IBM Plex Mono + Sans → SF Mono + SF Pro |
| Rules shown as | Grey pill under the name | Pill on a person tile | Mono caption under the name |
| Paid state | Blue check circle, half-ring for partial | Whole tile turns blue | `[x]` / `[/]` / `[ ]`, struck through |

Owed/owe use blue/orange (not green/red) so they stay distinct for colour-blind users. Whichever is picked becomes `Tokens.swift` values plus the components listed below; mixing (e.g. A's layout with C's numbers) is fine.

## What the design should define
**Tokens:** colours (background, surface, text primary/secondary, accent, positive = owed to you, negative = you owe), light + dark; type scale (with a monospaced-digit style for amounts); spacing; corner radii; shadows/materials.

**Components:**
- Amount text (large / inline, positive / negative / settled)
- Person chip / avatar (emoji or initials + colour)
- Hangout card
- Expense row
- Member row with rule badge ("Fixed 600", "Not sharing", "Covered by Rafi", "2×")
- Check-off row (unpaid / partial / paid)
- Rule sheet controls (segmented choice + amount field)
- Breakdown line
- Empty states, error banner (validation)

**Screens:** see PRODUCT.md §7.

**Motion:** check-off feedback, live share updates while typing, sheet transitions.

## How it's applied
Only through `DesignSystem/Tokens.swift` and `DesignSystem/Components/` (ARCHITECTURE §7).

## Shared receipts (0.23.0)
The picture you send is yours to dress up, so it's the one place where the app's calm, colour-means-money rules don't apply. Everything it uses is in `DesignSystem/ReceiptLook.swift`, at fixed sizes: it has to look the same wherever it's sent.
- A new design needs its own shape or lettering and its own words, not just other colours. Small print stays readable (4.5:1).
- Test it with a long title, nine bills, a photo behind it and hidden amounts.
- A story can be seen by anyone: it only gets what `ShareCard.story` leaves in it. No names, nobody's debts, no payment details.
- No drawn people. The Bistro's character is a receipt.

**Your year (0.26.0)** uses the same designs with words of its own (`ShareCard.Wording`), one thing per receipt. It only says what's true and kind: a page without enough to say is left out, currencies are never compared or added up, and nobody is ever the slowest.

## Interaction rules (M8, 22 Dec 2026)
- Every action is a visible, labelled button. Swipes and long presses only repeat what a button already does.
- One filled button per screen, pinned to the bottom. When disabled it says what's missing ("Enter an amount").
- Monospaced capitals are for captions and headers; buttons and chips use sentence case.
- Say balances in words ("You owe 1,200"), never a bare + or −. In a list, let the heading say it once (People: "Owes you", "You owe").
- Explain only what isn't obvious; a list row is a name and an amount.
- Settling is the moment to celebrate: a round tick that draws itself when one person pays, falling paper when everyone has. No rubber stamps or tilted badges (26 Dec 2026). Only when a payment was added, never because a bill changed. Nothing else in the app moves for fun, except the ring in "Who's paying?", which is ink like everything that isn't money.
- Anything marked by mistake can be undone straight away (`UndoBar`).
- Something only you can answer gets an `AttentionCard`: solid blue, a big amount, full-size buttons. Nothing else is that loud.
- Colour means money (blue is owed to you, orange is what you owe) or a real photo. Initials, pictures and everything else are ink and grey.
- When a screen feels full, take something away: say each thing once (no meter beside "1/4 paid").
- Home and Spending are cards on grey (`receiptList(paper:)`), with the most important number on the black slip; every other screen is one sheet of paper with dashed rules.
- Amounts stay on one line (`AmountText`), and drop ".00" when whole.
