# Handover: project state and memory

Last updated: 10 Dec 2026, after sprint 4 (pixel office, focus/coffee, Dev, chat with Morgan, usernames).

## What this is

**Night Shift**, an original investigation game: you are a Tier 1 SOC analyst on the
night shift at a fictional logistics firm (Halden & Rowe, placeholder name). Each case is
an alert backed by synthetic logs. You investigate in an in-game SIEM ("Nightjar SIEM",
fictional, name not yet checked against real products), pin evidence, and close the
incident as True Positive, Benign Positive or False Positive. A debrief scores it.

- Repo: https://github.com/DivyTR/night-shift (public). Work directly on `main` so far;
  the owner has been fine with that.
- Live web build: https://divytr.github.io/night-shift/ (deployed by CI on push to main).
- Engine: Godot **4.7.2** stable, GDScript, Compatibility renderer, 1280×720 canvas_items.
- Original design doc: the owner's "Night Shift: full game design (Godot and Unity)"
  (uploaded docx, not in the repo). Key ideas from it: 8-step case loop (handover, alert,
  triage, investigate, timeline, decide, report, debrief), most alerts are not attacks,
  10 launch cases in 4 acts, engine-agnostic Python generator plus linter, KQL-like query
  language, desk mode, accessibility, English then German.

## Environment (Claude Code cloud)

- Cloud environment **night-shift** (personal) allows: downloads.godotengine.org,
  godotengine.org, github.com, objects.githubusercontent.com,
  release-assets.githubusercontent.com, godot-releases.nbg1.your-objectstorage.com,
  divytr.github.io. Its setup script installs Godot 4.7.2 to /usr/local/bin/godot
  (unproven until a fresh session starts on it).
- Export templates (~1 GB) are NOT in the setup script. To export locally, download
  `https://downloads.godotengine.org/?version=4.7.2&flavor=stable&slug=export_templates.tpz&platform=templates`
  and unzip `templates/web_nothreads_release.zip` and `templates/version.txt` into
  `~/.local/share/godot/export_templates/4.7.2.stable/`.
- Visual checks: serve `build/web` with `python3 -m http.server 8765` and drive it with
  Playwright (pre-installed). Launch Chromium with
  `--use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader`, wait ~10 s for
  the engine to load, then click by coordinates and screenshot. Clipboard tests need
  `context.grantPermissions(['clipboard-read','clipboard-write'])`.

## Architecture

```
scenes/main.tscn                Root Control; scripts/main.gd builds everything in code
scripts/main.gd                 Desktop: wallpaper, window chrome, taskbar (SIEM/Mail/Chat),
                                ticking clock, toast, wires pages; public test API
scripts/room/office_room.gd     Pixel-art office: 320x180 view, 640 px world, camera follows.
                                Static background painted once into an Image (_paint_*),
                                dynamic bits + sprites drawn per frame. `spots` lists
                                interactables (laptop, coffee, fridge, dev, window, wallboard,
                                server, plant, lead); interact() returns the id. Dialogue box
                                with numbered options (_show_dialogue). Dev has a clue line
                                once incident 2 has arrived.
scripts/room/pixel_sprites.gd   Palette, sprites as strings (player 12x24 + 3 leg frames,
                                DEV), 3x5 pixel font (text, text_img).
scripts/case/chat_script.gd     Morgan (shift lead) chat logic: shift start, High arrival,
                                reactions to closures incl. consequences (disabled Lena,
                                un-revoked sessions...). scripts/ui/chat_app.gd shows it.
scripts/ui/style.gd             Colours, fonts, Theme, widget helpers, drawn radio/check icons
scripts/ui/login_screen.gd      Sign-in: difficulty + clock mode -> started(mode, timed)
scripts/ui/incidents_page.gd    Queue (with SLA column) and incident view: description,
                                SLA panel, entities, comments, playbook/tasks, evidence
scripts/ui/logs_page.gd         Schema tree, CodeEdit with autocomplete, results Tree,
                                pin (button or P), copy (Ctrl+C), double-click filter
scripts/ui/mail_app.gd          Inbox list, reading pane, pin email as evidence
scripts/ui/entity_card.gd       Entity pop-up: copy / insert into query / (Guided) lookup
scripts/ui/close_dialog.gd      Classification radios + closing comment
scripts/ui/debrief_view.gd      Stars, criteria, SLA row, truth, tasks with hint queries
scripts/case/case_session.gd    All game state, no UI. Despite the name it is a SHIFT: shared
                                tables/mail/clock, several incidents with arrives_at, per-incident
                                state (assign, pins, playbook ticks, report). `active` incident
                                receives pins; most methods take i=-1 for the active one.
                                Response actions, scoring, shift_summary(). Unit-testable.
scripts/query/nql_*.gd          NQL lexer, parser, executor, completion
data/shifts/shift01.json        GENERATED by tools/build_shift01.py (seeded); never hand-edit.
                                The generator builds one World (staff, devices, sign-ins, email,
                                clicks, mailbox audit, travel), adds each incident's story with
                                tagged rows, then incident_*() functions reference ids by tag.
assets/fonts/                   Inter (UI) and JetBrains Mono NL (code; NL = no ligatures)
tests/                          Own runner (no GUT); run via tests/run.sh
.github/workflows/ci.yml        test -> build-web -> deploy-web (Pages)
```

Pattern: UI is built in code, not `.tscn` files. Each UI script exposes small public
methods used by tests (`main.run_query`, `main.close_with`, `main.login.start_with`,
`logs.pin_result_row`, `mail.open_message`, ...).

### NQL (Night Shift Query Language)

KQL-inspired, does not claim compatibility. `Table | where ... | project ... | order by
C [asc|desc] (default desc) | take N | distinct ... | count`. Comparisons `== != =~ > <
>= <= contains startswith in (...)`, `and/or/not`, parentheses, `//` comments. Table and
column names are case-insensitive (results show official names); `==` on values is
case-sensitive. Numeric text compares as numbers; ISO timestamps compare as text. Rows
carry hidden `_id`s so pins map to source records; `count`/`distinct` rows have no ids.
Errors suggest columns (prefix match first, then substring).

### Shift data format (v4)

Top level: `id`, `shift_clock`, `analyst`, `queue` (closed earlier), `mail`, `tables`,
`incidents[]`. Each incident has the fields below plus `id`, `arrives_at`, `title` and
`responses{required[], recommended[], harmful{id: why}, why{id: why}, none_needed?}`.
No actions ticked = "no action". Incidents arrive at `arrives_at`; if nothing is open,
closing skips the clock to the next arrival.

### Incident fields (from the old v3 case format)

`alert` (with `entities[{type,value,query}]`), `queue` (closed incidents for flavour),
`comments`, `mail[{id,from,to,time,subject,body}]`, `sla{acknowledge_minutes,
resolve_minutes}`, `playbook{name,steps[{id,text}]}`, `tables{Name:{description,columns,
rows,summary_columns}}`, `truth{classification,summary,timeline}`,
`checkpoints[{id,task,finding,row_ids,why,how,how_alt?}]` (a task is done when any listed
row or mail id is pinned), `decoys[{label,row_ids,why}]` (pinning costs points),
`feedback{TP,BP,FP}`. Classification convention: BP = activity happened and is
legitimate; FP = rule fired wrongly; TP = malicious.

Case 2 (ALR-10447, High, arrives 03:08, True Positive): AiTM credential phish posing as
Northgate Freight to Aisha/Mei/Sam; Aisha clicks, attacker server 198.51.100.150 signs in
with her MFA approval; Priya closed that alert (ALR-10435) as "probably VPN"; at 02:51
token replay ("MFA satisfied by claim in the token"), inbox rule '..' hides
invoice/payment/bank mail, 03:04 BEC email to Mei. Required: reset password, revoke
sessions, remove rule. MITRE IDs in the data are from memory: verify.

Case 1: Lena Marsh signs in from Lisbon at 02:14 on her own laptop after one typo;
approved travel TR-2304 and an all-staff expo email explain it. Truth: Benign Positive.
Decoys: Tom Bryce's ActiveSync failures from Amsterdam (known noise, INC-5521), Jon's
non-compliant laptop, the INC-5521 email. IPs are RFC 5737 documentation ranges; domain
`haldenrowe.example`.

### Scoring

50 for the right classification, 10 per task evidenced, −10 per noise pin, −10 per SLA
breach, −10 per response mistake (missing required or taking harmful), floor 0. Stars:
Right call (classification AND no response mistakes); Thorough (all tasks); Clean (no noise AND at least half the
tasks evidenced; this closed a guess-and-pin-one exploit). SLA is not a star.

### Focus, username

Focus 100 -> drains 0.9/game minute; < 25 = tired: time x1.5. Coffee +45, costs 3 game
minutes, refused above 85. Relaxed mode: no drain. Username cleaned by
`CaseSession.clean_username` and stored in `session.analyst`.

### Modes and SLA

Guided: case tasks tick live, entity card has a lookup query, close dialog shows task
progress. Standard (default): generic playbook ticked by the player, results only in
the debrief. Expert: no playbook. Clock runs at `CaseSession.TIME_SCALE` = 4× real time
from 02:31; relaxed mode pauses it. Medium SLA: acknowledge (assign) 30 min, resolve
120 min after the alert. Closing an unassigned incident assigns it at close time.

## Gotchas learned the hard way

- GDScript runtime errors do not fail a test; `tests/run.sh` greps the log for
  `SCRIPT ERROR`/`ERROR:` and fails. The runner also fails on unloadable test files.
- `var x := expr` fails to parse when the type can't be inferred (e.g. from Variant or
  array elements); give an explicit type.
- Python patch scripts: match indentation exactly (tabs) and assert each replacement.
- Don't chain `tests/run.sh | grep && export`: grep succeeds even when tests fail.
  Capture the exit code first.
- Web clipboard is async: call `DisplayServer.clipboard_get()` early (focus, Ctrl down,
  click) so a single Ctrl+V pastes.
- Default Godot radio/checkbox icons are invisible on the dark theme; Tree needs
  `hovered*` styleboxes or hovered rows go light grey. Both handled in style.gd.
- JetBrains Mono's ligatures turn `==` into a symbol; use the NL variant.
- Inter lacks ▾ ▸; JetBrains Mono lacks ★ ☆. Check glyphs before using symbols.
- Pages: upload and deploy must be separate jobs; same-job deploy raced, and re-running
  then found duplicate artifacts. A failed same-run re-run cannot succeed; push anew.
- Pixel room: a RichTextLabel with fit_content inside a container needs a minimum
  width, or it measures one character per line (huge empty dialogue box).
- Pixel art: only draw_rect/fill_rect on integer coords; no circles or AA lines.
- Room interaction reach is per spot (`spots[id].reach`); test at the edges.
- Headless frames run uncapped: wait on `tree.create_timer()` for tweens in tests.
- A correct guess with no investigation still earns the Right call star (by design:
  Thorough/Clean need evidence). Revisit if playtests show guessing.
- Write tool refuses to overwrite a file not read in this session: Read it first.
- Export only after tests pass; the web build is ~38 MB wasm (too big for artifacts).

## Playtest feedback so far (from the owner)

1. Case-insensitive names, copy/paste, `User` column confusion -> done (kept
   UserPrincipalName, added suggestions).
2. Autocomplete, checkpoints/stars, realistic SIEM look -> done.
3. Less spoon-feeding (owner liked having to discover TravelRequests), immersion,
   SLA -> done in milestone 2.
4. "Looks perfect." Next request: a **2D room** with a playable character who walks to
   the desk and opens the laptop, after which the SIEM opens.

## Next steps

- Done (sprint 4): pixel-art office, focus/coffee, Dev, Morgan on Chat, usernames.
- Earlier: 2D office room (original art drawn in code). Ideas to extend it: colleagues,
  the shift lead's office, a coffee machine as a break, the room reacting to incidents
  (wallboard, phone ringing), footstep and ambient sound.
- Done in sprint 3: shared generator, multi-incident shift, case 2 (TP), response
  actions, arrivals with toast and wallboard, shift summary.
- Next candidates: contacting people (user/manager/shift lead) with delays and trust
  cost; low-priority noise alerts during the shift; cases 3+ (rule that cries wolf = FP);
  a playtest with people from the target audience.
- Later: sound, career progression (greyed-out nav items unlock), more inbox noise, the
  general scenario generator and linter, save/load, accessibility, localisation.
- Unverified: whether "Halden & Rowe" or "Nightjar SIEM" are real names; the MITRE IDs
  in the design doc.
