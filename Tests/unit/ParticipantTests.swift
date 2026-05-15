import EventKit
import Foundation

@main
struct ParticipantTestRunner {
    static func main() {
        // MARK: - ParticipantModel.mapStatus tests

        runTest("mapStatus_unknown") {
            assertEqual(ParticipantModel.mapStatus(.unknown), "unknown")
        }

        runTest("mapStatus_pending") {
            assertEqual(ParticipantModel.mapStatus(.pending), "pending")
        }

        runTest("mapStatus_accepted") {
            assertEqual(ParticipantModel.mapStatus(.accepted), "accepted")
        }

        runTest("mapStatus_declined") {
            assertEqual(ParticipantModel.mapStatus(.declined), "declined")
        }

        runTest("mapStatus_tentative") {
            assertEqual(ParticipantModel.mapStatus(.tentative), "tentative")
        }

        runTest("mapStatus_delegated") {
            assertEqual(ParticipantModel.mapStatus(.delegated), "delegated")
        }

        runTest("mapStatus_completed") {
            assertEqual(ParticipantModel.mapStatus(.completed), "completed")
        }

        runTest("mapStatus_inProcess") {
            // ADR-002: enum `.inProcess` maps to lowercase string "in-process"
            assertEqual(ParticipantModel.mapStatus(.inProcess), "in-process")
        }

        // MARK: - ParticipantModel.mapRole tests

        runTest("mapRole_unknown") {
            assertEqual(ParticipantModel.mapRole(.unknown), "unknown")
        }

        runTest("mapRole_required") {
            assertEqual(ParticipantModel.mapRole(.required), "required")
        }

        runTest("mapRole_optional") {
            assertEqual(ParticipantModel.mapRole(.optional), "optional")
        }

        runTest("mapRole_chair") {
            assertEqual(ParticipantModel.mapRole(.chair), "chair")
        }

        runTest("mapRole_nonParticipant") {
            // ADR-002: enum `.nonParticipant` maps to lowercase string "non-participant"
            assertEqual(ParticipantModel.mapRole(.nonParticipant), "non-participant")
        }

        // MARK: - Email extraction tests (strip mailto:)

        runTest("extractEmail_mailtoPrefix_stripped") {
            let url = URL(string: "mailto:alice@example.com")
            assertEqual(ParticipantModel.extractEmail(from: url), "alice@example.com")
        }

        runTest("extractEmail_uppercaseMailto_stripped") {
            // RFC URL schemes are case-insensitive; URL normalizes scheme to lowercase
            // so absoluteString begins with "mailto:" regardless of input casing
            let url = URL(string: "MAILTO:bob@example.com")
            assertEqual(ParticipantModel.extractEmail(from: url), "bob@example.com")
        }

        runTest("extractEmail_nilURL_returnsNil") {
            assertTrue(ParticipantModel.extractEmail(from: nil) == nil,
                       "Nil URL should produce nil email")
        }

        runTest("extractEmail_nonMailtoURL_returnsNil") {
            let url = URL(string: "https://example.com/profile")
            assertTrue(ParticipantModel.extractEmail(from: url) == nil,
                       "Non-mailto URL should produce nil email")
        }

        // MARK: - CKEvent JSON: organizer null and attendees []

        runTest("eventJSON_organizerNull_attendeesEmpty") {
            let event = CKEvent(
                id: "evt-001",
                title: "Solo event",
                start: "2026-05-15T10:00:00+02:00",
                end: "2026-05-15T11:00:00+02:00",
                calendar: "Work",
                calendarId: "cal-001",
                location: "",
                notes: "",
                isAllDay: false,
                url: "",
                organizer: nil,
                attendees: []
            )
            let json = JSONFormatter.format(event)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_organizerNull_attendeesEmpty] Output should be valid JSON\n".utf8))
                return
            }
            // organizer must be present as JSON null
            assertTrue(parsed.keys.contains("organizer"),
                       "organizer key should be present even when null")
            assertTrue(parsed["organizer"] is NSNull,
                       "organizer should be JSON null when nil")
            // attendees must be present as empty array
            guard let attendees = parsed["attendees"] as? [Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_organizerNull_attendeesEmpty] attendees should be an array\n".utf8))
                return
            }
            assertEqual(attendees.count, 0, "attendees should be empty array")
        }

        // MARK: - CKEvent JSON: organizer object

        runTest("eventJSON_organizerObject_threeFields") {
            let organizer = ParticipantModel(
                name: "Alice Dupont",
                email: "alice@example.com",
                status: nil,
                role: nil,
                isCurrentUser: true
            )
            let event = CKEvent(
                id: "evt-002",
                title: "Organized event",
                start: "2026-05-15T10:00:00+02:00",
                end: "2026-05-15T11:00:00+02:00",
                calendar: "Work",
                calendarId: "cal-001",
                location: "",
                notes: "",
                isAllDay: false,
                url: "",
                organizer: organizer,
                attendees: []
            )
            let json = JSONFormatter.format(event)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_organizerObject_threeFields] Output should be valid JSON\n".utf8))
                return
            }
            guard let orgDict = parsed["organizer"] as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_organizerObject_threeFields] organizer should be object\n".utf8))
                return
            }
            assertEqual(orgDict["name"] as? String ?? "", "Alice Dupont")
            assertEqual(orgDict["email"] as? String ?? "", "alice@example.com")
            assertEqual(orgDict["isCurrentUser"] as? Bool ?? false, true)
            // status/role should NOT appear on organizer (per ADR-002 schema)
            assertTrue(orgDict["status"] == nil || orgDict["status"] is NSNull,
                       "organizer object should not expose status field")
            assertTrue(orgDict["role"] == nil || orgDict["role"] is NSNull,
                       "organizer object should not expose role field")
        }

        // MARK: - CKEvent JSON: 1 attendee with all 5 fields

        runTest("eventJSON_attendees_oneAttendee_fiveFields") {
            let attendee = ParticipantModel(
                name: "Bob Martin",
                email: "bob@example.com",
                status: "accepted",
                role: "required",
                isCurrentUser: false
            )
            let event = CKEvent(
                id: "evt-003",
                title: "Meeting",
                start: "2026-05-15T10:00:00+02:00",
                end: "2026-05-15T11:00:00+02:00",
                calendar: "Work",
                calendarId: "cal-001",
                location: "",
                notes: "",
                isAllDay: false,
                url: "",
                organizer: nil,
                attendees: [attendee]
            )
            let json = JSONFormatter.format(event)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let attendees = parsed["attendees"] as? [[String: Any]] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_attendees_oneAttendee_fiveFields] should produce attendees array of objects\n".utf8))
                return
            }
            assertEqual(attendees.count, 1)
            let a = attendees[0]
            assertEqual(a["name"] as? String ?? "", "Bob Martin")
            assertEqual(a["email"] as? String ?? "", "bob@example.com")
            assertEqual(a["status"] as? String ?? "", "accepted")
            assertEqual(a["role"] as? String ?? "", "required")
            assertEqual(a["isCurrentUser"] as? Bool ?? true, false)
        }

        // MARK: - CKEvent JSON: N attendees

        runTest("eventJSON_attendees_threeAttendees") {
            let attendees = [
                ParticipantModel(name: "A", email: "a@x.com", status: "accepted", role: "required", isCurrentUser: false),
                ParticipantModel(name: "B", email: "b@x.com", status: "declined", role: "optional", isCurrentUser: false),
                ParticipantModel(name: nil, email: "c@x.com", status: "pending", role: "chair", isCurrentUser: true)
            ]
            let event = CKEvent(
                id: "evt-004",
                title: "Group meeting",
                start: "2026-05-15T10:00:00+02:00",
                end: "2026-05-15T11:00:00+02:00",
                calendar: "Work",
                calendarId: "cal-001",
                location: "",
                notes: "",
                isAllDay: false,
                url: "",
                organizer: nil,
                attendees: attendees
            )
            let json = JSONFormatter.format(event)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let parsedAttendees = parsed["attendees"] as? [[String: Any]] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_attendees_threeAttendees] should produce 3 attendees array\n".utf8))
                return
            }
            assertEqual(parsedAttendees.count, 3)
            // Third attendee has nil name → should appear as JSON null
            let third = parsedAttendees[2]
            assertTrue(third["name"] == nil || third["name"] is NSNull,
                       "attendee with nil name should serialize as null")
            assertEqual(third["isCurrentUser"] as? Bool ?? false, true)
        }

        // MARK: - CKEvent JSON: historical fields preserved

        runTest("eventJSON_preservesHistoricalFields") {
            let event = CKEvent(
                id: "evt-005",
                title: "Réunion équipe",
                start: "2026-03-16T10:00:00+01:00",
                end: "2026-03-16T11:00:00+01:00",
                calendar: "Travail",
                calendarId: "cal-005",
                location: "Salle A",
                notes: "Agenda: roadmap",
                isAllDay: false,
                url: "https://meet.example.com/abc",
                organizer: nil,
                attendees: []
            )
            let json = JSONFormatter.format(event)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [eventJSON_preservesHistoricalFields] Output should be valid JSON\n".utf8))
                return
            }
            assertEqual(parsed["id"] as? String ?? "", "evt-005")
            assertEqual(parsed["title"] as? String ?? "", "Réunion équipe")
            assertEqual(parsed["start"] as? String ?? "", "2026-03-16T10:00:00+01:00")
            assertEqual(parsed["end"] as? String ?? "", "2026-03-16T11:00:00+01:00")
            assertEqual(parsed["calendar"] as? String ?? "", "Travail")
            assertEqual(parsed["calendarId"] as? String ?? "", "cal-005")
            assertEqual(parsed["location"] as? String ?? "", "Salle A")
            assertEqual(parsed["notes"] as? String ?? "", "Agenda: roadmap")
            assertEqual(parsed["isAllDay"] as? Bool ?? true, false)
            assertEqual(parsed["url"] as? String ?? "", "https://meet.example.com/abc")
        }

        // MARK: - CKSearchResult JSON: same fields (search command path)

        runTest("searchResultJSON_organizerAndAttendees") {
            let attendee = ParticipantModel(
                name: "Bob",
                email: "bob@example.com",
                status: "accepted",
                role: "required",
                isCurrentUser: false
            )
            let result = CKSearchResult(
                id: "evt-006",
                title: "Search hit",
                start: "2026-05-15T10:00:00+02:00",
                end: "2026-05-15T11:00:00+02:00",
                calendar: "Work",
                calendarId: "cal-001",
                location: "",
                notes: "",
                isAllDay: false,
                url: "",
                matchedOn: "title",
                organizer: nil,
                attendees: [attendee]
            )
            let json = JSONFormatter.format(result)
            guard let data = json.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [searchResultJSON_organizerAndAttendees] Output should be valid JSON\n".utf8))
                return
            }
            assertTrue(parsed.keys.contains("organizer"), "organizer key should be present on search result")
            assertTrue(parsed["organizer"] is NSNull, "organizer should be null")
            guard let attendees = parsed["attendees"] as? [[String: Any]] else {
                failCount += 1
                FileHandle.standardError.write(Data("FAIL [searchResultJSON_organizerAndAttendees] attendees should be array\n".utf8))
                return
            }
            assertEqual(attendees.count, 1)
            assertEqual(attendees[0]["email"] as? String ?? "", "bob@example.com")
            assertEqual(parsed["matchedOn"] as? String ?? "", "title")
        }

        reportResults()
    }
}
