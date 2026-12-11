import Foundation

struct CKEvent: Codable {
    let id: String
    let title: String
    let start: String       // ISO 8601 with timezone
    let end: String
    let calendar: String    // Calendar display name
    let calendarId: String
    let location: String
    let notes: String
    let isAllDay: Bool
    let url: String
    // ADR-002: organizer (object or null) and attendees (array, possibly empty).
    // Defaults preserve backward compatibility with existing call sites.
    let organizer: ParticipantModel?
    let attendees: [ParticipantModel]
    // Additive field: true if the event is a series or a detached occurrence.
    // update/delete refuse such events (occurrences not supported yet).
    let recurrent: Bool

    init(
        id: String,
        title: String,
        start: String,
        end: String,
        calendar: String,
        calendarId: String,
        location: String,
        notes: String,
        isAllDay: Bool,
        url: String,
        organizer: ParticipantModel? = nil,
        attendees: [ParticipantModel] = [],
        recurrent: Bool = false
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.calendar = calendar
        self.calendarId = calendarId
        self.location = location
        self.notes = notes
        self.isAllDay = isAllDay
        self.url = url
        self.organizer = organizer
        self.attendees = attendees
        self.recurrent = recurrent
    }

    enum CodingKeys: String, CodingKey {
        case id, title, start, end, calendar, calendarId,
             location, notes, isAllDay, url, organizer, attendees, recurrent
    }

    /// Custom encoder ensures `organizer` is emitted as JSON `null` when nil
    /// (instead of being omitted by default Codable synthesis). The ADR-002
    /// schema contracts on the key being present in every event payload.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
        try container.encode(calendar, forKey: .calendar)
        try container.encode(calendarId, forKey: .calendarId)
        try container.encode(location, forKey: .location)
        try container.encode(notes, forKey: .notes)
        try container.encode(isAllDay, forKey: .isAllDay)
        try container.encode(url, forKey: .url)
        try container.encode(organizer, forKey: .organizer)       // emits null when nil
        try container.encode(attendees, forKey: .attendees)
        try container.encode(recurrent, forKey: .recurrent)
    }
}

struct CKSearchResult: Codable {
    let id: String
    let title: String
    let start: String
    let end: String
    let calendar: String
    let calendarId: String
    let location: String
    let notes: String
    let isAllDay: Bool
    let url: String
    let matchedOn: String
    // ADR-002: mirror the event-level fields on search results, since the search
    // command shares the same JSON shape for events plus the `matchedOn` indicator.
    let organizer: ParticipantModel?
    let attendees: [ParticipantModel]
    // Additive field: true if the event is a series or a detached occurrence.
    // update/delete refuse such events (occurrences not supported yet).
    let recurrent: Bool

    init(
        id: String,
        title: String,
        start: String,
        end: String,
        calendar: String,
        calendarId: String,
        location: String,
        notes: String,
        isAllDay: Bool,
        url: String,
        matchedOn: String,
        organizer: ParticipantModel? = nil,
        attendees: [ParticipantModel] = [],
        recurrent: Bool = false
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.calendar = calendar
        self.calendarId = calendarId
        self.location = location
        self.notes = notes
        self.isAllDay = isAllDay
        self.url = url
        self.matchedOn = matchedOn
        self.organizer = organizer
        self.attendees = attendees
        self.recurrent = recurrent
    }

    enum CodingKeys: String, CodingKey {
        case id, title, start, end, calendar, calendarId,
             location, notes, isAllDay, url, matchedOn, organizer, attendees, recurrent
    }

    /// Custom encoder forces explicit JSON null for nil `organizer`, matching
    /// the ADR-002 schema. Same rationale as CKEvent.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
        try container.encode(calendar, forKey: .calendar)
        try container.encode(calendarId, forKey: .calendarId)
        try container.encode(location, forKey: .location)
        try container.encode(notes, forKey: .notes)
        try container.encode(isAllDay, forKey: .isAllDay)
        try container.encode(url, forKey: .url)
        try container.encode(matchedOn, forKey: .matchedOn)
        try container.encode(organizer, forKey: .organizer)
        try container.encode(attendees, forKey: .attendees)
        try container.encode(recurrent, forKey: .recurrent)
    }
}

struct CKDeleteResult: Codable {
    let id: String
    let title: String
    let span: String
    let deleted: Bool
}
