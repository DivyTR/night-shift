# Night Shift: instructions for Claude

Read `docs/HANDOVER.md` before starting work. It holds the full project state, design
decisions, playtest feedback, gotchas and next steps. Update it at the end of every
milestone.

## Hard rules from the owner

- Be honest and critical; no flattery; say when something is unverified.
- **No Claude attribution**: no `Co-Authored-By` trailers, no session links, no
  "Generated with Claude" lines in commits, PRs or files. Commit as the owner:
  `git config user.name "Divyansh Tripathi"` and
  `git config user.email "98600289+DivyTR@users.noreply.github.com"` (repo-local).
- Work step by step; build, then show and discuss before big new directions.
- Games must be original (no recreations of existing games or products).

## Everyday commands

```bash
godot --headless --path . --import          # after adding files
tests/run.sh                                 # all tests; fails on any engine SCRIPT ERROR
python3 tools/build_shifts.py                # regenerate campaign + nights (CI checks they are in sync)
godot --headless --path . --export-release "Web" build/web/index.html   # web build
```

Only export or push after `tests/run.sh` exits 0. Pushing to `main` runs CI, which
deploys the web build to https://divytr.github.io/night-shift/.
