# calkit Constitution

> EventKit CLI for LLM-driven calendar and reminder management on macOS.

---

## 1. Core Principles (Immutable)

These principles are non-negotiable. Any change requires an ADR with explicit justification.

1. **EventKit Only** -- All calendar and reminder access goes through Apple's EventKit framework. No third-party calendar APIs, no direct CalDAV implementation, no network calls. EventKit handles provider abstraction (Gmail, Office 365, iCloud, Fastmail, CalDAV) via System Settings > Internet Accounts.

2. **Zero External Dependencies** -- No Swift Package Manager, no CocoaPods, no Carthage, no swift-argument-parser. The only allowed frameworks are Apple system frameworks (EventKit, Foundation). The binary must compile with `swiftc` alone.

3. **Single Autonomous Binary** -- The deliverable is one static binary (~1 MB), copyable to any macOS machine. No runtime dependencies, no config files, no data directories. First launch triggers the system permission dialog for Calendar/Reminders access.

4. **LLM-First CLI Design** -- The help system is semantic, hierarchical, and example-rich. Every command and subcommand produces help text that an LLM can parse to understand capabilities, arguments, and usage patterns without external documentation.

5. **Read-Write Symmetry** -- calkit is not read-only. It creates, updates, and deletes events and reminders. Write operations require explicit identifiers and produce confirmation output.

---

## 2. Stack & Constraints

| Aspect | Value |
|--------|-------|
| Language | Swift (system version shipped with Xcode CLT) |
| Minimum target | macOS 10.15 Catalina |
| Frameworks | EventKit, Foundation |
| Build tool | `swiftc` via Xcode Command Line Tools |
| Package manager | None (forbidden) |
| Binary type | Single executable, no dylibs |
| Permissions | Calendar + Reminders (granted at first launch via system dialog) |
| Deployment | Copy binary to target machine, run once to trigger permission prompt |

### Swift version policy

Use the Swift version installed with the current Xcode Command Line Tools. No version pinning. Avoid language features that require Swift 5.9+ unless macOS Catalina support is verified.

---

## 3. Project Structure

```
calkit/
  constitution.md          # This file
  Makefile                 # Build, clean, install targets
  Sources/
    calkit/
      main.swift           # Entry point, argument routing
      CLI/
        ArgumentParser.swift   # Hand-rolled argument parsing
        HelpGenerator.swift    # Semantic help text generation
        CommandRouter.swift    # Routes parsed args to command handlers
      Commands/
        CalendarCommands.swift # calendars list
        EventCommands.swift    # events today|range|search|create|update|delete
        ReminderCommands.swift # reminders lists|list|create|complete|delete
      Services/
        CalendarService.swift  # EventKit EKEventStore calendar operations
        ReminderService.swift  # EventKit EKEventStore reminder operations
        PermissionService.swift # Permission request and status checking
      Models/
        CalendarModel.swift    # Internal calendar representation
        EventModel.swift       # Internal event representation
        ReminderModel.swift    # Internal reminder representation
        RecurrenceRule.swift   # Recurrence rule parsing and creation
      Output/
        JSONFormatter.swift    # --json output formatting
        TextFormatter.swift    # Human-readable default output
        ErrorFormatter.swift   # Structured error messages with exit codes
```

### File responsibility rule

One file = one responsibility. No file exceeds 300 lines. If it does, split by sub-responsibility.

---

## 4. CLI Design Principles

### 4.1 Command hierarchy

```
calkit <domain> <action> [arguments] [options]
```

Domains: `calendars`, `events`, `reminders`.
Each domain has its own set of actions. No global actions exist outside domains.

### 4.2 Help system

Every level produces help:

```
calkit --help              # Top-level: lists domains with descriptions
calkit events --help       # Domain: lists actions with descriptions
calkit events create --help # Action: full usage, arguments, options, examples
```

Help text follows this structure:
- **Usage line** -- exact syntax
- **Description** -- one sentence explaining what the command does
- **Arguments** -- required positional args with types
- **Options** -- optional flags with defaults and types
- **Examples** -- 2-3 concrete examples with realistic data

### 4.3 Date/time formats

- Date input: `YYYY-MM-DD` (e.g., `2026-03-16`)
- DateTime input: `YYYY-MM-DDTHH:MM` (e.g., `2026-03-16T14:30`)
- Shorthand: `today`, `tomorrow`, `yesterday` accepted where a date is expected
- Output: ISO 8601 in JSON mode, localized human-readable in text mode

### 4.4 Output modes

- **Default (text)**: Human-readable, aligned columns, no trailing whitespace
- **JSON (`--json`)**: Machine-parseable, one JSON object per line for lists, single object for single items. Always valid JSON. No extra text outside the JSON structure.

### 4.5 Identifier format

Events and reminders are referenced by their EventKit `calendarItemIdentifier`. This is a stable UUID string. Commands that return items always include the identifier. Commands that modify items accept the identifier as the first positional argument.

---

## 5. Code Conventions

### 5.1 Naming

| Element | Convention | Example |
|---------|-----------|---------|
| Types, protocols, enums | PascalCase | `EventCommand`, `OutputFormat` |
| Functions, methods, variables | camelCase | `fetchEvents`, `startDate` |
| Constants | camelCase | `defaultCalendarName` |
| Enum cases | camelCase | `.thisEvent`, `.futureEvents` |
| Files | PascalCase matching primary type | `EventCommands.swift` |

### 5.2 Error handling

- All EventKit operations use `do/catch` blocks
- Errors produce structured messages to stderr: `calkit: error: <message>`
- Never crash. Never `fatalError()` in production paths. Never force-unwrap optionals from external data.

### 5.3 Exit codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | General error (invalid arguments, unknown command; for `events update`/`events delete`, any unknown option, refused before any calendar access) |
| 2 | Permission denied (Calendar or Reminders access not granted) |
| 3 | Not found (calendar, event, or reminder ID does not exist) |
| 4 | EventKit operation failed (save/delete error from the store) |
| 5 | Refused by `--isolated-only`: `events update`/`events delete` on a recurring event (series or detached occurrence); checked before any save or remove, nothing modified. Without `--isolated-only`, recurring events are handled as before. Also refused by `--personal-only` (`events update` only): an event with attendees, or whose organizer is present and is not the current user; checked before any save, nothing modified. Without `--personal-only`, such events are handled as before |

### 5.4 Async/sync pattern

EventKit requires the main run loop for permission callbacks. Use `DispatchSemaphore` or `RunLoop` to bridge async EventKit APIs into the synchronous CLI flow. No async/await unless macOS 12+ only features are needed (and they are not, given Catalina target).

### 5.5 Permission flow

1. Check current authorization status for Calendar and Reminders
2. If not determined, request access and wait for response
3. If denied, print a clear message explaining how to grant access via System Settings, then exit with code 2
4. Never proceed with EventKit operations without confirmed authorization

---

## 6. Commands

### Build

```bash
swiftc -o calkit \
  Sources/calkit/main.swift \
  Sources/calkit/CLI/*.swift \
  Sources/calkit/Commands/*.swift \
  Sources/calkit/Services/*.swift \
  Sources/calkit/Models/*.swift \
  Sources/calkit/Output/*.swift \
  -framework EventKit \
  -framework Foundation \
  -O \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker Sources/calkit/Info.plist
```

`calkit` is a bare `swiftc`-built executable, not an app bundle -- it has no
`Info.plist` by default. macOS TCC refuses Calendar/Reminders authorization
requests (`EKEventStore.requestFullAccessToEvents`) from an executable with no
usage-description keys declared: the request returns `granted:false` instantly,
with no system popup, and `authorizationStatus` never leaves `.notDetermined`.
The `-sectcreate __TEXT __info_plist` linker flag embeds
`Sources/calkit/Info.plist` directly into the Mach-O binary so TCC can read it.
This does not make `codesign -d` report `Info.plist=bound` -- that field
tracks code-signature resource sealing for app bundles, a separate mechanism;
TCC reads the embedded `__TEXT,__info_plist` section independently of it.
Verify with `otool -s __TEXT __info_plist calkit` (section must be non-empty)
or `strings calkit | grep NSCalendarsUsageDescription`.

`Info.plist` declares **three** usage-description keys per domain --
legacy, full-access, and write-only:

- `NSCalendarsUsageDescription` / `NSRemindersUsageDescription` -- read by
  older EventKit authorization APIs.
- `NSCalendarsFullAccessUsageDescription` /
  `NSRemindersFullAccessUsageDescription` -- read by macOS 14+ when the
  caller uses `requestFullAccessToEvents`/`requestFullAccessToReminders`
  (the APIs `EventKitService.swift` actually calls). Missing these two keys
  reproduces the exact "Calendar request never even reaches tccd" symptom
  publicly documented for other TCC-affected CLIs/desktop apps on macOS 14+
  (e.g. anthropics/claude-code#63032, openai/codex#21228) -- confirmed here
  via system log inspection: the Calendar request from `calkit` never
  generated a `tccd` IPC entry at all (synchronous in-process refusal),
  while Reminders (whose full-access key was already present from the first
  fix) did reach `tccd` and worked.
- `NSCalendarsWriteOnlyAccessUsageDescription` /
  `NSRemindersWriteOnlyAccessUsageDescription` -- a third key macOS
  14+/iOS 17+ added alongside the two above. `calkit` only ever requests
  full access, never write-only, so this key is not expected to be strictly
  required by the APIs actually called -- but it was added after a
  developer-forum report describing the exact same silent-failure symptom
  (`requestFullAccessToEvents` returning `granted:false` with no `tccd`
  contact) that was resolved by adding it. Kept for parity across both
  domains: cheap, and covers any OS version/entitlement-evaluation
  difference between this machine and others `calkit` might run on. All six
  keys are kept together.

### Code signing (stable identity, not adhoc)

An embedded `Info.plist` is necessary but **not sufficient** for Calendar.
`calkit` built with plain `swiftc` gets an **adhoc** signature
(`codesign -d` shows `Signature=adhoc`, `TeamIdentifier=not set`) -- an
identity with no stable Team Identifier. Without a stable identity, macOS'
TCC attribution can fall back to the **parent process** that launched
`calkit` (e.g. the terminal app) instead of binding the grant to `calkit`
itself, which makes `calkit`'s own `Info.plist` declaration irrelevant to
what TCC actually evaluates. Reminders happened to keep working through the
first fix because its legacy authorization path is more lenient about this;
Calendar's `requestFullAccessToEvents` is not.

The fix: sign `calkit` with **any real (non-adhoc) code signing identity**
that has a Team Identifier -- it does not need to be an Apple Developer
Program membership. `make sign` (a prerequisite of `install` and
`test-integration`) resolves an identity via
`scripts/setup-codesign-cert.sh`, which prefers, in order:

1. `CALKIT_CODESIGN_IDENTITY` env var, if set (explicit override).
2. A local self-signed `calkit-codesign` certificate, if one was already
   created on this machine by a previous run of this script.
3. Any `Apple Development: ...` identity already present in the keychain
   (created once via Xcode > Settings > Accounts > Manage Certificates,
   free with any Apple ID, no paid Program needed). This is preferred over
   minting a new self-signed cert when available: it needs no manual trust
   step and is what this machine already had at the time of this fix.
4. If neither exists, the script prints step-by-step instructions to create
   a local self-signed "Code Signing" certificate via Keychain Access'
   Certificate Assistant. That step is **not** scripted headlessly on
   purpose: trusting a new self-signed cert for code signing requires an
   interactive confirmation dialog (password prompt) regardless of how it's
   invoked, so scripting around it would just trigger the same GUI prompt.

`make sign` signs the **app bundle** (`calkit.app`, see next section), not
the bare `./calkit` binary -- `codesign -s "<identity>" --force --options
runtime --entitlements Sources/calkit/calkit.entitlements --deep calkit.app`.
A signing failure stops the target; it does not silently remove Hardened Runtime.

Hardened Runtime resource access also needs the Calendar entitlement
`com.apple.security.personal-information.calendars=true`; usage descriptions
in Info.plist and a valid signature are not substitutes. This declaration is
not a user permission grant: macOS still decides access and may ask the user.
See [Apple: Hardened Runtime resource access](https://developer.apple.com/documentation/xcode/configuring-the-hardened-runtime).

For Donaldo’s personal build, set `CALKIT_CODESIGN_IDENTITY` explicitly to an
existing certificate of Personal Team YNE82284QL, after checking validity and
revocation. Do not select the first Apple Development identity or create a
new identity. The operator’s installation record holds the chosen fingerprint.

**This setup is per-machine** (the resolved identity/certificate lives in
the local keychain, not in this repo) -- re-run `make sign` (or
`scripts/setup-codesign-cert.sh` standalone to check what it resolves to)
on every machine that builds `calkit`.

Verify: `codesign -dvvv /Applications/calkit.app` must show `Signature=`
naming a real authority (not `adhoc`) and a `TeamIdentifier=` other than
`not set`.

### App bundle & LaunchServices registration (BUG-002)

Code signing plus an embedded `Info.plist` are still **not sufficient**
for Calendar. Fourth fix attempt, superseding the previous three (Mach-O
`__TEXT,__info_plist` embedding alone, then + full-access keys, then +
write-only keys -- all insufficient, tracked in BUG-002):

`tccutil reset Calendar app.sowell.calkit` failed with `No such bundle
identifier "app.sowell.calkit"` even after all three prior fixes -- proof
that **LaunchServices never had a registration for `calkit`** at all,
regardless of what its `CFBundleIdentifier` said internally. A bare
`swiftc` executable with a Mach-O-embedded `Info.plist` section is not,
and cannot become, a LaunchServices-registered app identity: LaunchServices
indexes **real app bundles** (`Contents/Info.plist` on disk, discovered by
directory structure), not arbitrary Mach-O sections inside an executable.
The strict `kTCCServiceCalendar` path (`requestFullAccessToEvents`,
macOS 14+) requires that LaunchServices registration; the more tolerant
Reminders authorization path apparently does not, which is why Reminders
kept working through all three prior attempts while Calendar never did.

The fix: package `calkit` as a real bundle,

```
calkit.app/
  Contents/
    Info.plist          # same content as Sources/calkit/Info.plist
    MacOS/
      calkit             # the compiled binary, unchanged
```

and register it explicitly with LaunchServices via `lsregister -f`
(forces immediate indexing instead of waiting for the periodic background
scan). `make bundle` assembles the structure, `make sign` signs the whole
bundle (`--deep`), `make register` runs `lsregister -f`, and `make
install` does all of that plus repoints the CLI symlink -- one command,
same usage as before (`calkit <command>` keeps working unchanged, argv[0]
included, because the file the shell actually executes is still named
`calkit`, just relocated under `Contents/MacOS/`).

The embedded `-sectcreate __TEXT __info_plist` linker flag from `make
build` is kept on the bare binary too (harmless, and still exercised by
`Tests/integration/binary_info_plist.sh`) -- but it is **not** what fixes
Calendar. `Contents/Info.plist` inside a real bundle, discovered by
LaunchServices, is.

`APP_INSTALL_DIR` (Makefile variable, default `/Applications`) controls
where the bundle is installed; override it (e.g. `make install
APP_INSTALL_DIR=$$HOME/Applications`) on a machine where `/Applications`
isn't writable without admin rights.

Verify LaunchServices actually has the registration (not just that
`lsregister -f` exited 0):

```bash
/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -dump \
  | grep -A5 app.sowell.calkit
mdfind "kMDItemCFBundleIdentifier == 'app.sowell.calkit'"
tccutil reset Calendar app.sowell.calkit   # must now succeed (no longer
                                            # "No such bundle identifier")
```

### Clean

```bash
rm -f calkit
rm -rf $(APP_INSTALL_DIR)/calkit.app   # default: /Applications/calkit.app
```

### Install

```bash
make install
```

Runs `build` -> `bundle` -> `sign` -> `register`, then symlinks
`~/.local/bin/calkit` to `Contents/MacOS/calkit` inside the installed
bundle -- `calkit <command>` keeps working exactly as before from any
terminal.

### Verify

```bash
./calkit --help
./calkit calendars list
./calkit events today
./calkit reminders lists
```

---

## 7. Quality Gates

### Compilation

- `swiftc` must produce zero warnings. Treat warnings as errors during development.
- Build must succeed on a clean machine with only Xcode Command Line Tools installed.

### Static analysis

- Run `swiftlint` if available on the machine. Not a hard requirement (no external deps rule), but recommended during development.
- No force unwraps (`!`) on optionals from external sources (EventKit results, user input).
- No `print()` to stdout for errors -- errors go to stderr via `FileHandle.standardError`.

### Manual testing checklist

Before any release, verify these commands produce correct output:

- [ ] `calkit --help` -- displays full help
- [ ] `calkit calendars list` -- lists all visible calendars
- [ ] `calkit calendars list --json` -- valid JSON output
- [ ] `calkit events today` -- shows today's events
- [ ] `calkit events create "Test" --start 2026-03-16T10:00 --end 2026-03-16T11:00` -- creates event
- [ ] `calkit events delete <id>` -- deletes the created event
- [ ] `calkit reminders lists` -- lists all reminder lists
- [ ] `calkit reminders create "Test task" --list Reminders` -- creates reminder
- [ ] `calkit reminders complete <id>` -- completes the reminder
- [ ] `calkit reminders delete <id>` -- deletes the reminder
- [ ] `calkit events today --json` -- output includes `attendees` (array, possibly empty) and `organizer` (object or null) for each event (ADR-002)
- [ ] Invalid command produces helpful error message and exit code 1
- [ ] Running without Calendar permission produces clear message and exit code 2

### Output validation

- JSON mode: every output must be valid JSON (parseable by `jq .`)
- Text mode: no trailing whitespace, consistent column alignment
- Error messages: always prefixed with `calkit: error:`, always to stderr

---

## 8. Governance

### Adding external dependencies

**Forbidden.** If a use case seems to require an external dependency, an ADR must be written explaining:
1. Why the system frameworks are insufficient
2. What the dependency would provide
3. The impact on binary size, deployment, and the zero-deps principle

The ADR must be approved before any implementation. The expectation is that the answer is always "find a way with Foundation/EventKit".

### Adding new commands

Every new command must:
1. Follow the existing `calkit <domain> <action>` hierarchy
2. Include complete `--help` output with examples
3. Be added to the manual testing checklist in section 7
4. Be documented in the CLI reference section of this constitution

### Modifying exit codes

Exit codes are part of the public API (LLMs rely on them). Adding new exit codes requires updating this constitution. Changing existing codes is a breaking change.

### Modifying output format

JSON output structure is part of the public API. Field additions are non-breaking. Field removals or renames are breaking changes requiring a version bump and ADR.

### Version policy

No SemVer for now. The binary has no version flag until the CLI is stable enough to warrant one. When added, it will follow `calkit --version` outputting `calkit X.Y.Z`.
