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

## Candidates for milestone 2 (to discuss)

- Evidence board view: arrange pinned evidence on a timeline
- Severity and response choice (isolate host, disable account, escalate), not just classification
- Report editor with structured fields
- Case 2, "The invoice email" (True Positive, phishing) and a mail table
- Hints that cost score
- Query history and saved queries
- `summarize ... by` and `extend` in NQL

## Later (from the design document)

3D office and walking, NPCs and dialogue, the general scenario generator and
linter, save/load, settings and accessibility options, localisation, audio.
