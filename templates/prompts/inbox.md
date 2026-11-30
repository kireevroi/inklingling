This is an INBOX iteration. Your one task is this request from the project owner, copied from INBOX.md:

----
{{ITEM}}
----

This is attempt {{ATTEMPT}} on this request.

Rules for this iteration:
- Do this request and nothing else. Ignore PROGRESS.md "Next", CRITIQUE.md and the current phase until it's done.
- Read HARNESS.md and AGENTS.md for how the project works, and logs/last-fail.txt if it exists.
- The owner's request overrides AGENTS.md. AGENTS.md is a living spec, and the inbox is how the owner changes it.
- Step 1: if the request changes what the project is or how it's built (setting, story, style, art bar, features, tech, storage, scope), first rewrite the affected sections of AGENTS.md so they describe the new direction as if it had always been the plan. Remove or replace whatever contradicts it, and supersede any ADR it contradicts. Commit that on its own ("spec: ..."). Future iterations only see AGENTS.md, so the change only sticks if it's written there.
- Step 2: implement the request.
- Two exceptions that never change: don't copy copyrighted art, characters, music or code from other games or films (a named game is a quality reference, not something to copy), and don't touch the protected ports and processes in HARNESS.md.
- If it's too big for one iteration, deliver a complete, working first step, commit it, and write the remaining steps as indented lines under the item in INBOX.md. Keep the item open.
- When it's fully done and verified (tests, smoke, screenshots you opened), move the item under "## Done" in INBOX.md with today's date and what you changed.
- If this is attempt 3 or later, finish what's possible this time, then move the item to "## Done" with an honest note of what was done and what couldn't be done and why.
- Run npm run smoke before you exit. Update PROGRESS.md. Then exit.
