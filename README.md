# Night Shift

An investigation game about working the night shift as a junior security analyst.
Each case is an alert backed by synthetic logs. You query the logs, work out what
really happened, and classify the alert as a True Positive, Benign Positive or
False Positive. The debrief then shows the ground truth and the evidence you
found or missed.

**Status:** milestone 0, a desk-mode prototype with one case. No 3D, NPCs or save
games yet. See [docs/ROADMAP.md](docs/ROADMAP.md).

## Play it

**In your browser:** https://divytr.github.io/night-shift/ (rebuilt automatically on every
push to `main`; use a desktop browser).

**In Godot:** requires [Godot 4.7](https://godotengine.org/download) (standard build, not .NET).

Then:

1. Open Godot, choose **Import**, and select `project.godot`.
2. Press **F5** (Run Project).

## How to play case 1

1. Read the alert and the handover note on the left.
2. Write queries in the query box and press **Ctrl+Enter** (Cmd+Enter on a Mac). The suggested-query
   buttons fill the box for you if you are new to it.
3. When you are confident, press **Close case…** and pick a classification.

Evidence only counts as found if a query actually showed you that row.

## The query language (NQL)

NQL is a small language inspired by KQL. It uses KQL's pipe style but is not
compatible with it.

```
SigninLogs
| where UserPrincipalName == "lena.marsh@haldenrowe.example" and Country != "GB"
| project TimeGenerated, City, DeviceName, ResultType
| order by TimeGenerated asc
| take 20
```

| Operator | Example |
|---|---|
| `where` | `where Country == "PT" and ResultType != 0` |
| `project` | `project TimeGenerated, City` |
| `order by` | `order by TimeGenerated asc` (default is `desc`) |
| `take` / `limit` | `take 20` |
| `distinct` | `distinct Country` |
| `count` | `count` |

Comparisons: `==` `!=` (case-sensitive), `=~` (ignores case), `>` `<` `>=` `<=`,
`contains` and `startswith` (both ignore case), and `in ("a", "b")`.
Combine conditions with `and`, `or`, `not` and parentheses. Text needs quotes.
Table and column names ignore case (`signinlogs | where country == "PT"` works);
values compared with `==` do not.

In the results table, click a cell and press Ctrl+C to copy it, or double-click a
cell to add `| where Column == value` to the query.

## Project layout

```
scenes/main.tscn            Main scene (the UI is built in scripts/main.gd)
scripts/query/              NQL lexer, parser and executor
scripts/case/case_session.gd  Case loading, evidence tracking and scoring
data/cases/case01.json      Case 1, generated: do not edit by hand
tools/build_case01.py       Seeded generator for case 1
tests/                      Headless tests (no addon needed)
```

## Tests

```bash
godot --headless --path . --import
godot --headless --path . -s res://tests/run_tests.gd
```

Tests cover the query language, a consistency check of the case file (every
evidence row exists and is reachable through the suggested queries), scoring,
and a UI smoke test that plays case 1 end to end. CI runs them on every push and
also checks that `data/cases/` matches the output of its generator.

## Changing case 1

Edit `tools/build_case01.py`, then run:

```bash
python3 tools/build_case01.py
```

## Safety

All data is synthetic. The people, company and domain (`haldenrowe.example`) are
fictional, and IP addresses come from the documentation ranges in RFC 5737.
"Halden & Rowe" is a placeholder name that still needs checking against real
companies.
