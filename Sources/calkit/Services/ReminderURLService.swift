import Foundation

/// Sets the URL field visible in Reminders.app on a reminder.
///
/// The URL field displayed in Reminders.app (iOS 16+ / macOS Ventura+) is stored in CloudKit
/// as a `userActivity` and is NOT accessible through EventKit's `EKCalendarItem.url` property.
///
/// Strategy:
/// 1. Primary: call the `calkit-set-url` Shortcuts shortcut (if installed)
/// 2. Fallback: use `osascript` with JXA to open the reminder in Reminders.app and set URL
///    via GUI scripting (requires Accessibility permissions)
///
/// `EKCalendarItem.url` is still set by the caller via EventKit for backward compatibility.
enum ReminderURLService {

    static let shortcutName = "calkit-set-url"

    // MARK: - Public API

    /// Set the URL on a reminder visible in Reminders.app.
    /// Tries Shortcuts first, falls back to osascript.
    /// Fire-and-forget: does not block on failure.
    static func setReminderURL(title: String, url: String) {
        if isShortcutAvailable(shortcutName) {
            runViaShortcut(title: title, url: url)
        } else {
            runViaOsascript(title: title, url: url)
        }
    }

    // MARK: - Shortcuts path

    /// Check if a named shortcut is available.
    static func isShortcutAvailable(_ name: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["list"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return false }
            return output.components(separatedBy: "\n").contains(name)
        } catch {
            return false
        }
    }

    /// Run the calkit-set-url shortcut (same protocol as old ShortcutsService).
    private static func runViaShortcut(title: String, url: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", shortcutName, "--input-path", "-"]

        let inputPipe = Pipe()
        process.standardInput = inputPipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let input = ShortcutsService.buildInput(title: title, url: url)
            if let data = input.data(using: .utf8) {
                inputPipe.fileHandleForWriting.write(data)
            }
            inputPipe.fileHandleForWriting.closeFile()
            process.waitUntilExit()
        } catch {
            // Non-fatal: fall through silently
        }
    }

    // MARK: - osascript fallback

    /// Build the osascript arguments for a JXA script that opens the reminder
    /// in Reminders.app and sets the URL via GUI scripting.
    static func buildOsascriptArgs(title: String, url: String) -> [String] {
        // Escape title for JavaScript string literal (single quotes)
        let escapedTitle = title
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let escapedURL = url
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")

        // JXA script that:
        // 1. Opens the reminder by x-apple-reminder:// URL scheme (activates Reminders.app)
        // 2. Waits for the reminder to open
        // 3. Uses System Events to find the URL text field and set it
        //
        // Note: This approach requires Accessibility permissions for the calling process.
        // If permissions are not granted, it fails silently.
        let script = """
        function run() {
            var se = Application('System Events');
            var remApp = Application('Reminders');
            remApp.includeStandardAdditions = true;

            // Find the reminder ID
            var lists = remApp.lists();
            var targetId = null;
            for (var i = 0; i < lists.length; i++) {
                var rems = lists[i].reminders();
                for (var j = 0; j < rems.length; j++) {
                    if (rems[j].name() === '\(escapedTitle)') {
                        targetId = rems[j].id();
                        break;
                    }
                }
                if (targetId) break;
            }

            if (!targetId) return 'not found';

            // Open the reminder in Reminders.app
            remApp.activate();
            var app = Application.currentApplication();
            app.includeStandardAdditions = true;
            app.openLocation(targetId);

            // Wait for UI to settle
            delay(1.5);

            // Find and set the URL field via Accessibility
            var remProc = se.processes['Reminders'];
            var win = remProc.windows[0];

            // Look for a URL text field (the field appears when editing a reminder)
            var textFields = win.textFields();
            for (var k = 0; k < textFields.length; k++) {
                var tf = textFields[k];
                var desc = tf.description();
                if (desc && desc.toLowerCase().indexOf('url') >= 0) {
                    tf.value = '\(escapedURL)';
                    return 'ok';
                }
            }

            // If not found as top-level text field, search in groups/scroll areas
            return 'url field not found';
        }
        """

        return ["-l", "JavaScript", "-e", script]
    }

    /// Run osascript to set URL via GUI scripting.
    /// Fire-and-forget: does not block on failure.
    private static func runViaOsascript(title: String, url: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = buildOsascriptArgs(title: title, url: url)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            // Non-fatal: EventKit URL is still set
        }
    }
}
