# Design

> **Placeholder.** You'll provide the visual design. This file lists what the design needs to cover so nothing is missed.

## Direction (so far)
Simple, aesthetically very clean. Calm, lots of space, numbers as the hero.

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
