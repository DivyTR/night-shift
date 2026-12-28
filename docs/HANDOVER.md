# Handover: project state and memory

Last updated: 28 Dec 2026, first person is live. Release 1.0.0: all five nights (sprint 11: night 5, the attacker's
clock, Contain now, the case board and case file, the "finished" ending, MITRE IDs verified)
and the 3D office and title, which the owner tried on a branch and kept.

## What this is

**Night Shift**, an original investigation game: you are a Tier 1 SOC analyst on the
night shift at a fictional logistics firm (Halden & Rowe, placeholder name). Each case is
an alert backed by synthetic logs. You investigate in an in-game SIEM ("Nightjar SIEM",
fictional, name not yet checked against real products), pin evidence, and close the
incident as True Positive, Benign Positive or False Positive. A debrief scores it.

Since sprint 5 the game is a **week of five nights** (owner's idea, structure modelled on
Papers, Please's escalating days rather than Granny's lives): each night adds something
new, Morgan reviews every night, a failed night is a strike, the 2nd strike gets you
dismissed, surviving all five gets you promoted to Tier 2. Decisions carry over between
nights through flags. All five nights are built (release 1.0, `config/version` in
project.godot, shown on the title screen).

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
scripts/main.gd                 One night. Loads the career, picks the night, loads its shift
                                with the carried-over flags, builds the desktop (wallpaper,
                                window chrome, taskbar SIEM/Mail/Chat, clock, toast), the office,
                                the review and the rota (WeekView, on top at start). end_night()
                                finishes the shift, records it in the career (saved) and shows the
                                review; "Go home" reloads the scene for the next night.
                                Public test API (career_path, begin_night, close_with...).
scripts/case/career.gd          The week: campaign (data/campaign.json), saved progress
                                (user://career.json; IndexedDB in the browser, verified to
                                survive a browser restart), evaluate() pass/fail, record_night()
                                (strikes, flags, next night, fired/promoted), previous_closures()
                                (last night's incidents for the closed queue), review_line().
scripts/ui/week_view.gd         The night rota: 5 cards, strikes, start/new week buttons
scripts/ui/night_review.gd      Morgan's end-of-shift review: portrait, verdict stamp, stats,
                                per-incident lines, "Carried into the next nights"
scripts/room/office_room.gd     Pixel-art office: 320x180 view, 640 px world, camera follows.
                                Static background painted once into an Image (_paint_*),
                                dynamic bits + sprites drawn per frame. `spots` lists
                                interactables (laptop, coffee, fridge, dev, window, wallboard,
                                server, plant, lead); interact() returns the id. Dialogue box
                                with numbered options (_show_dialogue). Dev has a clue line
                                once incident 2 has arrived.
scripts/room/dev_npc.gd         Dev's routine (pure logic): desk (seated, typing, screen on),
                                coffee (returns with a mug), window, away (off the left edge,
                                once in 03:50-04:30 for the trucks). Frozen while talking.
                                His walking doesn't count for the motion-sensor lights.
scripts/room/pixel_sprites.gd   Palette, sprites as strings (player 12x24 + 3 leg frames,
                                DEV), 3x5 pixel font (text, text_img).
scripts/case/chat_script.gd     Morgan (shift lead) chat logic: shift start, High arrival,
                                reactions to closures incl. consequences (disabled Lena,
                                un-revoked sessions...), ask_hint(). scripts/ui/chat_app.gd
                                shows it: people list (Morgan, then the phone book), Morgan's
                                thread with quick replies and the hint button, or a call view.
scripts/case/phone.gd           Phone calls (pure logic): contacts() with status now, dial(id)
                                (answers or voicemail), topics(), ask(n), hang_up(),
                                transcript(id). Named dial, not call: call() is Object's.
scripts/case/commendations.gd   Nine commendations; earned(summary, ctx) after a real night.
scripts/case/settings.gd        Static; user://settings.cfg: volumes, tips, full screen,
                                seen_tips. apply() skips full screen when headless.
scripts/audio/audio.gd          Static; every sound synthesised at runtime into 16-bit WAVs;
                                buses SFX and Ambience; players under the tree root so they
                                survive scene reloads; shutdown() for the test runner.
scripts/ui/pause_menu.gd        Esc / taskbar Pause: resume, settings, leave the night
                                (two clicks). Pauses CaseSession and the office.
scripts/ui/tip_card.gd          Bottom-left tips, once per screen (main.TIPS)
scripts/ui/intel_page.gd        Threat intel page (night 3+): verdict, facts, hits in logs
scripts/ui/seal.gd              A commendation seal on the rota
scripts/ui/eyelids.gd           Tiredness overlay: blinks, vignette, dark-office dimming;
                                emits nodded_off (main calls session.nod_off)
scripts/ui/style.gd             The design system: palettes, fonts, Theme, widget helpers,
                                paper helpers (paper_sheet, letterhead, form_field, rule)
scripts/ui/title_screen.gd      Title: pixel-art street at night (320x180, drawn in code), the
                                time card is the play button (clock_in() stamps it, then fades)
scripts/ui/stamp.gd             Rubber stamp drawn on paper (tilt, double border, ink gaps)
scripts/ui/desktop_icon.gd      Desktop app icon (drawn tile, label, unread badge; double-click
                                opens); draw_app_glyph() is reused in window title bars.
                                main.gd is a small window manager: show_app / minimise_app /
                                close_app / is_desktop_visible; current_app() is "" on the
                                desktop. Wallpaper = the title scene without its title.
scripts/ui/login_screen.gd      Sign-in: username, difficulty, clock on night 1; locked to a
                                summary on later nights (Enter starts)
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
data/campaign.json              GENERATED: the five nights (id, number, date, title, teaser,
                                shift path or "" when not built).
data/shifts/night1-3.json       GENERATED by tools/build_shifts.py (seeded); never
                                hand-edit. One World covers the week (staff, devices, sign-ins,
                                email, clicks, mailbox audit, travel, change calendar); stories
                                add tagged rows; incident_*() functions reference ids by tag.
                                Each night file holds rows logged before its 08:30 end.
assets/fonts/                   Atkinson Hyperlegible Next (UI) and Mono (code, data), SIL OFL;
                                Inter-Regular only as a fallback for symbols (★ ✓ → ● ■)
tests/                          Own runner (no GUT); run via tests/run.sh
.github/workflows/ci.yml        test -> build-web -> deploy-web (Pages)
```

Pattern: UI is built in code, not `.tscn` files. Each UI script exposes small public
methods used by tests (`main.run_query`, `main.close_with`, `main.login.start_with`,
`logs.pin_result_row`, `mail.open_message`, ...).

### The 3D look

Same game, same room logic, other picture. Settings, "Detailed graphics" (`Settings.look_3d`, default
on; the owner wants no mention of "3D" inside the game) switches between this and the pixel art; both are complete and both are tested. The SIEM,
mail, chat and paperwork stay flat on purpose: they're for reading.

```
scripts/room3d/office_room_3d.gd  The office: extends office_room.gd, works in metres (Vector2(x, z);
                                  back wall z = -6.4), collisions, who does what, where the camera looks.
scripts/room3d/office_stage.gd    The SubViewport: model, lamps, sky, doors, camera, the zoom into the laptop.
scripts/room3d/office_screens.gd  Wallboard, clock, laptop and Dev's monitor, drawn into one live texture.
scripts/room3d/person.gd          Animates a character in code: walking, sitting, typing, sipping, phoning.
scripts/room3d/street_stage.gd    The title's street; scripts/ui/title_screen_3d.gd puts the title over it.
scripts/room3d/stage_view.gd      Shows a stage full size; lowers resolution and smoothing if frames are slow.
scripts/room3d/shaders/           Light, film curve, room, people, screens, glass, sky, wet road.
tools/blender/                    The models, made entirely by scripts with Blender 5.x as a Python module
                                  (`pip install bpy`): office.py, people.py, street.py, kit.py, props.py,
                                  lightbake.py. `office.py bake 2048 24` takes about 15 minutes on 4 cores.
tools/stills.gd                   Renders Morgan's photo from the model.
tools/wallpaper.py                Paints the laptop's wallpaper (both looks): generic waves, not the title's street.
tools/one_file.py                 Packs build/web into one HTML file that plays by double-clicking.
assets/3d/                        What the scripts above produce. Rebake after changing a model's shape.
```

- Light is baked per source into layers and mixed live, so lamps, dawn, the servers and alerts can
  change without any real-time lights or shadows on the room. People are lit in their shader.
- The Compatibility renderer crushes values under about 4% grey: shaders apply their own film curve
  (`film.gdshaderinc`) and vertex colours are stored gamma-encoded.
- Import settings matter for the download: textures lossy without mipmaps, models without LODs,
  tangents or shadow meshes. The whole look adds about 4.5 MB to the 2 MB pack.
- `main.gd` `_skip_covered()` stops drawing whatever the title or the office fully covers.
- Keep `build/.gdignore` locally, or Godot imports the exported PNGs and ships them again.
- **Not verified:** frame rate on a real graphics card (there is none in the cloud: Chromium's
  software renderer gave 12.5 fps on the title at 1280x720, where the pixel title of 1.0 gave 11),
  Safari and Firefox, phones.

### First person

The default way to see the detailed office since 28 Dec 2026: two of the three playtesters asked for
it, and it got good feedback on a trial branch. The setting "See the office through your own eyes"
(`Settings.first_person`) brings back the camera that follows you, at any time; drop that camera and
the setting if nobody uses them. No gameplay changes. The pixel look stays for slow computers.

```
scripts/room3d/first_person.gd    Your eyes: view, mouse capture, and which thing you're facing (REACH).
tools/blender/front.py            The half of the room behind the other camera: lift, drinks machine,
                                  lockers, whiteboard, side walls, ceiling, landing behind the doors.
```

- `office_room_3d.gd` keeps one set of rules for both views. In first person you start at the lift,
  the floor reaches the front wall (`WHOLE_FLOOR`), `current_spot()` is what you face rather than
  what's nearest, and three things to look at are added (`FRONT_SPOTS`, one line of text each).
- Height counts for less than direction when aiming (`TOO_HIGH`), because the arrow keys can't look down,
  and your own chair stops you head-on, so walking straight on from the lift ends at the laptop.
- The front half has its own 1024 px light atlas (`front_*.png`), and is hidden in the other view.
- Mouse: captured while you walk about, let go for conversations, menus and the laptop (a tip goes away
  with E or a click instead). Browsers only allow it after a click or a key, and take Esc for
  themselves: losing the pointer means pause.
  Everything also works with the keyboard alone (left and right arrows turn).
- `office.py bake` always redoes every layer: the unwrap differs from run to run, so light baked
  for one export doesn't fit the next.
- `room.stand_at(id)` puts you at a thing, facing it (for tests).
- **Not verified:** how it feels on a real graphics card, motion comfort, Safari and Firefox.

### NQL (Night Shift Query Language)

KQL-inspired, does not claim compatibility. `Table | where ... | project ... | order by
C [asc|desc] (default desc) | take N | distinct ... | count | summarize count() [by A, B]`
(summarize gives the by-columns plus `count_`, in first-appearance order). Logs keeps a
History menu of the last 12 distinct queries. Comparisons `== != =~ > <
>= <= contains startswith in (...)`, `and/or/not`, parentheses, `//` comments. Table and
column names are case-insensitive (results show official names); `==` on values is
case-sensitive. Numeric text compares as numbers; ISO timestamps compare as text. Rows
carry hidden `_id`s so pins map to source records; `count`/`distinct` rows have no ids.
Errors suggest columns (prefix match first, then substring).

### Shift data format (v5)

Top level: `id`, `night`, `date_label`, `shift_clock` (02:31), `shift_end` (08:30),
`analyst`, `queue` (closed earlier), `mail` (may carry `read: true` = seen on an earlier
night), `tables`, `incidents[]`, `lead_intro{lines[], replies[]}` (Morgan's opening chat;
`{name}` is replaced), `room.dev{greetings[], topics[{label,text}]}` (first matching
greeting wins). Each incident has the fields below plus `id`, `arrives_at`, `title`,
`responses{required[], recommended[], harmful{id: why}, why{id: why}, none_needed?}`,
`lead_reactions[{when, text}]` (Morgan's line after closing; first match; the last entry
must be `when: {}`; `{chosen}` = chosen classification) and
`carry[{when, set, note, clear?}]` (flags for later nights; every match applies).
No actions ticked = "no action". Incidents arrive at `arrives_at`; if nothing is open,
closing skips the clock to the next arrival.

Conditions: content items (incidents, mail, queue items, intro lines, Dev's lines) may
have `"if": flag` / `"unless": flag` (CaseSession.included). Dev's lines may also have
`"after": incident id` (shown once it has arrived). Outcome rules (`when`) support
`correct`, `chosen`, `picked`, `not_picked`, `picked_any`, `missed` (a required action
not taken) — CaseSession.outcome_matches. A checkpoint found only in Mail uses
`how_mail` (text) instead of `how` (query).

Added in sprint 11: incident `stages[{id, at, text, lead?, stopped_by[], needs?, critical?}]`
(the attacker's next steps: each goes ahead at `at` unless every `stopped_by` action was
taken before then, via Contain now or closing; `needs` = only if that earlier step went
ahead, else "stopped"; a `critical` step that goes ahead is a breach = missed attack;
`lead` is Morgan's line when it fires). Rows with `_stage: "ALR-x:id"` appear only once
that step has fired. Night-level `case_file{intro, questions[{id, q, options[], answer,
explain}]}` (opened by main.end_night before the review, not in practice).
`campaign.json` gained `clues[{id, night, from, title, text}]`: `from` is
"INCIDENT/checkpoint" (earned when that task is done) or "flag:name"
(Career._earn_clues). New table DoorAccessLogs (since night 5).

Added in sprint 10: `desk_calls[{id, at, caller, contact?, greeting, topics[{label, text,
learn?{flag, note}, after?, if?, call_missed?}], voicemail, ring_minutes?}]` (CaseSession
desk_phone signal, ringing_call, answer_desk_phone, learn -> summary.learned -> career
flags); `lead_status`, `lead_intro.sent_at`, `action_labels`; conditions `if`/`unless`
take a list, `if_any` a list; table rows may carry `_when`; INTEL entries may carry
`_since` (night number).

Added in sprint 8: `intel{value: {type, verdict, first_seen, feeds, tags, summary}}` from
night 3 (INTEL_FROM_NIGHT; keys are lower case; an email address falls back to its domain,
private IPs read as Internal, anything else as Unknown, never safe); `phone[{id, name,
role, status, answers, greeting, voicemail, topics[{label, text, after?, if?, unless?}],
later[{from, status, answers}], if?, unless?}]` (CaseSession.line_on filters topics the
same way as Dev's lines); `lead_on_call` (default true; false hides Morgan's hints, meant
for night 4).

Logs arrive as they happen: queries run on CaseSession.visible_tables(), rows with
TimeGenerated after the shift clock are hidden. So evidence must be logged before its
alert (relaxed mode freezes the clock at the alert); a test checks this.

### Incident fields (from the old v3 case format)

`alert` (with `entities[{type,value,query}]`), `queue` (closed incidents for flavour),
`comments`, `mail[{id,from,to,time,subject,body}]`, `sla{acknowledge_minutes,
resolve_minutes}`, `playbook{name,steps[{id,text}]}`, `tables{Name:{description,columns,
rows,summary_columns}}`, `truth{classification,summary,timeline}`,
`checkpoints[{id,task,finding,row_ids,why,how,how_alt?}]` (a task is done when any listed
row or mail id is pinned), `decoys[{label,row_ids,why}]` (pinning costs points),
`feedback{TP,BP,FP}`. Classification convention: BP = activity happened and is
legitimate; FP = rule fired wrongly; TP = malicious.

### The nights so far

Night 1, Thu 10 Dec, "Orientation" (teaches Benign vs False Positive with the same rule):
- ALR-10442 (Medium, BP): Lena Marsh signs in from Lisbon at 02:14 on her own laptop after
  one typo; approved travel TR-2304, an all-staff expo email (m-01) and her out-of-office
  explain it. Over-reacting sets `lena_locked_out`.
- ALR-10443 (Medium, FP, arrives 03:19:40): at 03:00 the office moved to a new internet
  line (CHG-2196, mail m-08); the location database puts 203.0.113.80 in Reykjavik. Dev
  (warehouse kiosk) and Ellie "sign in from Iceland" minutes after Manchester sign-ins.
  Recommended: the new `tune_rule` action -> `geo_rule_tuned` (else `geo_rule_untuned`).
  Containment sets `dev_locked_out`. Dev in the office mentions the internet drop.
- New table ChangeRequests (IT change calendar), discoverable like TravelRequests.

Night 2, Fri 11 Dec, "Quarter-end" (volume and priorities):
- ALR-10469 (Low, BP, open at start): Tom's old phone again (INC-5521, mail m-05).
- ALR-10471 (High, TP, 03:08): the old case 2, moved one day later: AiTM phish posing as
  Northgate Freight on 10 Dec 17:31, Aisha clicks, attacker 198.51.100.150 signs in with
  her MFA approval, Priya closed that alert (ALR-10466) as "probably VPN"; at 02:51 token
  replay, inbox rule '..', 03:04 BEC email to Mei; Finance payment run Fri 10:00 (m-15).
  Required: reset password, revoke sessions, remove rule. Flags: aisha_compromise_missed,
  aisha_token_live, aisha_rule_live, mei_warned / mei_not_warned (for nights 3+).
- ALR-10473 (Low, BP, 03:47): Owen (IT admin, from home, MFA) grants Ellie access to the
  nightdesk@ mailbox; approved change CHG-2207 in ChangeRequests.
- ALR-10474 (Medium, FP, 04:31, only `unless: geo_rule_tuned`): Nadia's first sign-in on
  the new office line. Carry-over in action.
- Conditional mail: Priya's handover m-10 (tuned) / m-11 (untuned), Ravi's complaint m-12
  (lena_locked_out), Dev's m-13 (dev_locked_out), detection engineering m-14 (tuned).
- Last night's incidents, closed by the player, top the closed queue.

Night 3, Sat 12 Dec, "Crying wolf" (severity is not the truth; endpoint logs):
- New table DeviceEvents (endpoint events: ProcessCreated, FileCreated, FileRenamed,
  ScheduledTaskCreated, NetworkConnection), only from night 3 (`since_night` in TABLE_INFO;
  IT's mail m-17 announces it). Data starts Fri 11 Dec 12:00. EmailEvents gained
  AttachmentName (all nights).
- ALR-10488 (High, BP, open at start): "possible ransomware" on file server FS-01: Owen's
  approved archive job CHG-2212 renames 64 files to .arc at 02:15. Isolating FS-01 or
  locking svc-archive is harmful (flags fs01_isolated, archive_broken). Clues: the closed
  queue (ALR-10483, Owen's scheduled task), Dev ("fans screaming"), the server-room door.
- ALR-10491 (Medium, TP, 03:00): Jon's laptop. A macro-enabled "speaker agenda" for his
  Dublin trip (Fri 18:40, look-alike domain) started encoded PowerShell, planted a
  scheduled task 'OneDrive Sync Helper' for 03:00, which downloads from 198.51.100.77 and
  runs whoami /all and `net group "Domain Admins"`. Required: isolate_host. tune_rule is
  harmful. Jon's non-compliant laptop (a decoy since night 1) is evidence here. Flags:
  jon_contained / jon_foothold_live / jon_compromise_missed, summit_domain_open.
- Night 2's consequences: Finance mail m-20 (payment lost, mei_not_warned) or m-21
  (payment held, mei_warned), IT m-22 (aisha_token_live), queue items ALR-10478/10486,
  Morgan's intro lines. Priya's handover m-18/m-19 depends on geo_rule_untuned.
- Balance note: night 3 has 11 tasks, so right calls without evidence score ~48% (a
  strike), unlike nights 1-2 (~53%). Intentional escalation; Morgan's review says "every
  call was right, but too little evidence" in that case. Watch in playtests.

Night 4, Sun 13 Dec, "Alone" (no lead; familiar noise hides an attack; consequences):
- Morgan off sick: `lead_on_call: false` (no hints, no live chat reactions; her message
  keeps `lead_intro.sent_at` 21:42; `lead_status`), `action_labels.escalate` -> Ravi
  Menon (on-call manager, in the phone book). Mail m-24 (Morgan), m-25 (Priya), m-23
  (Warehouse Systems: maintenance, "nobody from Kestrel on site"), m-26 if jon_contained.
- ALR-10502 (Medium, BP, open at start): kestrel_tmp local admin on WP-DB01, created by
  the vendor account v-kestrel (Leeds, MFA, vendor gateway) under CHG-2201 (details now
  name the account; changed the text in nights 1-3 too). Harmful: isolate (flag
  portal_upgrade_broken), containment (kestrel_locked_out), escalate (ravi_woken_for_nothing).
- ALR-10505 (Low, TP, 02:52): the same rule as night 2's Tom alert, with an automatic
  "similar to ALR-10469" comment. INC-5521 was closed Friday (m-16, m-18/19), so this is
  a spray from 192.0.2.161-164 (Amsterdam hosting) over IMAP against ten accounts; Clara
  opens at 02:40 (legacy auth, no MFA), then a forwarding rule to mailvault-drop.example.
  Required: reset, revoke, remove_rule, escalate. Flags: spray_missed,
  clara_forwarding_live, ravi_informed.
- ALR-10506 (Low, TP, 03:21, if summit_domain_open): a second macro lure, for Lena (her
  laptop is compliant). Required block_sender, notify_users. Otherwise the lure row is
  "Blocked" in EmailEvents.
- ALR-10508 (Medium, TP, 03:41, if_any jon_token_live / jon_compromise_missed): Jon's
  stolen session (from C2 198.51.100.77) searches for pricing and mails a price list to the
  drop domain. jon_token_live is a NEW night-3 carry rule (correct call without
  revoke_sessions); saves that played night 3 before it won't have it.
- Desk call `ellie_door` at 03:08: a caller posing as Kestrel asked dispatch for the
  server room door code (vishing). The topic "I'll get the code changed" (or, if missed,
  the same via Ellie's phone page) learns `door_code_reported` for night 5.
- Conditional table rows (`_when` on a row) exist only in matching weeks; evidence ids
  that a week lacks are dropped at load (Priya's two handover versions).

Night 5, Mon 14 Dec, "The big one" (everything comes back; the attacker's clock):
- Morgan is back (hints on). Mail m-27 (Facilities changed the code, if
  door_code_reported), m-28 (IT: door logs in the SIEM; kiosk USB is charge-only), m-29
  (Priya's handover). Queue ALR-10511/10515 (noise). Intel `_since: 5`: the hotfix domain
  (same registrant as the Northgate and summit domains), the hotfix file, 198.51.100.88.
- ALR-10529, the server room door, two versions with the same id: with
  door_code_reported it is Low (three wrong codes at 01:46, out by the loading bay; required
  escalate); without it, Medium (the code works, an unmanaged device 10.20.0.199 talks to
  FS-01, required escalate + isolate). Both: someone followed Dev in at 01:41.
- ALR-10531 (High, TP, 02:41): Owen, on call, ran "KestrelHotfix_7402.exe" from a
  look-alike Kestrel support domain at 02:24; it calls 198.51.100.77 (Friday's C2), dumps
  lsass, runs nltest/net view. Stages, all stopped by isolate_host (labelled "Isolate the
  affected devices" tonight): lateral 03:05, staging 03:25 (needs lateral), exfil 03:45
  (needs staging), backups 04:10 (needs lateral), encrypt 04:25 (needs backups; critical).
- ALR-10534 (Medium, BP, 04:52): Dev's phone on the kiosk's charge-only USB port.
  Isolating the kiosk is harmful.
- Case file: who got in first (Aisha, Thursday's fake invoice), what ties it together
  (infrastructure: registrant, servers, drop domain), what they wanted (money).

IPs are RFC 5737 documentation ranges; domain `haldenrowe.example`. Dates were checked:
10 Dec 2026 is a Thursday (earlier mails had wrong weekdays; fixed in sprint 5).

### The week (career)

A night passes with >= 50% of its points (Career.PASS_SCORE) unless a True Positive was
closed as anything else or left open (`missed_attack`). Grades: >= 85% excellent, >= 65%
good, else "scraped through". A failed night is a strike; strike 2 (STRIKES_TO_FIRE) =
dismissed. Passing the last night = promoted; failing it (e.g. a breach) without a 2nd
strike = status "finished": the week is over, no promotion ("NOT THIS TIME" on the rota
and the review). The owner said "2/3 strikes"; we chose 2 so
the threshold matters over five nights; one constant to change. Week settings (username,
difficulty, clock) are fixed until "Start a new week". Unfinished incidents at 08:30 score
0 and count as wrong calls (finish_shift).

### Scoring

50 for the right classification, 10 per task evidenced, −10 per noise pin, −10 per SLA
breach, −10 per response mistake (missing required or taking harmful), −5 per hint from
Morgan (max 2 per incident; less than a task is worth, so a hint that finds evidence
pays), floor 0. Hints: the first names the first task without evidence and the table (or
"your mail"), the second gives its `how` query (with a button that runs it) or `how_mail`.
They never touch the verdict. Clean sweep (commendation) requires no hints. Stars:
Right call (classification AND no response mistakes); Thorough (all tasks); Clean (no noise AND at least half the
tasks evidenced; this closed a guess-and-pin-one exploit). SLA is not a star.

### Focus, username (sprint 9, retuned after the owner's playtest)

Second playtest: without the jump the drain felt too easy; owner asked for 5% slower than
the first version, not 25%: base 0.57 with the original BODY_CLOCK (x1.3 / x1.6 / x1.2).
Modelled night 1 ~49/34/19, night 2 needs 1-2 breaks at typical pace, night 3 ~32/13/-10.
Fast-forward is now the player's: available any time the clock runs (FAST_FORWARD 20x,
taskbar "Fast-forward"/"Normal speed", F in the office), never stops on an alert (only at
the shift's end or when you fall asleep). No office banner. An alert that comes in while
you're away from the laptop makes one sound and flashes the wallboard until you open the laptop
(owner, after playtests: no repeating beep and no flashing laptop). F does
nothing before sign-in (room.shift_started); start_shift clears fast_forward.

First retune after playtest: "dropped too quickly", the clock jump after closing felt wrong,
the yawn sounded robotic (removed). Now: base 0.45/game min, BODY_CLOCK x1.15 from 02:00,
x1.35 04:00-06:00, x1.15 to 07:30. Modelled night 1 ~62/51/40% fast/typical/slow, night
2 needs a coffee at typical pace, night 3 ~46/33/18. No clock jump with the clock running:
`fast_forward` (taskbar "Wait for the next alert", F in the office) runs the clock x30
until an arrival; relaxed mode still skips in close_case. Thresholds: < 45 drowsy (partial
blinks, warning only), < 30 tired (blinks may become 3-min nods: chance 25% at 30 rising to
55% near 0), 0 = fall_asleep() 30-45 min (rng), wake at 40. TIRED_TIME_FACTOR is gone:
every consequence is visible. The notes below describe the first version of sprint 9.

Owner feedback: the meter rarely dropped below half before a night was done. Cause: the
clock skip after closing everything (waiting for the next alert) drained nothing. Now:
base 0.6/game minute x the body clock (BODY_CLOCK: x1.3 from 02:00, x1.6 04:00-06:00,
x1.2 to 07:30; CDC/NIOSH shift-work material puts the alertness low at about 4-6 am,
sleepiness 2-6 am), skipped time drains too, nights start at 90/85/80/80/75
(`start_focus`, START_FOCUS in the generator). Modelled (python, in the sprint): night 1
ends ~47/31/15 for fast/typical/slow play without a break; night 2 needs 1-3 breaks;
night 3 about 1. "Typical" pace is an estimate, not measured: tune after playtests.

Thresholds: < 40 drowsy (eyelids: blink every 14-24 s, partial), < 25 tired (time x1.5,
blinks every 7-12 s, full), < 10 nodding (some blinks become a 3.2 s blackout and
`nod_off()` skips 3 minutes). Coffee +40, 3 min, refused above 85; a 4th coffee =
jitters for 20 game min (screen trembles in bursts). Snacks (fridge): 2 a night, +15,
half drain for 40 min, 4 min. Motion-sensor lights: off after 45 game min without
walking (`motion()` from the room), drain x1.25 in the dark. None of it applies with the
clock relaxed. Eyelids/jitters drawing obeys `Settings.screen_effects`; nods still
happen. Username cleaned by `CaseSession.clean_username` and stored in `session.analyst`.

### Modes and SLA

Guided: case tasks tick live, entity card has a lookup query, close dialog shows task
progress. Standard (default): generic playbook ticked by the player, results only in
the debrief. Expert: no playbook. Clock runs at `CaseSession.TIME_SCALE` = 4× real time
from 02:31; relaxed mode pauses it. Medium SLA: acknowledge (assign) 30 min, resolve
120 min after the alert. Closing an unassigned incident assigns it at close time.

## Design system (sprint 6)

Owner asked for an intro screen and for the UI not to look like generic "AI" design.
Research notes: generic AI UIs come from shared defaults (Inter, indigo/purple accents,
cards and pills everywhere); Papers, Please uses a tightly limited palette where colour
carries meaning and documents are recognisable by shape; Material's dark theme guidance
says avoid pure black and saturated colours on dark surfaces; Refactoring UI: de-emphasise
secondary content, fewer borders, hand-picked type sizes.

- Two worlds. Screens (desktop, Nightjar SIEM, Mail, Chat): ink-blue tinted neutrals;
  colour only means something (red/orange/blue severity, green success, gold stars);
  primary buttons are light on dark, not a brand colour; selection = lighter surface plus a
  2 px text-coloured bar. The physical world (title, office, rota, Morgan's review):
  "sodium and ink": night blue, sodium-lamp amber (also every clock), paper, stamp ink.
- Type: Atkinson Hyperlegible Next/Mono (made so 0/O, 1/l/I, B/8 differ: right for reading
  IPs and IDs); a tracked "label" variation for small capitals; pixel faces (3x5 and a new
  5x7 BIG face in pixel_sprites.gd) for the title and pixel world.
- Paperwork: the rota (FORM SOC-07) and the review (FORM SOC-12) are printed forms with a
  letterhead, ruled tables, form fields, tick boxes and rubber stamps; a highlighter marks
  tonight's row; Morgan's notes are in italics as if handwritten.
- House rules for text: no "·" separators or "→" suffixes on buttons (both read as
  template UI); use layout, weight and colour instead. Toasts sit bottom-left with a
  coloured bar for meaning, so they never cover dialog buttons (which sit on the right).

## Gotchas learned the hard way

- Containers reset their children's rotation and scale: put a rotated Control inside a
  plain Control holder (night review stamp).
- LineEdit drops edit mode after Enter unless `keep_editing_on_text_submit = true`.
- `JSON.parse_string` logs an engine error on bad input, which fails tests/run.sh; use
  `JSON.new().parse()` where bad input is expected (a corrupt save).
- UI tests must set `main.career_path` to a test file (and wipe it): progress otherwise
  leaks from one test into the next.

- GDScript runtime errors do not fail a test; `tests/run.sh` greps the log for
  `SCRIPT ERROR`/`ERROR:` and fails. The runner also fails on unloadable test files.
- `var x := expr` fails to parse when the type can't be inferred (e.g. from Variant or
  array elements); give an explicit type.
- Python patch scripts: match indentation exactly (tabs) and assert each replacement.
- Don't chain `tests/run.sh | grep && export`: grep succeeds even when tests fail.
  Capture the exit code first.
- Never pipe the export into `head`: SIGPIPE kills Godot mid-export and leaves an old
  index.pck plus a temp `index.pck-XXXX`. Redirect to a log file instead.
- Web clipboard is async: call `DisplayServer.clipboard_get()` early (focus, Ctrl down,
  click) so a single Ctrl+V pastes.
- Default Godot radio/checkbox icons are invisible on the dark theme; Tree needs
  `hovered*` styleboxes or hovered rows go light grey. Both handled in style.gd.
- Atkinson Hyperlegible has no ★ ☆ ✓ ✗ ● ○ → ■; Style.font() gives every font an Inter
  fallback for them. Inter lacks ▾ ▸ ✕. Check glyphs before using new symbols.
- Atkinson's zero is slashed (0 vs O): that's the font, not a bug.
- The app window sits in a plain Control (not a container) so its open zoom isn't reset.
  UI tests call `main.show_app("siem")` after signing in, since sign-in now lands on the
  desktop with no app open.
- `main.title_done` is a static var: the title shows once per session; tests set
  `main.show_title = false` (or reset title_done) before adding the scene.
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
- Don't name a method `call`, `get`, `set` etc.: they override Object's and fail to parse.
- PackedStringArray has no `all()`/`any()`; loop instead.
- The test run ends with "N ObjectDB instances were leaked" (AudioStreamWAV/playback,
  2-4, varies). It's a WARNING, harmless, and run.sh doesn't fail on it; Audio.shutdown()
  already stops players and frees the host.
- Sound levels and timbres were never heard by a person: everything is synthesised and
  only checked for clipping. Ask the owner how it sounds.
- Audio buses MUST be in default_bus_layout.tres. On the web, Godot plays samples through
  its own Web Audio bus graph built from the startup layout; buses added at runtime were
  silent (every sound started, output peak 0; found by instrumenting Web Audio in
  Playwright: wrap AudioNode.connect, tap the destination with an AnalyserNode).
- To QA late-night states in the browser, export a throwaway build with a temporary
  line in main.start_shift (session.clock / focus / last_motion), then restore main.gd.
  Never commit those lines.
- Dialogue option buttons linger a frame after replacement: use room.option_count() /
  _live_options(), not _dlg_options.get_child_count().
- Export only after tests pass; the web build is ~38 MB wasm (too big for artifacts).
- `close_dialog.choose()` (the tests' way to close) must reset Contain now mode: after
  `contain_with`, it otherwise "contains" again instead of closing.
- `TEST_ONLY=name godot --headless --path . -s res://tests/run_tests.gd` runs the tests
  whose name contains `name` (no run.sh error grep: check the output yourself).
- Every move between nights or weeks reloads the scene, so per-night state in main.gd
  (like `_case_result`) starts fresh.

## Playtest feedback so far (from the owner)

1. Case-insensitive names, copy/paste, `User` column confusion -> done (kept
   UserPrincipalName, added suggestions).
2. Autocomplete, checkpoints/stars, realistic SIEM look -> done.
3. Less spoon-feeding (owner liked having to discover TravelRequests), immersion,
   SLA -> done in milestone 2.
4. "Looks perfect." Next request: a **2D room** with a playable character who walks to
   the desk and opens the laptop, after which the SIEM opens.

## Playtest feedback, continued

5. Pixel office in side view like the owner's reference images -> done (sprint 4).
6. Sprint 5 direction from the owner: "Granny-style" nights, five of them, promotion at
   the end, Morgan reviewing each night; failing a night = a strike, "2/3 strikes" fired;
   carry-over left to us (we did it); fixed nights for now.

## Sprint 8 (in-game features, owner: "building from easiest working up")

Commendations, summarize + query history, pause and settings, sound, tips, practice,
threat intel (night 3+), Morgan's hints and phone calls; each is its own commit. Phone
design choices: only people on call or at work pick up (Owen, Ellie, Nadia once she's in
on night 2), the rest go to voicemail, and some greetings carry clues (Lena's expo, Jon's
Dublin summit, Priya's "read my handover"); calls never give a verdict and aren't
evidence, so the logs stay central. Owen's answers teach responses (revoke sessions for a
stolen session, isolate a taken-over laptop). Threat intel covers 12 indicators.

## Next steps

Release 1.0 is out. The owner is collecting playtest feedback from other analysts and will
send it in one batch. After that, the agreed idea is relationships with visible
consequences (owner's "gamify" question; options 1 and 2, the case board and the
attacker's clock, went into release 1.0).

Feedback after 1.0 (three testers): one reached night 3 and said "it's fine"; one from
cybersecurity enjoyed it and wouldn't change the nights; one from outside it got a bit bored,
because the subject didn't interest them. The last two both suggested first person. Owner's
decision: try first person on a branch, then, if it stays, add things to do away from the
logs (physical clues: a door, a badge that doesn't match a face, a note that contradicts a log).

First person was then shown to people and got good feedback; the only change asked for was one
sound per alert and no flashing laptop (done).

Older notes:

- Night 3 done (sprint 7). Nights 4-5 (owner agreed to the arc): 4 "alone" (Morgan off sick,
  night 2's consequences return: aisha_token_live / mei_not_warned; Warehouse Portal
  maintenance Sun 13 Dec 02:00-04:00, CHG-2201, is already in the data as a hook; Tom's
  noise could hide a real password spray), 5 "the big one" (multi-stage intrusion,
  escalation decision, promotion review).
- Pass mark and strike count are first guesses: tune after playtests.

- Done (sprint 4): pixel-art office, focus/coffee, Dev, Morgan on Chat, usernames.
- Earlier: 2D office room (original art drawn in code). Ideas to extend it: colleagues,
  the shift lead's office, a coffee machine as a break, the room reacting to incidents
  (wallboard, phone ringing), footstep and ambient sound.
- Done in sprint 3: shared generator, multi-incident shift, case 2 (TP), response
  actions, arrivals with toast and wallboard, shift summary.
- Night 5 "the big one": hooks ready: door_code_reported (else the caller tries Dev),
  spray_missed / clara_forwarding_live, pricing_leak_missed / jon_session_killed,
  lena_lure_waiting, portal_upgrade_broken, ravi_woken_for_nothing / ravi_informed. Server
  room door as a physical clue; escalation decision; promotion review.
- Next candidates: a playtest with people from the target audience; more inbox noise;
  the general scenario generator; accessibility; localisation.
- Unverified: whether "Halden & Rowe" or "Nightjar SIEM" are real names. The game's MITRE
  IDs were verified in December 2026 (the design doc's were not checked).
