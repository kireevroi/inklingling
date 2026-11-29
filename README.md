# inklingling

Runs Claude Code in an endless, unattended loop on a **local model**. It has a quality gate with auto-revert, a critic, an inbox for talking to the agent, and pause/resume to free the GPU. It ships with a spec for a pixel-art roguelite about Ali; swap `AGENTS.md` for anything else.

## Install

| | Model server | Agent loop |
|---|---|---|
| **Linux** | PolyStrata (or any Anthropic-compatible server) on Linux | Linux |
| **Windows** | PolyStrata on Windows (native, fastest on small GPUs) | WSL, invisible to you |

Both need an NVIDIA GPU for the model. Don't install as root.

### Linux (and WSL)
```bash
curl -fsSL https://raw.githubusercontent.com/kireevroi/inklingling/main/get.sh | bash
cd ~/PolyStrata && ./setup.sh          # once: picks a model for your GPU and downloads it
inklingling doctor
inklingling start
```
Options go after `bash -s --`, e.g. `... | bash -s -- --project ~/my-game --no-polystrata`:
- `--project DIR`: project folder (default `~/ali-game`). An existing folder is adopted with its history, not wiped.
- `--no-polystrata`: you run your own model server.
- `--no-docker`: skip the SearXNG search engine.

### Windows
In PowerShell:
```powershell
irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1 | iex
```
This installs Ubuntu in WSL if needed, turns on mirrored networking, finds PolyStrata (or downloads it and opens its setup), installs the loop in WSL, and adds an `inklingling` command to Windows.

With options:
```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/kireevroi/inklingling/main/get.ps1))) -LlmLauncher 'C:\path\start.cmd'
```
- `-LlmLauncher 'C:\path\start.cmd'`: your own script that starts the model server.
- `-Project '~/my-game'`: project folder in WSL. An existing folder is adopted, not wiped.
- `-Distro 'Ubuntu-24.04'`: which WSL distro to use.
- `-SkipPolyStrata`: you run some other server on `127.0.0.1:8080`.

### Update
`inklingling update`. It keeps your config and projects.

## Commands (any terminal)
| | |
|---|---|
| `inklingling start` | Start the model server if it's down, start the loop if it isn't running, open the live view. Detach with `Ctrl-b d`; it keeps running. `--detach` skips the view. |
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
`~/.config/inklingling/config.sh` (`inklingling config` opens it): server URL, model, how to start and unload the server, iteration timeout, critic frequency, smoke gate command, sandbox, protected ports.

## How it works
- Each iteration is a fresh `claude -p` session with no memory. Its memory is the repo: `AGENTS.md` (spec), `HARNESS.md` (generated loop rules), `PROGRESS.md`, `INBOX.md`, git history.
- After each iteration it commits, then runs the smoke gate (`npm run smoke` if `package.json` exists). Pass → tag `last-good`. Fail → `git reset --hard last-good`, with the error in `logs/last-fail.txt` for the next iteration.
- Every `CRITIC_EVERY`th iteration is a critic pass that scores the work and rewrites `CRITIQUE.md`.
- Pause kills the running agent by PID; the loop then waits on `.harness/PAUSE` and nothing calls the model. Stop also hunts down stray agents in the project folder.
- The loop runs from a snapshot copy, so updating inklingling never breaks a running loop. `AGENTS.md` and `INBOX.md` are read fresh every iteration and are safe to edit any time.

## Project layout
```
AGENTS.md              the spec (yours to edit)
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
