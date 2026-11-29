# inklingling

Runs Claude Code in an endless, unattended loop on a **local model**. It has a quality gate with auto-revert, a critic, an inbox for talking to the agent, and pause/resume to free the GPU. You describe what to build in `AGENTS.md`; the loop keeps working on it for days.

## Install: pick one of three setups

| Setup | Model server | Agent loop | Live view | Install from |
|---|---|---|---|---|
| **Linux** | Linux | Linux | tmux | Linux terminal |
| **Hybrid** | Windows (native, fastest on small GPUs) | WSL, invisible to you | tmux | PowerShell |
| **Windows** | Windows | Windows (PowerShell, Claude Code uses Git Bash) | PowerShell window | PowerShell |

All three need an NVIDIA GPU for the model. Don't install as root/admin.

**The model.** By default the installers set up [PolyStrata](https://github.com/simplexai-labs/PolyStrata) with **Inkling 2 Mini Prime** ([nokeepai/Inkling-2-Mini-Prime-GGUF](https://huggingface.co/nokeepai/Inkling-2-Mini-Prime-GGUF), IQ3_M, about 13 GB download). Prime is Inkling 2 Mini with a loop fix: far fewer endless thinking loops, which matters a lot for an unattended agent. PolyStrata asks a few questions during setup; the installer tells you what to answer. Skip this with `--no-prime` / `-NoPrime` (PolyStrata's stock model) or `--no-polystrata` / `-SkipPolyStrata` (your own server on `127.0.0.1:8080`, any Anthropic-compatible API).

### Linux
```bash
curl -fsSL https://raw.githubusercontent.com/kireevroi/inklingling/main/get.sh | bash
inklingling doctor
inklingling start
```
Options go after `bash -s --`, e.g. `... | bash -s -- --project ~/my-game --no-polystrata`:
- `--project DIR`: project folder (default `~/my-project`). An existing folder is adopted with its history, not wiped.
- `--no-prime`: PolyStrata's stock model instead of Prime.
- `--no-polystrata`: you run your own model server.
- `--no-docker`: skip the SearXNG search engine.

### Hybrid and Windows
In PowerShell (it asks which of the two you want):
```powershell
irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1 | iex
```
Or choose up front, with options:
```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1))) -Mode hybrid -LlmLauncher 'C:\path\start.cmd'
```
- `-Mode hybrid|windows`
- `-LlmLauncher 'C:\path\start.cmd'`: your own script that starts the model server (default: PolyStrata with Prime, downloaded if missing).
- `-NoPrime`: PolyStrata's stock model instead of Prime.
- `-Project`: project folder. An existing folder is adopted, not wiped.
- `-Distro 'Ubuntu-24.04'` (hybrid only): which WSL distro to use.
- `-SkipPolyStrata`: you run some other server on `127.0.0.1:8080`.

**Hybrid** installs Ubuntu in WSL if needed, turns on mirrored networking, and installs the loop in WSL. **Windows** installs Git, Node, jq, ImageMagick and Claude Code with winget. Web search needs Docker Desktop in both Windows setups; without it, the agent works without search.

Both add an `inklingling` command to PowerShell and cmd.

## Write your spec (required)
After install, the project's `AGENTS.md` is a **template**. Replace every `TODO` with what you want built, then delete its first line (`INKLINGLING-TEMPLATE`). `inklingling start` refuses to run until you do.

The more concrete the spec, the better the result: benchmarks to match, minimum feature counts, phases with measurable "done" criteria, and above all a smoke test (`npm run smoke`) that proves the project works. Every iteration that breaks it is reverted.

For a complete example, see [`examples/pixel-roguelite/AGENTS.md`](examples/pixel-roguelite/AGENTS.md): a pixel-art roguelite with research, a CPU playtest bot, visual checks and comparison against reference games. To start from it:
```bash
inklingling new ~/my-game --example pixel-roguelite
```

### Update
`inklingling update`. It keeps your config and projects.

## Commands (same in all three setups)
| | |
|---|---|
| `inklingling start` | Start the model server if it's down, start the loop if it isn't running, open the live view. Leaving the view (tmux: `Ctrl-b d`, Windows: `Ctrl-C`) keeps the loop running. `--detach` skips the view. |
| `inklingling stop` | Stop everything now and unload the model. `--soft` waits for the current iteration. |
| `inklingling pause` | Kill the running agent and free the GPU (for gaming). Unfinished work is kept and picked up on resume. `--keep-model` keeps it in VRAM. |
| `inklingling resume` | Continue. |
| `inklingling status` | Running/paused, iteration, gate passes/reverts, inbox, model, GPU, recent events. |
| `inklingling inbox "text"` | Ask it for something; handled at the start of the next build iteration. No text lists open items; `--done` shows finished ones. |
| `inklingling logs [N]` | Last N loop events. |
| `inklingling view` / `watch` | Live view in tmux / in this terminal. |
| `inklingling reset` | Back up the project and start it over (keeps spec, references, inbox). |
| `inklingling new <dir>` / `adopt <dir>` / `use <dir>` | New project / turn an existing folder into one / switch between them. |
| `inklingling doctor` / `config` / `unload` / `help` | |

## Config
`~/.config/inklingling/config.sh` on Linux/hybrid, `%APPDATA%\inklingling\config.json` on Windows (`inklingling config` opens it): server URL, model, how to start and unload the server, iteration timeout, critic frequency, smoke gate command, sandbox, protected ports.

## How it works
- Each iteration is a fresh `claude -p` session with no memory. Its memory is the repo: `AGENTS.md` (spec), `HARNESS.md` (generated loop rules), `PROGRESS.md`, `INBOX.md`, git history.
- After each iteration it commits, then runs the smoke gate (`npm run smoke` if `package.json` exists). Pass → tag `last-good`. Fail → `git reset --hard last-good`, with the error in `logs/last-fail.txt` for the next iteration.
- Every `CRITIC_EVERY`th iteration is a critic pass that scores the work and rewrites `CRITIQUE.md`.
- Pause kills the running agent by PID; the loop then waits on `.harness/PAUSE` and nothing calls the model. Stop also hunts down stray agents in the project folder.
- The loop runs from a snapshot copy, so updating inklingling never breaks a running loop. `AGENTS.md` and `INBOX.md` are read fresh every iteration and are safe to edit any time.

## Project layout
```
AGENTS.md              the spec (yours to write; starts as a template)
HARNESS.md             generated loop rules (don't edit)
CLAUDE.md              imports both
INBOX.md               your requests (not in git, survives reverts)
references/            screenshots of games to match (not in git)
.harness/              loop state, prompts (build.md, critic.md)
.claude/settings.json  bypassPermissions (+ sandbox off if SANDBOX=off)
logs/                  all.jsonl, iter-N.jsonl, smoke.txt, last-fail.txt
```

## Notes
- The agent has full control of the project folder and runs whatever it wants there. Use a machine you're fine with that on.
- If your Claude Code config dir has the sandbox enabled, the agent may have no network access (npm, search). `inklingling doctor` warns about it; set `SANDBOX=off` to disable it per project.
- Ports 8080 (model) and 8888 (search) are written into `HARNESS.md` as off-limits, so the agent never kills its own server.
- Built-in WebSearch doesn't work with local models; the agent searches through SearXNG with `curl`.
