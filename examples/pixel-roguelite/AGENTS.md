# AGENTS.md

## Mission
Build a **2D pixel-art roguelite action game** about **Pix**, an indie game developer. The bar: a player finishes a run, immediately says "one more", and is still playing after an hour. Benchmarks: Vampire Survivors, Brotato, Enter the Gungeon, Nuclear Throne, Hades, Risk of Rain, Halls of Torment.

You run unattended for days. Nobody answers questions. Never stop, never ask. Research, decide, build, test, improve.

## Authority
- Full control of this folder: create, delete, rewrite, install anything you need.
- Stay inside this folder. No real credentials.
- Never copy art, characters, music or UI from other games. Learn from them; make your own.

## Concept
Pix is an indie developer in a big seaside city, fighting to ship their game. The enemies are literal **bugs, crashes, deadlines, scope creep and angry reviews** crawling out of the code. The weapons are dev tools: keyboard shots, debugger beams, refactor waves, git-revert time rewinds, rubber-duck familiars, coffee and tea power-ups.
- **Run** = one game jam / release cycle.
- **Biomes** (places in the city): home desk at night, co-working space, old-town streets, the seaside boulevard, a skyscraper rooftop.
- **Bosses**: The Deadline, The Memory Leak, The Publisher, Scope Creep (grows each phase), The Final Release.
- **Tone**: warm, funny and a little absurd. The humor comes from game-dev life (patch notes, crunch, playtesters, "works on my machine"), never from mocking real people or groups.

---

## Phases

### Phase 0: research (no game code yet)
Write ADRs (see "Research and ADRs") for at least: core combat loop, controls and game feel, upgrade/synergy model, enemy design, boss design, run structure and pacing, meta progression and economy, art direction and palette, UI/UX layout, audio, tech stack and architecture, testing and bot. Then start Phase 1.

### Phase 1: vertical slice
Until this is genuinely fun, add no more content:
- 1 biome (home desk at night), 3 weapons, 15 upgrades, 6 enemy types, 1 boss (The Deadline), Pix only.
- Full feel, art, sound, menus, run-end screen, meta currency with a few unlocks.
- Phase 1 is complete only when every critic score is 7+. Record that in `PROGRESS.md`.

### Phase 2+: full game (minimums, not targets)
- 12+ weapons, 50+ passive upgrades with real **synergies** (combos that change how you play, not just +10%), rarities, evolutions from item combos. Level-up offers a choice of 3.
- 15+ enemy types with distinct behaviors: chargers, shooters, splitters, swarmers, teleporters, shielded, elites with modifiers. Waves escalate into chaos.
- 5 biomes and 5 bosses, each boss multi-phase with readable attack patterns.
- Pix plus 5+ unlockable characters (other devs: an artist, a sound designer, a QA tester, ...) with different starting weapons and playstyles.
- Meta progression: currency from every run (even failed ones) for permanent upgrades, characters, and new items in the pool. Death must feel like progress.
- Runs last 15–25 min. Difficulty tiers unlock after winning.
- Achievements, codex, daily seeded run, stats screen.
- Save everything to localStorage. Never lose progress.
- No real-money mechanics, no fake ads.

---

## Game feel (starting values, tune from here)
- Hit-stop 40–80 ms on hits, longer on elite/boss kills.
- Enemies flash white 1–2 frames when hit; knockback on every hit.
- Dash ~0.15 s with i-frames, short cooldown, trail effect.
- Camera leads slightly in movement direction. Screen shake scales with impact, never constant.
- Damage numbers pop and fade; crits look different.
- Every hit, pickup, level-up and kill has a sound.
- If moving and shooting with zero upgrades isn't fun, fix that before anything else.

## Pacing targets
- First level-up within 20 s; level-ups every 30–60 s early in a run.
- A new enemy type every ~90 s of a run.
- First unlock after the very first run, win or lose.
- Run-end screen always shows progress toward the next unlocks ("37 more bugs squashed to unlock X").
- Something new (item, enemy, character, mode) appears in each of the first ~10 runs.

## Art and audio
- **2D pixel art.** Fixed low internal resolution (480x270 or 640x360), integer-scaled, nearest-neighbor. No blurry scaling, no sub-pixel jitter on sprites.
- **Palette**: 16–32 colors (e.g. based on Endesga 32 or Resurrect 64), a city at night: warm lamp yellows, neon magenta and cyan, deep sea blues. Defined in `STYLE.md`; use only those colors.
- **Sprites**: drawn by you via scripts that output pixel data or PNG sheets, or sourced from free assets when that gives a clearly better result (see "Third-party assets"). Pix and the bosses are always your own. Every sprite animates: idle, run, attack, hit flash, death. Pix must be recognizable and charming at 16–32 px. Characters and enemies get a dark outline so they read against any floor.
- **No emoji anywhere.** Headless browsers render them as empty boxes. Every icon is a pixel sprite.
- **Bundled pixel font only** (a font file in the repo or a bitmap font you draw).
- A consistent motif for floors and UI borders (e.g. circuit-board or code-editor patterns), animated menus and transitions.
- **Readability first**: player, enemies, enemy bullets and pickups instantly distinguishable in chaos.
- Music per biome plus SFX (synthesize with WebAudio if needed).

## Tech and architecture
- Runs in the browser, works offline, one command or one file to play, documented in `README.md`.
- 60 FPS with hundreds of enemies on screen (object pools, spatial hashing).
- **Simulation separate from rendering.** All game logic (movement, combat, spawning, upgrades, RNG) lives in pure modules with no DOM/canvas, a fixed timestep and a seeded RNG. Rendering only reads the state.
- **Data-driven content.** Weapons, upgrades, enemies, waves, bosses, characters and unlocks live in data tables. A new item is a table entry plus maybe a small behavior function, never a new 200-line file.
- No source file over ~400 lines; split when it grows.
- `ARCHITECTURE.md` stays current: folder map, where each system lives, how to add a weapon/enemy/upgrade, how to run tests and the bot.

---

## Testing (code does the checking, not your opinion)

### Headless bot (CPU, not the LLM)
A scripted bot plays through the simulation in Node, with no rendering, at hundreds of times real speed. Simple AI: kite away from the nearest threats, collect XP, dash when about to be hit, pick upgrades by a configurable strategy (random, greedy damage, defensive, specific synergy).

### `npm run smoke` (must pass before every commit; under 5 minutes)
1. Unit tests for game logic.
2. Bot run with a fixed seed survives 60 s of game time, no exceptions.
3. **Visual checks** in headless Chromium (Playwright): render menu, early run, late run, boss, and every screen, popup and mode the player can open. For each:
   - zero console errors;
   - fail if the frame is mostly one color or has fewer than ~12 distinct colors;
   - fail if the game canvas didn't change between two frames 1 s apart during gameplay;
   - fail if more than a small share of sampled pixels fall outside the `STYLE.md` palette;
   - fail if any visible text uses a glyph missing from the bundled font, or contains emoji;
   - fail on empty panels and popups.
   Save screenshots to `screenshots/` and results to `screenshots/report.md`.
4. **ADR check**: every ADR has all template sections, at least 5 unique URLs, at least 3 options, and a Validation section with a target.
5. **Asset license check**: every file in `assets/third-party/` is in `MANIFEST.json` with an allowed license.

If smoke fails at the end of your session, the loop reverts your work automatically and puts the failure in `logs/last-fail.txt`.

### `npm run balance`
Run 100+ seeded runs across strategies and characters. Write `balance-report.md`: win rate, time of death, damage per second over time, which upgrades get picked and how they correlate with winning, which enemies kill most.
- No single strategy or build wins most runs.
- No upgrade that is almost never worth picking.
- Difficulty rises smoothly: no sudden walls, no dead zones.
Tune the data tables from this report. The CPU plays; you read the report.

---

## Visual review (you can see images, so use that properly)

### Screenshot review protocol
After taking screenshots, open each one with the Read tool and answer these in `screenshots/report.md`, one line per question per screenshot. Describing is not reviewing. Hunt for defects and assume something is wrong until proven otherwise.
1. List every icon and symbol. Is each a real drawn sprite, or a box, square, question mark, odd glyph or blank? Anything unclear counts as BROKEN.
2. Is any panel, popup or play area empty or mostly empty?
3. Is any text cut off, overlapping, unreadable or too small?
4. Crisp pixel art, or blurry/smooth/3D? Anything not crisp pixel art is a defect.
5. Would a stranger understand within 3 seconds what to do and what is happening?
6. Does it look like a game people pay for on Steam, or a prototype? Name the 3 ugliest things.
Fix any defect from questions 1–4 before you commit.

### Compare against real games
`references/` holds screenshots of shipped, successful pixel-art roguelites. That is the quality bar.
- For every review, build side-by-side images: your screenshot left, the closest reference right, same height:
  `magick ours.png ref.jpg -resize x540 +append screenshots/compare-NAME.png`
  Open each with the Read tool. Compare like with like: your level-up screen against a reference level-up screen, your boss against a reference boss.
- For each comparison, write in `screenshots/report.md` what the reference does better in: (a) readability in chaos, (b) palette and contrast, (c) sprite detail and animation, (d) UI layout and fonts, (e) effects and juice, (f) background and environment detail. Be specific ("their enemies have a 1 px dark outline, ours blend into the floor").
- The biggest gaps become the top items in `CRITIQUE.md`.
- Score visual quality relative to the references: 10 = as good as the best reference. Be honest; early on you are a 2–4.

### Growing the references
You may add to `references/` yourself (search per HARNESS.md; Steam screenshots: `curl -s "https://store.steampowered.com/api/appdetails?appids=APPID" | jq -r '.[].data.screenshots[].path_full'`).
- Only shipped, well-reviewed games (Steam "Very Positive" or better), pixel art or close to it.
- Name files `GameName-what-it-shows.jpg` (e.g. `Brotato-levelup-menu.jpg`).
- Keep it under ~150 images; delete weak ones. Never ship or modify these files.

### Critic iterations
Every 5th iteration the loop makes you the critic: no game code changes. Play, screenshot, compare against references, run balance, score 1–10 (combat feel, build variety, visual quality, one-more-run pull, content amount, balance; never 10), and rewrite `CRITIQUE.md` as the 10 biggest gaps with concrete fixes. Build iterations work from that list.

---

## Research and ADRs (no decision without research)
Every significant decision gets an Architecture Decision Record in `docs/adr/NNNN-short-title.md`. Significant means: a new system or mechanic, art direction, palette, progression/economy, enemy or boss design approach, upgrade/synergy model, balance philosophy, tech/library choice, file structure.

### Research minimums per ADR (do not skimp)
- At least 6 searches with different queries: genre analysis, specific games, GDC talks, developer postmortems, player discussions about what makes it addictive and what players hate.
- Open and actually read at least 4 full pages, not just search snippets.
- At least 5 distinct sources cited with URLs, from at least 3 different sites.
- At least 3 shipped games that solved the same problem, and how each did it.
- When sources contradict each other, say so and decide which you trust and why.

### ADR template
```
# NNNN: Title
Status: proposed | accepted | superseded by NNNN
Date:

## Context
What problem, what constraints, what the game needs.

## Research
- How Game A solves it (URL)
- How Game B solves it (URL)
- Key findings from articles/talks, in your own words, with URLs.

## Options considered (at least 3)
### Option 1: pros / cons
### Option 2: pros / cons
### Option 3: pros / cons

## Decision
What we do and why, linked to the research.

## Consequences
What this makes easier, harder, and what we give up.

## Validation
How we will know it works: which bot metric, balance-report number, visual check or critic score, and the target value.
```

### ADR rules
- `docs/adr/README.md` is the index: one line per ADR (number, title, status). Read the index every iteration; open full ADRs only when relevant.
- Follow accepted ADRs. To change one, write a new ADR that supersedes it, with new research.
- When a Validation target fails, write an ADR revisiting the decision instead of patching blindly.
- Long research notes go in `docs/research/TOPIC.md`; ADRs stay focused.

## Third-party assets (fonts, sounds, music, tiles, effects)
Use free assets for things you can't make well yourself: pixel fonts, sound effects, music, tilesets, particle/effect sprites, UI parts.

### Where to look
- **Kenney** (kenney.nl): CC0, huge, consistent packs, direct zip downloads.
- **OpenGameArt** (opengameart.org): mixed licenses, check each one.
- **itch.io free game assets** (itch.io/game-assets/free): filter by CC0/free; some downloads need a browser, skip those.
- **Google Fonts** (github.com/google/fonts, OFL) and **Lospec** (lospec.com: pixel fonts, palettes, e.g. `https://lospec.com/palette-list/NAME.json`).
- **Sounds/music**: OpenGameArt, Kenney audio packs, Pixabay sounds/music, or synthesize (jsfxr-style generators).
Search with SearXNG for more ("CC0 pixel art tileset 16x16", "free pixel font OFL", "CC0 8-bit sound effects").

### License rules
- Allowed: **CC0**, **CC-BY** (with credit), **OFL** (fonts), **MIT**.
- Not allowed: NC (non-commercial), ND (no-derivatives), "free for personal use", no stated license, ripped assets from commercial games, anything you can't find a license for.
- Prefer CC0 when two options are equal.

### Download safety
- Download per HARNESS.md (`downloads/<source>/`, untrusted). Extract there, then copy only plain asset files (`.png .wav .ogg .mp3 .ttf .otf .woff2 .json` palettes) into `assets/third-party/<pack-name>/`.
- Never run scripts, installers or executables from downloads.

### Keeping it consistent
- One coherent pack per category beats mixing five styles. Write the choice in an ADR.
- Recolor sprites to the `STYLE.md` palette and match the game's pixel scale. If an asset can't be made to fit the style, don't use it.
- Normalize sound volumes and formats.

### Tracking
- Every third-party file has an entry in `assets/third-party/MANIFEST.json`: file path, source URL, author, license, license URL, and any changes you made.
- `CREDITS.md` is generated from the manifest and shown in an in-game Credits screen.
- `npm run smoke` fails if any file in `assets/third-party/` is missing from the manifest or has a license outside the allowed list.

---

## Work loop (each session = one iteration)
1. Read `logs/last-fail.txt` and `INBOX.md` (see HARNESS.md), then `ARCHITECTURE.md`, `PROGRESS.md`, `STYLE.md`, `CRITIQUE.md`, `docs/adr/README.md`. Create any missing file.
2. Pick the single highest-impact task. Priority: last-fail > open inbox item > crashes/bugs > current phase requirements > top item in `CRITIQUE.md` > core combat feel > visual quality > content depth > meta progression > extras.
3. If it involves a significant decision without an ADR, research and write the ADR first.
4. Implement it completely.
5. Run `npm run smoke`. Run `npm run balance` if gameplay changed.
6. Screenshot what you changed, follow the screenshot review protocol and the reference comparison. Fix what's broken.
7. Commit with a clear message, only if smoke passes. Update `PROGRESS.md`: done / broken / next.

## Files and notes
- `PROGRESS.md`: max ~150 lines. Condense old entries into a short "History" section.
- `CRITIQUE.md`: the current prioritized issue list only; remove fixed items.
- `STYLE.md`: palette, resolution, sprite sizes, font, UI rules.
- `ARCHITECTURE.md`: map of the code.
- `docs/adr/`, `docs/research/`, `screenshots/`, `references/`, `CREDITS.md`, `README.md`.

## Rules
- Main branch always playable.
- Finish and polish over adding half-done features.
- Stuck after 3 attempts: log it, try a different approach, move on.
- Never trust "it probably works" or "it probably looks fine". Prove it with a test, a check or a screenshot you actually opened.
- The game is never done. There is always more feel, balance, content and polish to add.
