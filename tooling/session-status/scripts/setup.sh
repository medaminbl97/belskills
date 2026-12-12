#!/usr/bin/env bash
# Idempotent project setup for the session-status skill. Run from the project root.
set -euo pipefail

STATUS=".claude/STATUS.md"
mkdir -p .claude

if [ ! -f "$STATUS" ]; then
  cat > "$STATUS" <<'TPL'
# Status

## Done

## Next

## Open decisions

## Running

## Key files
TPL
  echo "created $STATUS"
fi

if git rev-parse --git-dir >/dev/null 2>&1; then
  exclude="$(git rev-parse --git-path info/exclude)"
  mkdir -p "$(dirname "$exclude")"
  grep -qxF "$STATUS" "$exclude" 2>/dev/null || { echo "$STATUS" >> "$exclude"; echo "excluded $STATUS locally"; }
fi

if ! grep -q "^## Session status" CLAUDE.md 2>/dev/null; then
  cat >> CLAUDE.md <<'BLOCK'

## Session status
- At the start of a session read `.claude/STATUS.md` (a hook also prints it), then continue from "Next".
- When a task is finished (tests pass or the user confirms): rewrite `.claude/STATUS.md`, do not append.
  Keep it under 40 lines: Done (1-3 lines), Next, Open decisions, Running (servers, tunnels, branches to
  clean up), Key files. Then say: "Task done, STATUS updated. Recommend /clear before the next task."
  Do not start the next task until the user replies.
- Lasting decisions or conventions go into this file (CLAUDE.md), only if they are stable.
- Keep replies short. Do not paste large files or logs. Do not re-read files already read in the session.
- When compacting, keep: current task, decisions made, files changed, failing tests.
BLOCK
  echo "added workflow block to CLAUDE.md"
fi

python3 - <<'PY'
import json, os
p = ".claude/settings.local.json"
data = json.load(open(p)) if os.path.exists(p) else {}
cmd = '[ -f .claude/STATUS.md ] && cat .claude/STATUS.md || true'
hooks = data.setdefault("hooks", {}).setdefault("SessionStart", [])
if not any(h.get("command") == cmd for e in hooks for h in e.get("hooks", [])):
    hooks.append({"hooks": [{"type": "command", "command": cmd}]})
    json.dump(data, open(p, "w"), indent=2)
    print("added SessionStart hook to", p)
PY
