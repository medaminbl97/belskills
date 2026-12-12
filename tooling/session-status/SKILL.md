---
name: session-status
description: Keeps a short, git-ignored status file (.claude/STATUS.md) per project so every new session starts with the current state, and proposes /clear when a task is done. Sets a project up once (status file, local git exclude, CLAUDE.md workflow block, SessionStart hook that loads the file) and defines when and how Claude rewrites it. Use when the user asks to set up status tracking, session handover, "write down where we are", or to apply the status workflow to a project; also use to update the file when a task is finished.
argument-hint: [setup | update]
allowed-tools: Bash, Read, Edit, Write
---

# Session status

**Invoke:** `/session-status setup` once per project, `/session-status update` when a task is finished
(after setup this also happens on its own, driven by the CLAUDE.md block).

The status file is a handover note, not documentation: it lets a fresh session (after `/clear`) continue
without re-reading the whole conversation. It stays local: never committed.

## Setup (once per project)

Run `scripts/setup.sh` from the project root (next to this file). It is idempotent and does four things:

1. Creates `.claude/STATUS.md` from a template if it does not exist.
2. Adds `.claude/STATUS.md` to `.git/info/exclude` (local only, no `.gitignore` change). In a
   submodule or worktree it resolves the real git dir.
3. Appends the workflow block to `CLAUDE.md` (creates it if missing) unless the block is already there.
4. Adds a `SessionStart` hook to `.claude/settings.local.json` (local, not committed) that prints
   `.claude/STATUS.md`, so the status is in context at the start of every session, also after `/clear`
   and on resume.

Then tell the user what was added and that a restart (or `/hooks` review) activates the hook.
Do not commit anything. If the CLAUDE.md should not change in a shared repo, skip step 3 and say so:
the hook alone already loads the file.

## The workflow block (what goes into CLAUDE.md)

```
## Session status
- At the start of a session read `.claude/STATUS.md` (a hook also prints it), then continue from "Next".
- When a task is finished (tests pass or the user confirms): rewrite `.claude/STATUS.md`, do not append.
  Keep it under 40 lines: Done (1-3 lines), Next, Open decisions, Running (servers, tunnels, branches to
  clean up), Key files. Then say: "Task done, STATUS updated. Recommend /clear before the next task."
  Do not start the next task until the user replies.
- Lasting decisions or conventions go into this file (CLAUDE.md), only if they are stable.
- Keep replies short. Do not paste large files or logs. Do not re-read files already read in the session.
- When compacting, keep: current task, decisions made, files changed, failing tests.
```

## Update (when a task is finished)

1. Rewrite `.claude/STATUS.md` completely from what is true now (check `git status`/branch if unsure).
   Remove finished items instead of leaving them struck through.
2. Sections, in this order: **Done**, **Next**, **Open decisions**, **Running** (anything that must be
   stopped: dev servers, tunnels, containers, temp files outside the repo), **Key files**.
3. Under 40 lines, no secrets, no tokens, no URLs that give access (tunnel URLs count).
4. Say the recommendation line and stop. Also propose `/clear` when the context has grown large or the
   topic changes, even before a task ends.

## Rules

- Never commit the status file; if `git status` shows it, fix the exclude entry.
- It describes this project's work, so each repo (and each submodule worked in) has its own.
- A stale file is worse than none: if the file contradicts the code or git state, the code wins; fix the file.
