import Foundation

/// Parsed arguments for the `events delete` command.
struct DeleteEventArgs {
    let id: String
    let span: String  // "thisEvent" or "futureEvents"
    let useJSON: Bool
    /// `--isolated-only`: refuse a series or a detached occurrence (code 5)
    /// before any removal. Absent: behaviour unchanged.
    let isolatedOnly: Bool

    /// Valid span values.
    private static let validSpans: Set<String> = ["thisEvent", "futureEvents"]

    /// Parse raw CLI arguments into DeleteEventArgs.
    /// Returns .failure with an error message if required args are missing or invalid.
    static func parse(_ args: [String]) -> Result<DeleteEventArgs, ParseError> {
        var positional: [String] = []
        var options: [String: String] = [:]
        var flags: Set<String> = []
        let knownFlags: Set<String> = ["--json", "--isolated-only"]
        let valuedOptions: Set<String> = ["--span"]

        var i = 0
        while i < args.count {
            let arg = args[i]
            if valuedOptions.contains(arg) {
                guard i + 1 < args.count else {
                    return .failure(ParseError(message: "option '\(arg)' necessite une valeur."))
                }
                guard !knownFlags.contains(args[i + 1]) && !valuedOptions.contains(args[i + 1]) else {
                    return .failure(ParseError(message: "option '\(arg)' nécessite une valeur, pas une autre option."))
                }
                options[arg] = args[i + 1]
                i += 2
            } else if knownFlags.contains(arg) {
                flags.insert(arg)
                i += 1
            } else if arg.hasPrefix("-") {
                // Unknown option (typo, unsupported `--option=value`, `--dry-run`...):
                // refused, never silently ignored.
                return .failure(ParseError(message: "option inconnue : '\(arg)'. Options valables : --span, --isolated-only, --json"))
            } else {
                positional.append(arg)
                i += 1
            }
        }

        guard positional.count == 1 else {
            return .failure(ParseError(message: "un seul identifiant d'événement est attendu."))
        }

        // ID is the first positional argument
        guard let id = positional.first, !id.isEmpty else {
            return .failure(ParseError(message: "identifiant manquant. Usage : calkit events delete <id> [--span thisEvent|futureEvents] [--json]"))
        }

        // Span validation
        let span = options["--span"] ?? "thisEvent"
        guard validSpans.contains(span) else {
            return .failure(ParseError(message: "valeur --span invalide : '\(span)'. Valeurs autorisees : thisEvent, futureEvents"))
        }

        return .success(DeleteEventArgs(id: id, span: span, useJSON: flags.contains("--json"),
                                        isolatedOnly: flags.contains("--isolated-only")))
    }
}
