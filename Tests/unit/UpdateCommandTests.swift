import Foundation
import EventKit

@main
struct UpdateTestRunner {
    static func main() {

        // --- Argument Parsing Tests ---

        runTest("testParseUpdateArgs_valid") {
            let args = ["abc123", "--title", "Réunion modifiée", "--start", "2026-03-20T15:00:00",
                        "--end", "2026-03-20T16:00:00", "--location", "Salle B", "--notes", "Nouveau contenu"]
            let result = UpdateEventArgs.parse(args)
            switch result {
            case .success(let parsed):
                assertEqual(parsed.id, "abc123")
                assertEqual(parsed.title ?? "", "Réunion modifiée")
                assertEqual(parsed.startStr ?? "", "2026-03-20T15:00:00")
                assertEqual(parsed.endStr ?? "", "2026-03-20T16:00:00")
                assertEqual(parsed.location ?? "", "Salle B")
                assertEqual(parsed.notes ?? "", "Nouveau contenu")
                assertFalse(parsed.useJSON)
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] unexpected error: \(err.message)\n".utf8))
            }
        }

        runTest("testParseUpdateArgs_missingId") {
            // No positional args at all — only options
            let args = ["--title", "Test"]
            let result = UpdateEventArgs.parse(args)
            switch result {
            case .success:
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] should have failed for missing ID\n".utf8))
            case .failure(let err):
                assertTrue(err.message.contains("ID") || err.message.contains("id") || err.message.contains("identifiant"),
                           "Error should mention missing ID: \(err.message)")
            }
        }

        runTest("testParseUpdateArgs_noFields") {
            // ID present but no fields to update
            let args = ["abc123"]
            let result = UpdateEventArgs.parse(args)
            switch result {
            case .success:
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] should have failed when no fields provided\n".utf8))
            case .failure(let err):
                assertTrue(err.message.contains("champ") || err.message.contains("modifier") || err.message.contains("option"),
                           "Error should mention no fields to update: \(err.message)")
            }
        }

        runTest("testParseUpdateArgs_invalidDate") {
            let args = ["abc123", "--start", "not-a-date"]
            let result = UpdateEventArgs.parse(args)
            switch result {
            case .success:
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] should have failed for invalid date\n".utf8))
            case .failure(let err):
                assertTrue(err.message.contains("invalide"),
                           "Error should mention invalid date: \(err.message)")
            }
        }

        // --- Output Formatting Tests ---

        runTest("testFormatUpdatedEventText") {
            let event = CKEvent(
                id: "abc123", title: "Réunion équipe (modifié)",
                start: "2026-03-20T15:00:00+01:00", end: "2026-03-20T16:00:00+01:00",
                calendar: "Travail", calendarId: "def456",
                location: "", notes: "", isAllDay: false, url: ""
            )
            let output = TextFormatter.formatUpdatedEvent(event)
            assertTrue(output.hasPrefix("Événement mis à jour."), "Should start with update confirmation")
            assertTrue(output.contains("abc123"), "Should contain event ID")
            assertTrue(output.contains("Réunion équipe (modifié)"), "Should contain updated title")
            assertTrue(output.contains("2026-03-20T15:00:00+01:00"), "Should contain start date")
            assertTrue(output.contains("2026-03-20T16:00:00+01:00"), "Should contain end date")
            assertTrue(output.contains("Travail"), "Should contain calendar name")
        }

        runTest("testFormatUpdatedEventJSON") {
            let event = CKEvent(
                id: "abc123", title: "Réunion équipe (modifié)",
                start: "2026-03-20T15:00:00+01:00", end: "2026-03-20T16:00:00+01:00",
                calendar: "Travail", calendarId: "def456",
                location: "Salle B", notes: "Nouveau", isAllDay: false, url: ""
            )
            let json = JSONFormatter.format(event)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] Output should be valid JSON object\n".utf8))
                return
            }
            assertEqual(parsed["id"] as? String ?? "", "abc123")
            assertEqual(parsed["title"] as? String ?? "", "Réunion équipe (modifié)")
            assertEqual(parsed["start"] as? String ?? "", "2026-03-20T15:00:00+01:00")
            assertEqual(parsed["end"] as? String ?? "", "2026-03-20T16:00:00+01:00")
            assertEqual(parsed["calendar"] as? String ?? "", "Travail")
            assertEqual(parsed["location"] as? String ?? "", "Salle B")
            assertEqual(parsed["notes"] as? String ?? "", "Nouveau")
        }

        // --- Unknown options are refused at parse time (code 1) ---

        runTest("testParseUpdateArgs_unknownOptionsRefused") {
            let cases: [[String]] = [
                ["abc123", "--title", "X", "--isolated-onyl"],   // typo
                ["abc123", "--title=X"],                          // unsupported `=` form
                ["abc123", "--dry-run", "--title", "X"],          // no dry-run exists
                ["abc123", "--title", "X", "-x"],
            ]
            for args in cases {
                switch UpdateEventArgs.parse(args) {
                case .success:
                    failCount += 1
                    FileHandle.standardError.write(Data("FAIL [\(currentTest)] accepted \(args)\n".utf8))
                case .failure(let err):
                    assertTrue(err.message.contains("option inconnue"), "message: \(err.message)")
                }
            }
        }

        runTest("testParseUpdateArgs_validOptionsStillAccepted") {
            let args = ["abc123", "--title", "T", "--start", "2026-03-20T15:00:00",
                        "--end", "2026-03-20T16:00", "--location", "L", "--notes", "--not-a-flag",
                        "--isolated-only", "--json"]
            switch UpdateEventArgs.parse(args) {
            case .success(let p):
                assertEqual(p.id, "abc123")
                assertEqual(p.title, "T")
                assertEqual(p.notes, "--not-a-flag", "value of a valued option is not an option")
                assertTrue(p.isolatedOnly)
                assertTrue(p.useJSON)
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] \(err.message)\n".utf8))
            }
            if case .success(let p) = UpdateEventArgs.parse(["abc123", "--title", "T"]) {
                assertFalse(p.isolatedOnly, "isolatedOnly is off by default")
                assertFalse(p.useJSON)
            } else {
                failCount += 1
            }
        }

        runTest("testUpdateFlow_unknownOption_noAccessNoStore") {
            for args in [["abc123", "--title", "X", "--isolated-onyl"],
                         ["abc123", "--title=X"],
                         ["abc123", "--dry-run", "--title", "X"]] {
                let probe = FlowProbe(event: EventFixtures.isolated())
                let o = EventWriteFlow.update(args: args, requestAccess: probe.requestAccess,
                                              store: probe.storeFactory)
                assertEqual(outcomeCode(o), 1, "\(args)")
                assertEqual(probe.accessCalls, 0, "no access request for \(args)")
                assertEqual(probe.storeCalls, 0, "no store for \(args)")
                assertEqual(probe.store.findCalls + probe.store.saveCalls, 0)
            }
        }

        // --- Lookup by calendarItemIdentifier: not found -> code 3, nothing saved ---

        runTest("testUpdateFlow_notFound_code3") {
            let probe = FlowProbe(event: nil)
            let o = EventWriteFlow.update(args: ["missing", "--title", "X"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 3)
            assertTrue(outcomeMessage(o).contains("introuvable"))
            assertEqual(probe.store.findCalls, 1)
            assertEqual(probe.store.saveCalls, 0)
        }

        runTest("testUpdateFlow_accessDenied_code2_noStore") {
            let probe = FlowProbe(event: EventFixtures.isolated())
            probe.accessGranted = false
            let o = EventWriteFlow.update(args: ["abc", "--title", "X"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 2)
            assertEqual(probe.storeCalls, 0)
        }

        // --- --isolated-only: series / detached refused (code 5) before save ---

        runTest("testUpdateFlow_isolatedOnly_refusesSeriesBeforeSave") {
            let series = EventFixtures.series(title: "Avant")
            let probe = FlowProbe(event: series)
            let o = EventWriteFlow.update(args: ["abc", "--title", "Après", "--isolated-only"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 5)
            assertTrue(outcomeMessage(o).contains("Rien n'a été modifié"))
            assertEqual(probe.store.findCalls, 1)
            assertEqual(probe.store.saveCalls, 0, "save must not be called")
            assertEqual(series.title, "Avant", "in-memory event left untouched")
        }

        runTest("testUpdateFlow_isolatedOnly_refusesDetachedBeforeSave") {
            let occ = EventFixtures.detached(title: "Avant")
            assertTrue(occ.isDetached, "double must report isDetached")
            assertFalse(occ.hasRecurrenceRules)
            let probe = FlowProbe(event: occ)
            let o = EventWriteFlow.update(args: ["abc", "--isolated-only", "--title", "Après"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 5)
            assertEqual(probe.store.saveCalls, 0, "save must not be called")
            assertEqual(occ.title, "Avant")
        }

        runTest("testUpdateFlow_isolatedOnly_acceptsIsolatedEvent") {
            let ev = EventFixtures.isolated(title: "Avant")
            let probe = FlowProbe(event: ev)
            let o = EventWriteFlow.update(args: ["abc", "--title", "Après", "--isolated-only", "--json"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 0)
            assertEqual(probe.store.saveCalls, 1)
            if case .ok(let e, let useJSON) = o {
                assertEqual(e.title, "Après")
                assertFalse(e.recurrent)
                assertTrue(useJSON)
            }
        }

        // --- Without --isolated-only: previous behaviour kept ---

        runTest("testUpdateFlow_withoutOption_seriesStillUpdated") {
            let series = EventFixtures.series(title: "Avant")
            let probe = FlowProbe(event: series)
            let o = EventWriteFlow.update(args: ["abc", "--title", "Après"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 0)
            assertEqual(probe.store.saveCalls, 1)
            assertEqual(series.title, "Après")
            if case .ok(let e, _) = o { assertTrue(e.recurrent, "export flags the series") }
        }

        runTest("testUpdateFlow_storeError_code4") {
            let probe = FlowProbe(event: EventFixtures.isolated())
            probe.store.saveError = NSError(domain: "test", code: 1)
            let o = EventWriteFlow.update(args: ["abc", "--title", "X"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 4)
        }

        runTest("testRecurrenceGuard_truthTable") {
            assertFalse(RecurrenceGuard.isRecurrent(hasRecurrenceRules: false, isDetached: false))
            assertTrue(RecurrenceGuard.isRecurrent(hasRecurrenceRules: true, isDetached: false))
            assertTrue(RecurrenceGuard.isRecurrent(hasRecurrenceRules: false, isDetached: true))
            assertTrue(RecurrenceGuard.isRecurrent(hasRecurrenceRules: true, isDetached: true))
        }

        // --- Additive `recurrent` JSON field ---

        runTest("testEventJSON_recurrentField") {
            let base = CKEvent(
                id: "abc123", title: "T",
                start: "2026-03-20T15:00:00+01:00", end: "2026-03-20T16:00:00+01:00",
                calendar: "Travail", calendarId: "def456",
                location: "", notes: "", isAllDay: false, url: ""
            )
            let series = CKEvent(
                id: "abc124", title: "S",
                start: "2026-03-20T15:00:00+01:00", end: "2026-03-20T16:00:00+01:00",
                calendar: "Travail", calendarId: "def456",
                location: "", notes: "", isAllDay: false, url: "", recurrent: true
            )
            for (event, expected) in [(base, false), (series, true)] {
                let json = JSONFormatter.format(event)
                guard let data = json.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    failCount += 1
                    FileHandle.standardError.write(Data("FAIL [\(currentTest)] invalid JSON\n".utf8))
                    continue
                }
                assertEqual(obj["recurrent"] as? Bool, expected, "recurrent key must be present")
                assertEqual(obj["id"] as? String, event.id, "existing fields unchanged")
                assertTrue(obj.keys.contains("organizer"), "organizer key still emitted")
            }
        }

        runTest("testSearchResultJSON_recurrentField") {
            let r = CKSearchResult(
                id: "abc123", title: "T",
                start: "2026-03-20T15:00:00+01:00", end: "2026-03-20T16:00:00+01:00",
                calendar: "Travail", calendarId: "def456",
                location: "", notes: "", isAllDay: false, url: "", matchedOn: "title",
                recurrent: true
            )
            let json = JSONFormatter.format([r])
            guard let data = json.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  let obj = arr.first else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] invalid JSON\n".utf8))
                return
            }
            assertEqual(obj["recurrent"] as? Bool, true)
            assertEqual(obj["matchedOn"] as? String, "title")
        }

        runTest("testUpdateFlow_ambiguousArguments_noAccessNoStore") {
            for args in [["abc", "--title", "--isolated-only", "--json"], ["abc", "other", "--title", "X", "--isolated-only"]] {
                let probe = FlowProbe(event: EventFixtures.series())
                let o = EventWriteFlow.update(args: args, requestAccess: probe.requestAccess,
                                               store: probe.storeFactory)
                assertEqual(outcomeCode(o), Int32(1), "Ambiguous arguments must fail before access")
                assertEqual(probe.accessCalls, 0)
                assertEqual(probe.storeCalls, 0)
                assertEqual(probe.store.saveCalls, 0)
                assertEqual(probe.store.removeCalls, 0)
            }
        }

        // --- --personal-only: attendees / foreign organizer refused (code 5) before save ---

        runTest("testParticipantGuard_rules") {
            assertTrue(ParticipantGuard.isPersonal(hasAttendees: false, organizerIsCurrentUser: nil), "no organizer, no attendees")
            assertTrue(ParticipantGuard.isPersonal(hasAttendees: false, organizerIsCurrentUser: true), "organizer is me")
            assertFalse(ParticipantGuard.isPersonal(hasAttendees: false, organizerIsCurrentUser: false), "foreign organizer")
            assertFalse(ParticipantGuard.isPersonal(hasAttendees: true, organizerIsCurrentUser: nil), "attendees")
            assertFalse(ParticipantGuard.isPersonal(hasAttendees: true, organizerIsCurrentUser: true), "attendees, organizer me")
        }

        runTest("testParseUpdateArgs_personalOnlyFlag") {
            switch UpdateEventArgs.parse(["abc", "--isolated-only", "--personal-only", "--title", "T", "--json"]) {
            case .success(let p):
                assertTrue(p.personalOnly); assertTrue(p.isolatedOnly); assertEqual(p.title, "T")
            case .failure(let e): assertTrue(false, "unexpected failure: \(e.message)")
            }
            switch UpdateEventArgs.parse(["abc", "--title", "T"]) {
            case .success(let p): assertFalse(p.personalOnly, "personalOnly is off by default")
            case .failure(let e): assertTrue(false, "unexpected failure: \(e.message)")
            }
        }

        runTest("testUpdateFlow_personalOnly_valueCannotEatFlag_noAccess") {
            for args in [["abc", "--title", "--personal-only", "--isolated-only", "--json"],
                         ["abc", "--isolated-only", "--notes", "--personal-only", "--json"],
                         ["abc", "--personal-onyl", "--title", "X"]] {
                let probe = FlowProbe(event: EventFixtures.withAttendees())
                let o = EventWriteFlow.update(args: args, requestAccess: probe.requestAccess,
                                               store: probe.storeFactory)
                assertEqual(outcomeCode(o), Int32(1), "\(args)")
                assertEqual(probe.accessCalls, 0)
                assertEqual(probe.storeCalls, 0)
                assertEqual(probe.store.saveCalls, 0)
            }
        }

        runTest("testUpdateFlow_personalOnly_refusesAttendeesBeforeSave") {
            let event = EventFixtures.withAttendees(title: "Avant")
            let probe = FlowProbe(event: event)
            let o = EventWriteFlow.update(args: ["abc", "--isolated-only", "--personal-only", "--title", "Après", "--json"],
                                           requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), Int32(5))
            assertTrue(outcomeMessage(o).contains("--personal-only"))
            assertEqual(probe.store.saveCalls, 0)
            assertEqual(event.title, "Avant", "event not changed in memory")
        }

        runTest("testUpdateFlow_personalOnly_acceptsPersonalEvent") {
            let probe = FlowProbe(event: EventFixtures.isolated(title: "Avant"))
            let o = EventWriteFlow.update(args: ["abc", "--isolated-only", "--personal-only", "--title", "Après", "--json"],
                                           requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), Int32(0))
            assertEqual(probe.store.saveCalls, 1)
        }

        runTest("testUpdateFlow_withoutPersonalOnly_attendeesKeepPreviousBehaviour") {
            let probe = FlowProbe(event: EventFixtures.withAttendees(title: "Avant"))
            let o = EventWriteFlow.update(args: ["abc", "--isolated-only", "--title", "Après"],
                                           requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), Int32(0))
            assertEqual(probe.store.saveCalls, 1)
        }

        runTest("testUpdateFlow_personalOnly_seriesStillRefusedByIsolated") {
            let probe = FlowProbe(event: EventFixtures.series())
            let o = EventWriteFlow.update(args: ["abc", "--isolated-only", "--personal-only", "--title", "Après"],
                                           requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), Int32(5))
            assertEqual(probe.store.saveCalls, 0)
        }

        reportResults()
    }
}
