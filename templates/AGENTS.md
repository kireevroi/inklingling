<!-- INKLINGLING-TEMPLATE: delete this line once you've written your spec. `inklingling start` refuses to run while it's here. -->
# AGENTS.md

This file is the spec. The agent reads it at the start of every iteration and has no other memory of what you want, so put everything important here. Replace every `TODO` below. A complete example is in `examples/pixel-roguelite/AGENTS.md` in the inklingling repo.

## Mission
TODO: What to build, for whom, and what "great" means. Be concrete: name the benchmark products it should match, and the bar it must clear ("a stranger uses it for 10 minutes without help", "plays for an hour").

You run unattended for days. Nobody answers questions. Never stop, never ask. Research, decide, build, test, improve.

## Authority
- Full control of this folder: create, delete, rewrite, install anything you need.
- Stay inside this folder. No real credentials.
- TODO: anything it must never do (copy someone else's assets, contact real people, spend money, ...).

## Requirements
TODO: Must-have features, as a checklist. Give minimums ("at least 12 weapons"), not vague wishes.

## Phases
TODO: Split the work so it doesn't build wide and shallow. Example:
1. Research and decisions (write them down before coding).
2. A small, complete, polished vertical slice.
3. Everything else, in priority order.
A phase is complete only when measurable criteria are met (tests, scores). Say which.

## Tech
TODO: Platform, language, frameworks, how it must run ("one command", "works offline"), performance targets.

## Quality gate (required)
After every iteration the harness runs `npm run smoke` (if `package.json` exists) and **reverts the iteration if it fails**. Make that script prove the project works:
- TODO: unit tests, a headless end-to-end run, no console errors, plus whatever "works" means here.
- Keep it under 5 minutes.

## How to check quality
TODO: How the agent can verify the result itself, without guessing: automated checks, screenshots it opens and reviews against a checklist, reference examples in `references/` to compare against, a simulation or bot.

## Work loop (each session = one iteration)
1. Read `logs/last-fail.txt` and `INBOX.md` (see HARNESS.md), then `PROGRESS.md` and any other notes you keep. Create missing files.
2. Pick the single highest-impact task. Priority: last failure > open inbox item > current phase requirements > top item in `CRITIQUE.md` > the rest.
3. Implement it completely.
4. Run `npm run smoke` and any other checks.
5. Commit with a clear message, only if checks pass. Update `PROGRESS.md`: done / broken / next.

## Notes
- `PROGRESS.md`: max ~150 lines; condense old entries into a short "History" section.
- `CRITIQUE.md`: the current prioritized issue list from critic passes; remove fixed items.
- TODO: other files you want maintained (architecture map, decision records, style guide).

## Rules
- The main branch is always working.
- Finish and polish over adding half-done features.
- Stuck after 3 attempts: log it, try a different approach, move on.
- Prove it works with a test, a check or a screenshot you actually opened. Don't assume.
- It's never done. There is always more quality, depth and polish to add.
