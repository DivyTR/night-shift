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

## Candidates for milestone 1 (to discuss)

- Evidence board: pin rows from results, as the "build the timeline" step
- Severity and response choice (isolate host, disable account, escalate), not just classification
- Report editor with structured fields
- Case 2, "The invoice email" (True Positive, phishing) and a mail table
- Hints that cost score
- Query history and saved queries
- `summarize ... by` and `extend` in NQL

## Later (from the design document)

3D office and walking, NPCs and dialogue, the general scenario generator and
linter, save/load, settings and accessibility options, localisation, audio.
