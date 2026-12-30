---
title: ADR-002 Expose attendees and organizer in events JSON
type: adr
status: Accepted
date: 2026-05-15
tags:
- adr
- calkit
---

# ADR-002: Expose attendees and organizer in events JSON

> Copié de l'ancien vault de notes le 30/12/2026.

## Status

Accepted

---

## Context

The current JSON output of `calkit events today --json`, `calkit events range --json` and `calkit events search --json` exposes the event metadata `title`, `start`, `end`, `location`, `notes`, `calendar` and the `calendarItemIdentifier`, but **does not expose the participants** (`attendees`) nor the **organizer** of the event.

EventKit exposes these fields natively:
- `EKEvent.organizer: EKParticipant?`
- `EKEvent.attendees: [EKParticipant]?`

Each `EKParticipant` carries `name: String?`, `url: URL` (mailto URL containing the email), `participantStatus: EKParticipantStatus`, `participantRole: EKParticipantRole`, and `isCurrentUser: Bool`. The data is already fetched as part of any event read — exposing it costs nothing extra.

### External need (primary driver)

A meeting-notes pipeline ingests transcripts and summaries and writes them as meeting notes. The transcripts label speakers as `Speaker 1`, `Speaker 2`, ... — generic labels that need to be resolved into wikilinks to `{Person}` for the meeting note to be useful.

Without a structured list of participants from the calendar event tied to the recording, the resolution is impossible (or relies on fragile name extraction from the transcript). With `attendees` exposed by calkit, the pipeline can:
1. Look up the calendar event matching the recording (date/time window).
2. Read the attendee list with names and emails.
3. Map `Speaker N` to the actual attendee names with high confidence.

### Secondary use cases

- **Title/owner identification**: the `organizer` field gives the canonical author of the meeting, useful for attribution in meeting notes and downstream automation.
- **Status filtering**: filter by `participantStatus` to keep only attendees who accepted (`accepted`), useful for headcount or "who actually came" inferences.
- **Role-based logic**: distinguish `required` from `optional` attendees and `chair` from regular participants when generating summaries or follow-up actions.
- **Audit by email**: cross-reference attendees against contact notes for relationship mapping.

### Constitution alignment

The constitution § 8 (Governance / Modifying output format) states:

> JSON output structure is part of the public API. **Field additions are non-breaking.** Field removals or renames are breaking changes requiring a version bump and ADR.

Adding `attendees` and `organizer` is a field addition. By constitution, it is non-breaking, but the structural significance of the change (introducing a nested `ParticipantModel` type) warrants an ADR to lock the schema and the mapping conventions.

---

## Decision

Add `organizer` (object or `null`) and `attendees` (array, possibly empty) to the JSON serialization of every event returned by `calkit events today --json`, `calkit events range --json` and `calkit events search --json`. Always emitted, no opt-in flag.

### JSON schema

```json
{
  "id": "EVT-...",
  "title": "Weekly review",
  "start": "2026-05-15T10:00:00Z",
  "end": "2026-05-15T11:00:00Z",
  "location": "...",
  "notes": "...",
  "calendar": "Work",
  "organizer": {
    "name": "Camille Martin",
    "email": "camille@example.com",
    "isCurrentUser": true
  },
  "attendees": [
    {
      "name": "Alex Dupont",
      "email": "alex@example.com",
      "status": "accepted",
      "role": "required",
      "isCurrentUser": false
    },
    {
      "name": null,
      "email": "guest@example.com",
      "status": "pending",
      "role": "optional",
      "isCurrentUser": false
    }
  ]
}
```

### Field rules

| Field | Type | Source | Notes |
|-------|------|--------|-------|
| `organizer` | `object \| null` | `EKEvent.organizer` | `null` when EventKit returns `nil` (event with no organizer set) |
| `organizer.name` | `string \| null` | `EKParticipant.name` | `null` when EventKit does not provide a display name |
| `organizer.email` | `string \| null` | `EKParticipant.url` | Strip the `mailto:` prefix from the URL. `null` if the URL is not a mailto |
| `organizer.isCurrentUser` | `bool` | `EKParticipant.isCurrentUser` | — |
| `attendees` | `array` | `EKEvent.attendees ?? []` | Empty array if EventKit returns `nil` or an empty list |
| `attendees[].name` | `string \| null` | `EKParticipant.name` | — |
| `attendees[].email` | `string \| null` | `EKParticipant.url` | Same `mailto:` stripping logic as organizer |
| `attendees[].status` | `string` | `EKParticipant.participantStatus` | Lowercase mapping below |
| `attendees[].role` | `string` | `EKParticipant.participantRole` | Lowercase mapping below |
| `attendees[].isCurrentUser` | `bool` | `EKParticipant.isCurrentUser` | — |

### Enum mapping: `EKParticipantStatus` -> string

| EventKit enum | JSON string |
|---------------|-------------|
| `.unknown` | `"unknown"` |
| `.pending` | `"pending"` |
| `.accepted` | `"accepted"` |
| `.declined` | `"declined"` |
| `.tentative` | `"tentative"` |
| `.delegated` | `"delegated"` |
| `.completed` | `"completed"` |
| `.inProcess` | `"in-process"` |

### Enum mapping: `EKParticipantRole` -> string

| EventKit enum | JSON string |
|---------------|-------------|
| `.unknown` | `"unknown"` |
| `.required` | `"required"` |
| `.optional` | `"optional"` |
| `.chair` | `"chair"` |
| `.nonParticipant` | `"non-participant"` |

### Always emitted, no opt-in

Both fields are unconditionally serialized. There is no `--with-attendees` flag. Rationale: per constitution § 8, field additions are non-breaking by convention — any consumer that ignores the new keys is unaffected. Gating the data behind a flag would force each consumer (notes pipeline, future LLM agents, ad-hoc shell scripts) to know about and pass the flag, with no measurable performance benefit (the EventKit calls already materialize the participants).

---

## Consequences

### Positive

- **Notes pipeline enabled**: the pipeline can resolve `Speaker N` labels to wikilinks deterministically using the real attendee list.
- **Non-breaking by constitution**: consumers that ignore the new fields continue to work unchanged.
- **Zero EventKit cost**: participants are already fetched as part of the event read — no extra syscalls, no perf impact.
- **LLM-friendly structure**: nested objects with named fields are directly usable by LLM agents without parsing heuristics.
- **Foundation for filtering**: future commands like `calkit events range --attendees-status accepted` become trivial to layer on the same schema.
- **Privacy is local-only**: emails never leave the binary. Consumers (notes pipeline, other local agents) already have direct EventKit access on the same machine — no new exposure surface.

### Negative

- **Schema lock**: once consumers depend on the keys and the enum strings, changing them becomes a breaking change requiring a new ADR. The mapping above is the contract.
- **Constitution § 7.3 (Manual testing checklist) needs an update**: the next release PR must add a verification line for the new fields (valid JSON with `organizer` and `attendees`, correct enum strings, `null` cases for events without organizer).
- **Text formatter unchanged for now**: `TextFormatter` keeps the existing one-line-per-event layout. A future ADR may extend the human-readable rendering, but the visual density tradeoff is out of scope here.

### Impacted files

- `Sources/calkit/Models/ParticipantModel.swift` -- **new file**, holds the `ParticipantModel` struct and the two enum-to-string mappings.
- `Sources/calkit/Models/EventModel.swift` -- add `organizer: ParticipantModel?` and `attendees: [ParticipantModel]` fields.
- `Sources/calkit/Services/EventKitService.swift` (or whichever service builds `EventModel` from `EKEvent`) -- extract `organizer` and `attendees` from `EKEvent` and instantiate `ParticipantModel` values.
- `Sources/calkit/Output/JSONFormatter.swift` -- serialize the new fields in event JSON output (today, range, search).
- `Sources/calkit/Output/TextFormatter.swift` -- **unchanged** for this ADR.
- `constitution.md` § 7.3 -- testing checklist update, **to be done in the implementing PR**, not as part of this ADR.

---

## Alternatives Considered

### Option 1: Opt-in flag `--with-attendees`

Gate the new fields behind a CLI flag, off by default.

**Rejected because**: (a) the constitution § 8 already classifies field additions as non-breaking — consumers that ignore the keys are safe by convention; (b) every consumer (notes pipeline, LLM agents, scripts) would have to know about and pass the flag, complicating the CLI contract for no real benefit; (c) no measurable performance benefit — the EventKit calls that materialize participants are the same calls already made to build the event.

### Option 2: Flat array of RFC 5322-style strings

Expose `attendees: ["Alex Dupont <alex@example.com>", ...]` as parsed strings.

**Rejected because**: drops the structure (`status`, `role`, `isCurrentUser`), forces every consumer to re-parse names and emails, blocks downstream use cases like filtering by `status: accepted` or distinguishing `required` vs `optional` attendees. RFC 5322 parsing is also notoriously brittle for non-ASCII names.

### Option 3: Minimal `[{name, email}]` only

Expose attendees with only `name` and `email`, drop `status`, `role`, and `isCurrentUser`.

**Rejected because**: leaves obvious value on the table for negligible code savings. `status` and `role` are first-class EventKit fields that enable filtering (accepted-only attendees, required vs optional) and proper organizer/chair attribution. `isCurrentUser` is needed for the notes pipeline to skip self-references when resolving speakers.

### Option 4: Status quo (do nothing)

Keep the JSON shape as it is today.

**Rejected because**: structural information present in EventKit is unnecessarily withheld from consumers. The notes need stays unmet, forcing fragile alternatives (regex on transcript, manual mapping). No upside — only opportunity cost.

---

## Relations

- impacts calkit
- related_to [ADR-001 Swift EventKit vs Alternatives](ADR-001-swift-eventkit-vs-alternatives.md)

## Observations

- [decision] Expose `organizer` and `attendees` in events JSON, always emitted, no opt-in flag (2026-05-15)
- [schema] `organizer` is `object | null`; `attendees` is array (possibly empty)
- [schema] Email derived from `EKParticipant.url` by stripping `mailto:` prefix
- [mapping] `EKParticipantStatus` -> lowercase string: unknown|pending|accepted|declined|tentative|delegated|completed|in-process
- [mapping] `EKParticipantRole` -> lowercase string: unknown|required|optional|chair|non-participant
- [rejected] Opt-in flag `--with-attendees` — adds CLI complexity for no benefit, conflicts with constitution § 8 non-breaking rule
- [rejected] Flat RFC 5322 strings — drops structure, forces re-parsing, brittle on non-ASCII names
- [rejected] Minimal `{name, email}` only — drops filtering/role information for negligible code savings
- [rejected] Status quo — leaves the notes need unmet for no reason
- [followup] Update constitution § 7.3 manual testing checklist in the implementing PR
- [driver] Primary external driver: a notes pipeline needs structured attendees to resolve `Speaker N` transcript labels to `...` wikilinks
