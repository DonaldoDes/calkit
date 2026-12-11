import EventKit
import Foundation

// Test double for update/delete: never touches the real calendar database.
// Counts every call so tests can prove what was (not) reached.

/// EKEvent whose `isDetached` is forced, to model a detached occurrence
/// (EventKit only produces one from a real database). Never instantiated
/// directly: see EventFixtures.detached.
final class DetachedEventDouble: EKEvent {
    override var isDetached: Bool { return true }
}

/// EKEvent that reports attendees (EventKit cannot attach real participants
/// to an unsaved event). See EventFixtures.withAttendees.
final class AttendeesEventDouble: EKEvent {
    override var hasAttendees: Bool { return true }
}

final class EventStoreDouble: EventWriteStore {
    var event: EKEvent?
    var saveError: Error?
    var findCalls = 0
    var saveCalls = 0
    var removeCalls = 0
    var lastRemoveSpan: EKSpan?

    init(event: EKEvent?) { self.event = event }

    func findEvent(id: String) -> EKEvent? {
        findCalls += 1
        return event
    }

    func save(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        saveCalls += 1
        if let e = saveError { throw e }
    }

    func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        removeCalls += 1
        lastRemoveSpan = span
    }
}

/// Counts access requests and store look-ups made by EventWriteFlow.
final class FlowProbe {
    let store: EventStoreDouble
    var accessGranted = true
    var accessCalls = 0
    var storeCalls = 0

    init(event: EKEvent?) { store = EventStoreDouble(event: event) }

    func requestAccess() -> Bool { accessCalls += 1; return accessGranted }
    func storeFactory() -> EventWriteStore { storeCalls += 1; return store }
}

/// In-memory, never saved events built on a store that is never asked for access.
enum EventFixtures {
    static let ekStore = EKEventStore()

    private static func dated(_ e: EKEvent, _ title: String) -> EKEvent {
        e.title = title
        e.startDate = Date(timeIntervalSince1970: 1_790_000_000)
        e.endDate = Date(timeIntervalSince1970: 1_790_003_600)
        return e
    }

    static func isolated(title: String = "Isolé") -> EKEvent {
        return dated(EKEvent(eventStore: ekStore), title)
    }

    static func series(title: String = "Série") -> EKEvent {
        let e = dated(EKEvent(eventStore: ekStore), title)
        e.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil))
        return e
    }

    static func withAttendees(title: String = "Avec invités") -> EKEvent {
        let e = EKEvent(eventStore: ekStore)
        object_setClass(e, AttendeesEventDouble.self)
        return dated(e, title)
    }

    static func detached(title: String = "Occurrence") -> EKEvent {
        // EKEvent must come from eventWithEventStore:; its class is then swapped
        // to the subclass (no extra storage) so `isDetached` reports true.
        let e = EKEvent(eventStore: ekStore)
        object_setClass(e, DetachedEventDouble.self)
        return dated(e, title)
    }
}

func outcomeCode<T>(_ o: EventWriteOutcome<T>) -> Int32 {
    switch o {
    case .ok: return 0
    case .failed(let code, _): return code
    }
}

func outcomeMessage<T>(_ o: EventWriteOutcome<T>) -> String {
    switch o {
    case .ok: return ""
    case .failed(_, let message): return message
    }
}
