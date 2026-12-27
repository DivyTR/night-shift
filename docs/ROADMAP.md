# Roadmap

We build in small steps and decide the next one after playing the last.

## Milestone 0: desk-mode prototype (current)

- [x] One screen: alert, handover note, table list, query box, results table
- [x] NQL v0: `where`, `project`, `order by`, `take`, `distinct`, `count`
- [x] Case 1, "Late-night sign-in from abroad" (Benign Positive), with decoys
- [x] Close case with True Positive / Benign Positive / False Positive
- [x] Debrief: ground truth, timeline, evidence found or missed, score
- [x] Headless tests and CI
- [ ] Playtest: someone plays for 10 minutes without help and understands the goal

## Milestone 1: feels like a real SOC (current)

- [x] Analyst desktop with a fictional SIEM: incident queue, incident page, Logs page
- [x] Entities that pivot into Logs; handover as an incident comment
- [x] Query autocomplete (tables, operators, columns; prefix then substring match)
- [x] Pin result rows as evidence; investigation tasks tick off from pinned evidence
- [x] Close-incident dialog with closing comment
- [x] Shift report: three stars (right call, thorough, clean), points, hint queries for misses
- [x] Bundled fonts (Inter, JetBrains Mono NL)
- [ ] Playtest

## Milestone 2: make the player earn it (current)

- [x] Sign-in screen: difficulty (Guided, Standard, Expert) and clock (running or relaxed)
- [x] Standard: generic playbook instead of case-specific tasks; no live ticks
- [x] Entity cards (copy, insert into query) instead of pre-written queries
- [x] Handover moved to Mail without hints; context discovered in the inbox
- [x] Mail app; emails can be pinned as evidence
- [x] SLA: assign to acknowledge, acknowledge and resolve targets, breaches cost points
- [x] Clean star requires real evidence (closes a guess-and-pin-one exploit)
- [ ] Playtest

## Sprint 3: a real attack (current)

- [x] Shared generator: one shift dataset (World) with tagged story rows per incident
- [x] Multi-incident shift: arrivals, per-incident evidence and SLA, clock skip when idle
- [x] Case 2 "Inbox rule after an unfamiliar sign-in" (True Positive: AiTM phish, token replay, BEC)
- [x] New tables: EmailEvents, UrlClickEvents, MailboxAuditLogs
- [x] Response actions at close; required/recommended/harmful per incident
- [x] Debrief: response feedback, MITRE ATT&CK techniques; end-of-shift summary
- [x] Office wallboard shows the live open-incident count
- [x] Verify MITRE technique IDs against attack.mitre.org (all 20, December 2026)
- [ ] Playtest

## Sprint 4: life on the night shift (current)

- [x] Username at sign-in, used as owner, in the title bar, taskbar and mail
- [x] Pixel-art office (original), wider than the screen, walk in depth
- [x] Focus drains; coffee restores it and costs shift time; tired = faster clock
- [x] Dev, a colleague with a branching chat and an optional clue
- [x] Morgan, the shift lead, on Chat: greets you, reacts to the High incident and to
      how you closed each case, with consequences
- [ ] Playtest

## Sprint 5: a week on nights (current)

- [x] Night rota: five nights, strikes, promotion to Tier 2 as the goal
- [x] Morgan's end-of-shift review: pass mark, grade, strike, what carries over
- [x] Two strikes and you're dismissed; a missed attack fails the night outright
- [x] Saved progress (browser storage), fixed week settings, "Start a new week"
- [x] Carry-over: flags from closing decisions change later nights (incidents, mail, Morgan, Dev)
- [x] Night 1 "Orientation": Lena (Benign Positive) + the office's new internet line (False Positive)
- [x] Night 2 "Quarter-end": Aisha's compromise (High) + Low alerts + the rule that wasn't tuned
- [x] ChangeRequests table (IT change calendar); "Ask for the rule to be tuned" action
- [x] Logs arrive as they happen; the day shift takes over at 08:30
- [x] Nights 3-5
- [ ] Playtest: is the pass mark (50%) fair? Is two strikes right?

## Sprint 6: look and feel (current)

- [x] Title screen: pixel-art street at night; clock in with a time card
- [x] Design system: two palettes (screens vs physical world), Atkinson Hyperlegible type
- [x] The rota and Morgan's review as printed forms with stamps
- [x] Workstation lock screen; SIEM, Mail and Chat restyled; Nightjar logo
- [x] A real desktop: three app icons, windows that open, minimise and close, taskbar states
- [ ] Playtest the new look

## Sprint 7: night 3, "Crying wolf" (current)

- [x] Endpoint logs (DeviceEvents) arrive in the SIEM on Friday
- [x] A frightening High that's an approved archive job; isolating the server hurts
- [x] A quiet Medium that's a real foothold on Jon's laptop; isolating it is required
- [x] Night 2's consequences reach night 3 (the Northgate payment, Aisha's mailbox)
- [x] Nights 4 and 5
- [ ] Playtest: is evidence-light play failing night 3 fair?

## Sprint 8: in-game features (current)

Built from easiest to hardest, each in its own commit:

- [x] Commendations: nine, on the rota and in Morgan's review, kept across weeks
- [x] Queries: `summarize count() by`, and a History menu in Logs
- [x] Pause menu (Esc) and settings: volume per bus, tips, full screen
- [x] Sound synthesised in code: UI, alerts, stamp, coffee, footsteps, phone, ambience
- [x] Tips for new analysts, once per screen
- [x] Practice: replay a finished night with the same carried-over flags
- [x] Threat intel lookups from night 3
- [x] Hints from Morgan: two per incident, 5 points each
- [x] Phone calls to staff, with voicemail and shift-time cost
- [ ] Playtest all of it (the owner)
- [ ] Listen to the sound on real speakers: levels are guesses

## Sprint 9: life off the laptop (current)

- [x] Focus rebalance: body clock, no free waits, nights start more tired
- [x] Alerts you can hear from the office (one sound, flashing wallboard)
- [x] Heavy eyelids, yawns, nodding off (with a Settings switch for the effects)
- [x] Coffee jitters after a 4th cup; snacks from the fridge
- [x] Motion-sensor lights
- [x] Dawn through the window
- [x] Playtest 1: slower drain, nods below 30%, sleep at 0%, no clock jumps (wait button), no yawn
- [ ] Playtest 2: is the new curve right?
- [x] With nights 4-5: a desk phone that rings, the server room door, a case board
- [ ] Dev visiting your desk

## Sprint 10: night 4, "Alone" (current)

- [x] Morgan off sick: no hints, her message from the evening, escalation to Ravi
- [x] The desk phone: rings in the office, answered at your desk, voicemail when missed
- [x] A password spray hiding behind Tom's familiar alert
- [x] The vendor's upgrade that looks like an intruder making an admin account
- [x] Night 3's loose ends come back (Jon's session, the second lure)
- [ ] Playtest night 4
- [x] Night 5: the big one, the server room door, the promotion review (sprint 11)

## Sprint 11: release 1.0, "The big one" (current)

- [x] The attacker's clock: incidents with timed next steps, stopped by the right
      response in time; *Contain now* takes actions without closing; a breach is a miss
- [x] The case board: clues from evidence across the week, on the corkboard and the rota
- [x] The case file: three questions at the end of the week, marked and explained
- [x] Night 5: the server room door (held or opened, depending on night 4's call), a fake
      vendor hotfix on the IT admin's laptop with five timed steps, a harmless USB alert
- [x] The last night must pass for promotion; a new "finished" ending otherwise
- [x] MITRE ATT&CK IDs verified; version number on the title screen
- [ ] Playtest the whole week with other analysts (the owner is collecting feedback)
- [ ] Balance: is night 5's clock fair (first step 24 game minutes after the alert)?

## Candidates for later (to discuss)

- Evidence board view: arrange pinned evidence on a timeline
- Report editor with structured fields
- Saved queries, and `extend` in NQL

## Later (from the design document)

3D office and walking, NPCs and dialogue, the general scenario generator and
linter, save/load, settings and accessibility options, localisation, audio.
