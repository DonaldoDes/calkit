import Foundation

@main
struct ReminderURLServiceTestRunner {
    static func main() {

        // --- buildOsascriptArgs tests ---

        runTest("buildOsascriptArgs: returns correct osascript arguments") {
            let args = ReminderURLService.buildOsascriptArgs(title: "My Reminder", url: "https://example.com")
            assertEqual(args[0], "-l")
            assertEqual(args[1], "JavaScript")
            assertTrue(args[2] == "-e")
            // The script should be a non-empty string
            assertTrue(!args[3].isEmpty, "script should not be empty")
        }

        runTest("buildOsascriptArgs: script contains the title") {
            let args = ReminderURLService.buildOsascriptArgs(title: "Test Title", url: "https://example.com")
            let script = args[3]
            assertTrue(script.contains("Test Title"), "script should contain the title")
        }

        runTest("buildOsascriptArgs: script contains the url") {
            let args = ReminderURLService.buildOsascriptArgs(title: "Test", url: "https://my-url.example.com/path")
            let script = args[3]
            assertTrue(script.contains("https://my-url.example.com/path"), "script should contain the url")
        }

        runTest("buildOsascriptArgs: escapes double quotes in title") {
            let args = ReminderURLService.buildOsascriptArgs(title: "Title with \"quotes\"", url: "https://example.com")
            let script = args[3]
            // The title in the script must have escaped quotes to avoid breaking JS syntax
            assertFalse(script.contains("\"quotes\""), "raw double quotes should be escaped")
        }

        runTest("buildOsascriptArgs: handles special characters in title") {
            let args = ReminderURLService.buildOsascriptArgs(title: "Réunion d'équipe — 10h", url: "https://meet.com")
            let script = args[3]
            assertTrue(script.contains("quipe"), "script should handle accented chars")
        }

        // --- isShortcutAvailable tests ---

        runTest("isShortcutAvailable: returns false for non-existent shortcut") {
            let available = ReminderURLService.isShortcutAvailable("non-existent-shortcut-xyz-12345")
            assertFalse(available)
        }

        // --- ShortcutsService.buildInput backward compat ---

        runTest("ShortcutsService.buildInput still works") {
            let input = ShortcutsService.buildInput(title: "Test", url: "https://example.com")
            assertEqual(input, "Test|||https://example.com")
        }

        reportResults()
    }
}
