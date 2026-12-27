# Night Shift

An investigation game about working the night shift as a junior security analyst.
Each case is an alert backed by synthetic logs. You query the logs, work out what
really happened, and classify the alert as a True Positive, Benign Positive or
False Positive. The debrief then shows the ground truth and the evidence you
found or missed.

**Status:** release 1.0, the first complete release: a week-long campaign of five nights.
Progress is saved in your browser. See [docs/ROADMAP.md](docs/ROADMAP.md).

## Play it

**In your browser:** https://divytr.github.io/night-shift/ (rebuilt automatically on every
push to `main`; use a desktop browser).

**In Godot:** requires [Godot 4.7](https://godotengine.org/download) (standard build, not .NET).

Then:

1. Open Godot, choose **Import**, and select `project.godot`.
2. Press **F5** (Run Project).

## How to play

You are a new Tier 1 analyst on a week of night shifts at Halden & Rowe, working in
the **Nightjar SIEM** (a fictional product). Get through five nights to be promoted to
Tier 2.

**The week.** Clock in on the title screen (Enter, or click the time card), and the
night rota opens. Each night ends with a review by
Morgan, your shift lead. A night passes with at least 50% of its points, as long as no
real attack was closed as harmless or left open. A failed night is a strike, and the
second strike gets you dismissed. To be promoted, the last night has to go well too:
fail it and the week ends without promotion. What you do carries over: a rule you ask to have
tuned stops firing, and a colleague you lock out remembers it the next night. Your
username, difficulty and clock are fixed for the week; *Start a new week* on the rota
resets everything.

1. **The office** (in 3D, or pixel art if you turn off "Detailed graphics" in Settings): walk with WASD, look round with the
   mouse (or turn with the left and right arrow keys) and press **E** or click to use what you're facing
   (Settings can switch to a camera that follows you; there you walk with WASD or the arrow keys): your laptop, the coffee machine, the fridge, Dev the warehouse supervisor (he
   works at the desk by the window, wanders off for coffee, and goes down for the 4 am
   trucks), the doors. *Close laptop* on the taskbar takes you back. New alerts flash the wallboard
   while you're away from the desk.
2. **Sign in** at the lock screen with a username, a difficulty and whether the shift clock
   runs. The desktop has three apps: double-click Nightjar SIEM, Mail or Chat to open it.
   Windows can be minimised or closed; the taskbar shows what's running.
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
7. **More incidents arrive during the shift.** The clock keeps running between them: get
   a coffee, read your mail, or **fast-forward** (taskbar, or F in the office) at 20x.
   Fast-forward doesn't stop by itself: when an alert comes in, the wallboard and your
   laptop flash and the wallboard beeps, but its SLA runs at 20x too. Fast-forward
   starts working once you've signed in. The night ends when all
   are closed, or when the day shift arrives at 08:30 and takes over whatever is still
   open (it scores nothing, and an attack left open is an automatic strike).

Logs arrive as they happen: the SIEM only holds data up to the shift clock.

### Staying awake

Focus drains as the shift goes on, fastest between 4 and 6 am, when alertness is at its
lowest, and each night of the week starts a little more tired. Below 45% your eyelids
get heavy (the screen slowly blinks); below 30% you nod off now and then and lose 3
minutes each time; at 0% you fall asleep at the desk for 30 to 45 minutes, long enough
for an alert's SLA to run out, and wake up groggy.

- **Coffee** (kitchen): +40 focus for 3 minutes of the shift. A fourth cup in one night
  gives you the shakes.
- **A snack** (fridge, two a night): +15 focus and half-speed drain for 40 minutes.
- **Walk around now and then:** the motion-sensor lights switch off if nobody moves for
  45 game minutes, and the dark makes you sleepier.

Settings can turn the on-screen effects (blinking, shaking) off.

### The attacker's clock

On some incidents the attacker doesn't wait for you: their next steps happen at set
times unless the right response is taken first. *Contain now…* on the incident takes
response actions straight away, without closing it, and they count from that moment.
Each step that goes ahead shows up in the logs, and Morgan tells you. The debrief lists
which steps happened and which you stopped. If the last step happens, it's a breach, and
the night counts it as a missed attack.

### The case board

The corkboard by Morgan's door (and *Case board* on the rota) collects clues as you find
them across the week: each one comes from evidence you pinned, or something you did.
Some attacks are connected. The last night ends with a case file: three questions on who
was behind the week and what they wanted, marked and explained before Morgan's review.

### Help on the night

- **The desk phone** on your desk rings now and then. You hear it on the laptop; walk to
  it and press E to answer. Leave it and the caller leaves a voicemail in Chat.
- **Phone calls.** Chat lists tonight's phone book under Morgan. People on call or at work
  pick up; everyone else is asleep, but a voicemail greeting can still tell you something.
  Getting through and each question take a minute of shift time. Calls give context,
  never the answer, and they don't count as evidence.
- **Hints from Morgan.** *Ask for a hint* in Chat: the first says which task to look at
  and where, the second gives the exact search. Two per incident, 5 points each.
- **Threat intel** (from night 3): look up an IP address, domain, email address, file or
  process to see what's known about it and where it appears in tonight's logs. Entity
  cards have a *Look up in threat intel* button.
- **Query history:** the *History* menu in Logs brings back your recent queries.
- **Tips** explain each screen the first time you see it; turn them off in Settings.
- **Pause** with Esc or the *Pause* button: resume, settings (volume, tips, full screen),
  or leave the night without it counting.
- **Practice:** on the rota, *Practise* replays a night you've finished, with the same
  carried-over choices. Practice doesn't change your week.
- **Commendations** for things like a night with no SLA breaches or calling a real attack
  with every containment step. They stay on the rota from week to week.
- Sound is generated in code: clicks, alerts, the coffee machine, a phone ringing, and a
  quiet office at night.

| Night | What's new |
|---|---|
| 1, Orientation | Two alerts from the same detection rule: one real but harmless, one wrong |
| 2, Quarter-end | A High-severity incident, and Low alerts competing for your time |
| 3, Crying wolf | Endpoint logs, and two alerts at once: one loud, one quiet |
| 4, Alone | Morgan is off sick: no hints, escalations go to the on-call manager, and the desk phone rings. Loose ends from night 3 come back |
| 5, The big one | Everything comes back: the server room door, and an attacker on the clock. Ends with the case file and the promotion review |

### Difficulty

| Mode | What you get |
|---|---|
| Guided | Case-specific tasks that tick off live; entity cards offer a ready-made lookup |
| Standard (default) | A generic triage playbook you tick yourself; results only in the debrief |
| Expert | No playbook |

### Shift clock and SLA

With the clock running, game time moves 4× faster than real time. Each incident has
an SLA, counted from the alert: acknowledge (assign) and resolve within 15 and 60
minutes for High, 30 and 120 for Medium, 60 and 240 for Low. Each breach costs 10
points. Relaxed mode pauses the
clock and does not track SLAs.

### Scoring

| Star | How to earn it |
|---|---|
| Right call | Correct classification (50 points) and a proportionate response: every required action, no harmful ones (−10 points per mistake) |
| Thorough | Every task is backed by pinned evidence (10 points per task) |
| Clean | No known noise pinned (−10 points per noise item), and evidence for at least half the tasks |

Each hint from Morgan costs 5 points. The debrief shows what really happened and, for
every missed task, a query (or other source) that would have found it.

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
| `summarize` | `summarize count() by Country` (one row per value, with `count_`) |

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
scripts/room3d/              3D office, title street, people and shaders
tools/blender/               Scripts that model and light the 3D scenes
scripts/room/                Pixel-art office (office_room.gd) and its sprites and pixel font
scripts/ui/                 SIEM pages (incidents, logs, close dialog, debrief), the rota, Morgan's
                            review, the case board and case file, style
scripts/query/              NQL lexer, parser, executor and autocomplete
scripts/case/case_session.gd  One night: loading, evidence, tasks, scoring, carried-over flags
scripts/case/career.gd      The week: strikes, pass or fail, promotion, saving progress
scripts/case/phone.gd       Phone calls: who picks up, voicemail, what people can tell you
scripts/case/commendations.gd, settings.gd   Commendations; saved settings
scripts/audio/audio.gd      Every sound, synthesised at runtime
assets/fonts/               Atkinson Hyperlegible Next and Mono (Braille Institute; SIL Open Font
                            License) and Inter (SIL OFL), used only for symbols Atkinson lacks
data/campaign.json          The five nights; generated
data/shifts/night*.json     Each night: dataset, incidents, mail, dialogue; generated, do not edit
tools/build_shifts.py       Seeded generator for the whole week (shared world + stories)
tests/                      Headless tests (no addon needed)
```

## Tests

```bash
godot --headless --path . --import
tests/run.sh
```

Tests cover the query language and autocomplete, a consistency check of every night
in every variant that carried-over flags can produce (every task's evidence exists, is
logged before its alert and is found by its hint query; decoys never overlap evidence),
scoring and stars, the career rules (strikes, dismissal, promotion, saving), and UI
tests that play whole nights end to end, once for each way of seeing the office. `tests/run.sh`
also fails if the engine logs any script error, which GDScript otherwise swallows. CI runs them on every push and
also checks that `data/` matches the output of its generator.

## Changing the nights

Edit `tools/build_shifts.py`, then run:

```bash
python3 tools/build_shifts.py
```

## Safety

All data is synthetic. The people, company and domain (`haldenrowe.example`) are
fictional, and IP addresses come from the documentation ranges in RFC 5737. The MITRE
ATT&CK technique IDs and names shown in debriefs were checked against attack.mitre.org
in December 2026.
"Halden & Rowe" and "Nightjar SIEM" are placeholder names that still need checking
against real companies and products.
