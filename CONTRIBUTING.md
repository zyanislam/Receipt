# Contributing to Receipt

Thanks for having a look. Receipt is a personal project, so small, focused changes are the easiest to say yes to.

## Before you start
- **Found a bug?** Open an issue with what you did, what you expected and what happened. For a wrong amount, include the bill, who shared it and any exceptions. Please use made-up names.
- **Have an idea?** Open an issue first, so nobody builds something that won't fit. [ROADMAP.md](docs/ROADMAP.md) lists what's planned.
- **Found a security problem?** Don't open a public issue. Use *Security → Report a vulnerability* on GitHub.

## Set up
Follow [Get it running](README.md#get-it-running). The Xcode project is generated: edit `project.yml` and run `xcodegen generate`, never the `.xcodeproj` itself. Keep your own `DEVELOPMENT_TEAM` out of your commits.

## The rules that matter
1. **Money is whole cents** (`Money`, an `Int64`). Never `Double`.
2. **All split maths lives in SplitKit.** Change [SPLIT_RULES.md](docs/SPLIT_RULES.md), its worked examples and the code together.
3. **Store facts, not results.** Shares, balances and "paid" are always calculated.
4. **Use the design system.** No colours, fonts or spacing typed into a screen. [DESIGN.md](docs/DESIGN.md) has the interaction rules.
5. **Never edit a shipped database version.** Add a new one with a migration and a test store.
6. **It has to work for everyone.** Check dark mode, the largest text sizes and VoiceOver.
7. **No personal data or keys**, in code, tests or screenshots.

## Pull requests
- Work on a branch named after the change, brought up to date with `main` before it's merged. Nothing goes straight into `main`.
- One change per pull request, with a short note on *why*.
- Add a test for anything that calculates, stores or sends.
- For anything visible, add a screenshot in light and dark mode.
- All three suites must pass:

```bash
swift test --package-path Packages/SplitKit
scripts/test-core-on-mac.sh
cd server && npm ci && npm run check && npm test
```

By opening a pull request, you agree that your contribution is released under the [MIT licence](LICENSE).

## Writing
Plain words, short sentences. Buttons say what they do ("Mark paid"). Say balances in words ("You owe 1,200"), never a bare plus or minus.
