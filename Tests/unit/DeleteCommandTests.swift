import Foundation
import EventKit

@main
struct DeleteTestRunner {
    static func main() {

        // --- Argument Parsing Tests ---

        runTest("testParseDeleteArgs_valid_default") {
            let args = ["abc123"]
            let result = DeleteEventArgs.parse(args)
            switch result {
            case .success(let parsed):
                assertEqual(parsed.id, "abc123")
                assertEqual(parsed.span, "thisEvent", "Default span should be thisEvent")
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] unexpected error: \(err.message)\n".utf8))
            }
        }

        runTest("testParseDeleteArgs_futureEvents") {
            let args = ["abc123", "--span", "futureEvents"]
            let result = DeleteEventArgs.parse(args)
            switch result {
            case .success(let parsed):
                assertEqual(parsed.id, "abc123")
                assertEqual(parsed.span, "futureEvents")
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] unexpected error: \(err.message)\n".utf8))
            }
        }

        runTest("testParseDeleteArgs_missingId") {
            let args: [String] = []
            let result = DeleteEventArgs.parse(args)
            switch result {
            case .success:
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] should have failed for missing ID\n".utf8))
            case .failure(let err):
                assertTrue(err.message.contains("ID") || err.message.contains("id") || err.message.contains("identifiant"),
                           "Error should mention missing ID: \(err.message)")
            }
        }

        runTest("testParseDeleteArgs_invalidSpan") {
            let args = ["abc123", "--span", "allEvents"]
            let result = DeleteEventArgs.parse(args)
            switch result {
            case .success:
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] should have failed for invalid span\n".utf8))
            case .failure(let err):
                assertTrue(err.message.contains("span") || err.message.contains("thisEvent") || err.message.contains("futureEvents"),
                           "Error should mention valid span values: \(err.message)")
            }
        }

        runTest("testFormatDeletedEventText") {
            let output = TextFormatter.formatDeletedEvent(id: "abc123", title: "Reunion equipe", span: "thisEvent")
            assertTrue(output.hasPrefix("Evenement supprime.") || output.contains("supprim"),
                       "Should contain deletion confirmation: \(output)")
            assertTrue(output.contains("abc123"), "Should contain event ID")
            assertTrue(output.contains("Reunion equipe") || output.contains("quipe"),
                       "Should contain event title")
            assertTrue(output.contains("thisEvent"), "Should contain span value")
        }

        // --- Fix 5: --json flag tests ---

        runTest("testParseDeleteArgs_jsonFlag") {
            let args = ["abc123", "--json"]
            let result = DeleteEventArgs.parse(args)
            switch result {
            case .success(let parsed):
                assertEqual(parsed.id, "abc123")
                assertEqual(parsed.span, "thisEvent")
                assertTrue(parsed.useJSON, "Should detect --json flag")
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] unexpected error: \(err.message)\n".utf8))
            }
        }

        runTest("testParseDeleteArgs_jsonAndSpan") {
            let args = ["abc123", "--span", "futureEvents", "--json"]
            let result = DeleteEventArgs.parse(args)
            switch result {
            case .success(let parsed):
                assertEqual(parsed.id, "abc123")
                assertEqual(parsed.span, "futureEvents")
                assertTrue(parsed.useJSON, "Should detect --json flag with --span")
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] unexpected error: \(err.message)\n".utf8))
            }
        }

        runTest("testFormatDeletedEventJSON") {
            let json = JSONFormatter.formatDeletedEvent(id: "abc123", title: "Reunion equipe", span: "thisEvent")
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] Output should be valid JSON object\n".utf8))
                return
            }
            assertEqual(parsed["id"] as? String ?? "", "abc123")
            assertEqual(parsed["title"] as? String ?? "", "Reunion equipe")
            assertEqual(parsed["span"] as? String ?? "", "thisEvent")
            assertEqual(parsed["deleted"] as? Bool ?? false, true, "Should have deleted=true")
        }

        // --- Unknown options are refused at parse time (code 1) ---

        runTest("testParseDeleteArgs_unknownOptionsRefused") {
            for args in [["abc123", "--isolated-onyl"], ["abc123", "--span=futureEvents"],
                         ["abc123", "--dry-run"], ["abc123", "--force"]] {
                switch DeleteEventArgs.parse(args) {
                case .success:
                    failCount += 1
                    FileHandle.standardError.write(Data("FAIL [\(currentTest)] accepted \(args)\n".utf8))
                case .failure(let err):
                    assertTrue(err.message.contains("option inconnue"), "message: \(err.message)")
                }
            }
        }

        runTest("testParseDeleteArgs_validOptionsStillAccepted") {
            switch DeleteEventArgs.parse(["abc123", "--span", "futureEvents", "--isolated-only", "--json"]) {
            case .success(let p):
                assertEqual(p.span, "futureEvents")
                assertTrue(p.isolatedOnly)
                assertTrue(p.useJSON)
            case .failure(let err):
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [\(currentTest)] \(err.message)\n".utf8))
            }
            if case .success(let p) = DeleteEventArgs.parse(["abc123"]) {
                assertFalse(p.isolatedOnly, "isolatedOnly is off by default")
            } else {
                failCount += 1
            }
        }

        runTest("testDeleteFlow_unknownOption_noAccessNoStore") {
            for args in [["abc123", "--isolated-onyl"], ["abc123", "--span=futureEvents"],
                         ["abc123", "--dry-run"]] {
                let probe = FlowProbe(event: EventFixtures.isolated())
                let o = EventWriteFlow.delete(args: args, requestAccess: probe.requestAccess,
                                              store: probe.storeFactory)
                assertEqual(outcomeCode(o), 1, "\(args)")
                assertEqual(probe.accessCalls, 0)
                assertEqual(probe.storeCalls, 0)
                assertEqual(probe.store.findCalls + probe.store.removeCalls, 0)
            }
        }

        runTest("testDeleteFlow_notFound_code3") {
            let probe = FlowProbe(event: nil)
            let o = EventWriteFlow.delete(args: ["missing"], requestAccess: probe.requestAccess,
                                          store: probe.storeFactory)
            assertEqual(outcomeCode(o), 3)
            assertEqual(probe.store.removeCalls, 0)
        }

        runTest("testDeleteFlow_isolatedOnly_refusesSeriesAndDetachedBeforeRemove") {
            for ev in [EventFixtures.series(), EventFixtures.detached()] {
                for extra in [[], ["--span", "futureEvents"]] {
                    let probe = FlowProbe(event: ev)
                    let o = EventWriteFlow.delete(args: ["abc", "--isolated-only"] + extra,
                                                  requestAccess: probe.requestAccess,
                                                  store: probe.storeFactory)
                    assertEqual(outcomeCode(o), 5)
                    assertEqual(probe.store.findCalls, 1)
                    assertEqual(probe.store.removeCalls, 0, "remove must not be called")
                }
            }
        }

        runTest("testDeleteFlow_isolatedOnly_acceptsIsolatedEvent") {
            let probe = FlowProbe(event: EventFixtures.isolated(title: "Iso"))
            let o = EventWriteFlow.delete(args: ["abc", "--isolated-only"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 0)
            assertEqual(probe.store.removeCalls, 1)
            assertTrue(probe.store.lastRemoveSpan == .thisEvent)
        }

        runTest("testDeleteFlow_withoutOption_seriesFutureEventsStillRemoved") {
            let probe = FlowProbe(event: EventFixtures.series(title: "Série"))
            let o = EventWriteFlow.delete(args: ["abc", "--span", "futureEvents"],
                                          requestAccess: probe.requestAccess, store: probe.storeFactory)
            assertEqual(outcomeCode(o), 0)
            assertEqual(probe.store.removeCalls, 1)
            assertTrue(probe.store.lastRemoveSpan == .futureEvents, "span passed through unchanged")
            if case .ok(let r, _) = o {
                assertEqual(r.span, "futureEvents")
                assertEqual(r.title, "Série")
            }
        }

        runTest("testDeleteFlow_ambiguousArguments_noAccessNoStore") {
            for args in [["abc", "other", "--isolated-only"]] {
                let probe = FlowProbe(event: EventFixtures.series())
                let o = EventWriteFlow.delete(args: args, requestAccess: probe.requestAccess,
                                               store: probe.storeFactory)
                assertEqual(outcomeCode(o), Int32(1), "Ambiguous arguments must fail before access")
                assertEqual(probe.accessCalls, 0)
                assertEqual(probe.storeCalls, 0)
                assertEqual(probe.store.saveCalls, 0)
                assertEqual(probe.store.removeCalls, 0)
            }
        }

        reportResults()
    }
}
