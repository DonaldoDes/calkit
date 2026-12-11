import EventKit
import Foundation

/// Result of an `events update` / `events delete` run, before printing.
/// `failed` carries the CLI exit code (constitution §5.3) and the stderr message.
enum EventWriteOutcome<T> {
    case ok(T, useJSON: Bool)
    case failed(code: Int32, message: String)
}

/// Order of operations for `events update` and `events delete`, kept free of
/// printing and `exit` so it can be unit-tested with a store double:
/// 1. parse (unknown option -> code 1, before any access request or EventKit call);
/// 2. request calendar access (code 2 if refused);
/// 3. look up by `calendarItemIdentifier` (code 3 if not found);
/// 4. with `--isolated-only`, refuse a series or detached occurrence (code 5)
///    before any save or remove; with `--personal-only` (update only), refuse an
///    event with attendees or a foreign organizer (code 5) before any save;
/// 5. save / remove (code 4 on store error).
/// `store` is a closure so that no EventKit store is touched before step 3.
enum EventWriteFlow {
    static let accessDeniedMessage =
        "accès au calendrier refusé. Autorisez calkit dans Réglages Système > Confidentialité > Calendriers."

    static func update(args: [String],
                       requestAccess: () -> Bool,
                       store: () -> EventWriteStore) -> EventWriteOutcome<CKEvent> {
        let parsed: UpdateEventArgs
        switch UpdateEventArgs.parse(args) {
        case .success(let p): parsed = p
        case .failure(let err): return .failed(code: 1, message: err.message)
        }

        guard requestAccess() else {
            return .failed(code: 2, message: accessDeniedMessage)
        }

        let startDate = parsed.startStr.flatMap { EventDateParser.parseDate($0) }
        let endDate = parsed.endStr.flatMap { EventDateParser.parseDate($0) }

        do {
            let event = try EventKitService.updateEvent(
                in: store(), id: parsed.id, title: parsed.title,
                start: startDate, end: endDate,
                location: parsed.location, notes: parsed.notes,
                isolatedOnly: parsed.isolatedOnly, personalOnly: parsed.personalOnly)
            return .ok(event, useJSON: parsed.useJSON)
        } catch let error as UpdateEventError {
            switch error {
            case .notFound(let id):
                return .failed(code: error.exitCode, message: "événement '\(id)' introuvable.")
            case .recurringUnsupported(let id):
                return .failed(code: error.exitCode, message: RecurrenceGuard.unsupportedMessage(id: id))
            case .notPersonal(let id):
                return .failed(code: error.exitCode, message: ParticipantGuard.notPersonalMessage(id: id))
            }
        } catch {
            return .failed(code: 4, message: "échec de la mise à jour : \(error.localizedDescription)")
        }
    }

    static func delete(args: [String],
                       requestAccess: () -> Bool,
                       store: () -> EventWriteStore)
        -> EventWriteOutcome<(id: String, title: String, span: String)> {
        let parsed: DeleteEventArgs
        switch DeleteEventArgs.parse(args) {
        case .success(let p): parsed = p
        case .failure(let err): return .failed(code: 1, message: err.message)
        }

        guard requestAccess() else {
            return .failed(code: 2, message: accessDeniedMessage)
        }

        let ekSpan: EKSpan = parsed.span == "futureEvents" ? .futureEvents : .thisEvent

        do {
            let result = try EventKitService.deleteEvent(
                in: store(), id: parsed.id, span: ekSpan, isolatedOnly: parsed.isolatedOnly)
            return .ok((id: parsed.id, title: result.title, span: result.span), useJSON: parsed.useJSON)
        } catch let error as DeleteEventError {
            switch error {
            case .notFound(let id):
                return .failed(code: error.exitCode, message: "événement '\(id)' introuvable.")
            case .recurringUnsupported(let id):
                return .failed(code: error.exitCode, message: RecurrenceGuard.unsupportedMessage(id: id))
            }
        } catch {
            return .failed(code: 4, message: "échec de la suppression : \(error.localizedDescription)")
        }
    }
}
