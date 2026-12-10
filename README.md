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

## How to play

You are the night-shift analyst at a desktop with the **Nightjar SIEM** open (a
fictional product).

1. **The office** (pixel art): walk with WASD or the arrow keys and press **E** to use
   things: your laptop, the coffee machine, Dev the warehouse supervisor, the doors.
   *Close laptop* on the taskbar takes you back. Focus drains through the night;
   coffee restores it but costs a few minutes, and when you're tired time runs faster.
2. **Sign in** with a username, a difficulty and whether the shift clock runs.
   Morgan, your shift lead, is on **Chat** and reacts to what you do.
3. **Incidents:** open ALR-10442 from the queue and **assign it to yourself**. That
   acknowledges it for the SLA.
4. **Investigate:** query data in **Logs** (suggestions appear as you type; Ctrl+Enter
   runs) and read the inbox in **Mail** (taskbar). Entities on the incident open a card
   with the value to copy or insert into your query.
5. **Pin evidence:** select a result row and press **P**, or use *Pin as evidence* on an
   email.
6. **Close the incident** with a classification, your response actions (reset password,
   revoke sessions, remove a mailbox rule, block a sender, warn users, disable the account,
   isolate the device, escalate) and a closing comment.
7. **More incidents arrive during the shift.** The shift ends when all are closed.

The shift has two incidents: ALR-10442, a late-night sign-in from abroad, and
ALR-10447, which arrives at 03:08: an inbox rule created after a sign-in from an
unfamiliar IP.

### Difficulty

| Mode | What you get |
|---|---|
| Guided | Case-specific tasks that tick off live; entity cards offer a ready-made lookup |
| Standard (default) | A generic triage playbook you tick yourself; results only in the debrief |
| Expert | No playbook |

### Shift clock and SLA

With the clock running, game time moves 4× faster than real time. Each incident has
an SLA: acknowledge (assign) within 30 minutes and resolve within 120 minutes of the
alert, for Medium severity. Each breach costs 10 points. Relaxed mode pauses the
clock and does not track SLAs.

### Scoring

| Star | How to earn it |
|---|---|
| Right call | Correct classification (50 points) and a proportionate response: every required action, no harmful ones (−10 points per mistake) |
| Thorough | Every task is backed by pinned evidence (10 points per task) |
| Clean | No known noise pinned (−10 points per noise item), and evidence for at least half the tasks |

The debrief shows what really happened and, for every missed task, a query (or other
source) that would have found it.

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

In the results table, click a cell and press Ctrl+C to copy it, double-click a cell to
add `| where Column == value` to the query, or press P to pin the row as evidence.

## Project layout

```
scenes/main.tscn            Main scene (the desktop is built in scripts/main.gd)
scripts/room/                Pixel-art office (office_room.gd) and its sprites and pixel font
scripts/ui/                 SIEM pages: incidents, logs, close dialog, debrief, style
scripts/query/              NQL lexer, parser, executor and autocomplete
scripts/case/case_session.gd  Case loading, pinned evidence, tasks and scoring
assets/fonts/               Inter and JetBrains Mono NL (SIL Open Font License)
data/shifts/shift01.json    The shift: dataset + incidents; generated, do not edit by hand
tools/build_shift01.py      Seeded generator for the shift (shared world + one story per incident)
tests/                      Headless tests (no addon needed)
```

## Tests

```bash
godot --headless --path . --import
tests/run.sh
```

Tests cover the query language and autocomplete, a consistency check of the case
file (every task's evidence exists and its hint query finds it; decoys never overlap
evidence), scoring and stars, and UI tests that play case 1 end to end. `tests/run.sh`
also fails if the engine logs any script error, which GDScript otherwise swallows. CI runs them on every push and
also checks that `data/shifts/` matches the output of its generator.

## Changing the shift

Edit `tools/build_shift01.py`, then run:

```bash
python3 tools/build_shift01.py
```

## Safety

All data is synthetic. The people, company and domain (`haldenrowe.example`) are
fictional, and IP addresses come from the documentation ranges in RFC 5737.
"Halden & Rowe" and "Nightjar SIEM" are placeholder names that still need checking
against real companies and products.
