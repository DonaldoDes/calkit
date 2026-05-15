import EventKit
import Foundation

/// JSON representation of an event participant (organizer or attendee).
///
/// Serialized fields:
/// - `name` / `email` may be nil (EventKit doesn't always provide them) and are
///   serialized as explicit JSON `null` to match the ADR-002 schema.
/// - `status` / `role` are nil for organizer (per ADR-002 schema) and serialized
///   as JSON `null`; lowercase strings for attendees.
/// - `isCurrentUser` mirrors EKParticipant.isCurrentUser.
///
/// Source: ADR-002 (Expose attendees and organizer in events JSON).
struct ParticipantModel: Codable, Equatable {
    let name: String?
    let email: String?
    let status: String?
    let role: String?
    let isCurrentUser: Bool

    enum CodingKeys: String, CodingKey {
        case name, email, status, role, isCurrentUser
    }

    /// Custom encoder forces explicit JSON null for nil optionals.
    /// Default Codable synthesis would drop them, which conflicts with the ADR-002
    /// schema that contracts on the presence of every key.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)        // emits null when nil
        try container.encode(email, forKey: .email)
        try container.encode(status, forKey: .status)
        try container.encode(role, forKey: .role)
        try container.encode(isCurrentUser, forKey: .isCurrentUser)
    }

    /// Map EKParticipantStatus to its JSON string per ADR-002.
    ///
    /// All cases are exhaustive at the time of writing (EventKit defines 8 statuses).
    /// Unknown future cases fall back to "unknown" to preserve a stable contract.
    static func mapStatus(_ status: EKParticipantStatus) -> String {
        switch status {
        case .unknown:    return "unknown"
        case .pending:    return "pending"
        case .accepted:   return "accepted"
        case .declined:   return "declined"
        case .tentative:  return "tentative"
        case .delegated:  return "delegated"
        case .completed:  return "completed"
        case .inProcess:  return "in-process"
        @unknown default: return "unknown"
        }
    }

    /// Map EKParticipantRole to its JSON string per ADR-002.
    ///
    /// All cases are exhaustive at the time of writing (EventKit defines 5 roles).
    /// Unknown future cases fall back to "unknown" to preserve a stable contract.
    static func mapRole(_ role: EKParticipantRole) -> String {
        switch role {
        case .unknown:         return "unknown"
        case .required:        return "required"
        case .optional:        return "optional"
        case .chair:           return "chair"
        case .nonParticipant:  return "non-participant"
        @unknown default:      return "unknown"
        }
    }

    /// Extract the email address from an EKParticipant URL by stripping the `mailto:` prefix.
    ///
    /// - Returns: the email string if the URL has a `mailto` scheme, otherwise nil.
    ///   Nil URL returns nil. Non-mailto URLs (e.g. `https://...`) return nil to keep
    ///   the contract simple — the JSON consumer relies on `email` being either a
    ///   bare RFC-5321 address or null.
    static func extractEmail(from url: URL?) -> String? {
        guard let url = url else { return nil }
        // URL normalizes the scheme to lowercase, so this comparison is case-insensitive
        // for the original input.
        guard url.scheme?.lowercased() == "mailto" else { return nil }
        let s = url.absoluteString
        let prefix = "mailto:"
        if s.lowercased().hasPrefix(prefix) {
            return String(s.dropFirst(prefix.count))
        }
        return nil
    }

    /// Build a ParticipantModel from an EKParticipant, treating it as the meeting organizer.
    /// The organizer schema (per ADR-002) does not include status or role.
    static func organizer(from participant: EKParticipant) -> ParticipantModel {
        return ParticipantModel(
            name: participant.name,
            email: extractEmail(from: participant.url),
            status: nil,
            role: nil,
            isCurrentUser: participant.isCurrentUser
        )
    }

    /// Build a ParticipantModel from an EKParticipant, treating it as a meeting attendee.
    /// The attendee schema (per ADR-002) includes status and role as lowercase strings.
    static func attendee(from participant: EKParticipant) -> ParticipantModel {
        return ParticipantModel(
            name: participant.name,
            email: extractEmail(from: participant.url),
            status: mapStatus(participant.participantStatus),
            role: mapRole(participant.participantRole),
            isCurrentUser: participant.isCurrentUser
        )
    }
}
