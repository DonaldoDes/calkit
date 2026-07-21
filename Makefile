BINARY = calkit
SOURCES = $(shell find Sources -name '*.swift')
INSTALL_PATH = /usr/local/bin/$(BINARY)
TEST_FW = Tests/unit/TestFramework.swift

.PHONY: build clean install sign test test-unit test-smoke test-integration

build: $(SOURCES) Sources/calkit/Info.plist
	swiftc -o $(BINARY) \
		Sources/calkit/main.swift \
		Sources/calkit/CLI/*.swift \
		Sources/calkit/Commands/*.swift \
		Sources/calkit/Services/*.swift \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		-framework EventKit \
		-framework Foundation \
		-O \
		-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker Sources/calkit/Info.plist

clean:
	rm -f $(BINARY) calkit-tests calkit-search-tests calkit-create-tests calkit-update-tests calkit-delete-tests calkit-reminder-formatter-tests calkit-create-reminder-tests calkit-reminder-cmd-tests calkit-alarm-recurrence-tests calkit-create-list-tests calkit-source-selection-tests calkit-seturl-tests calkit-reminder-url-tests calkit-participant-tests

# Signs $(BINARY) in place with a stable (non-adhoc) code signing identity.
# Resolved via scripts/setup-codesign-cert.sh (Apple Development identity if
# present, else a local self-signed "calkit-codesign" cert). Adhoc/unstable
# signatures let macOS mis-attribute TCC (Calendar/Reminders) grants to the
# parent process instead of calkit -- see constitution.md Build section.
sign: build
	@IDENTITY=$$(scripts/setup-codesign-cert.sh) || exit 1; \
	echo "Signing $(BINARY) with identity: $$IDENTITY"; \
	codesign -s "$$IDENTITY" --force --options runtime $(BINARY) || \
	codesign -s "$$IDENTITY" --force $(BINARY)

install: sign
	cp $(BINARY) $(INSTALL_PATH)

XCODE_PATH = $(shell xcode-select -p)
PLATFORM_PATH = $(XCODE_PATH)/Platforms/MacOSX.platform/Developer
XCTEST_FW = $(PLATFORM_PATH)/Library/Frameworks
XCTEST_RPATH = $(PLATFORM_PATH)/Library/Frameworks

test-unit:
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/FormatterTests.swift \
		-o ./calkit-tests && ./calkit-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/SearchFormatterTests.swift \
		-o ./calkit-search-tests && ./calkit-search-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/CreateCommandTests.swift \
		-o ./calkit-create-tests && ./calkit-create-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/UpdateCommandTests.swift \
		-o ./calkit-update-tests && ./calkit-update-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/DeleteCommandTests.swift \
		-o ./calkit-delete-tests && ./calkit-delete-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/ReminderFormatterTests.swift \
		-o ./calkit-reminder-formatter-tests && ./calkit-reminder-formatter-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/CreateReminderCommandTests.swift \
		-o ./calkit-create-reminder-tests && ./calkit-create-reminder-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/ReminderCommandTests.swift \
		-o ./calkit-reminder-cmd-tests && ./calkit-reminder-cmd-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/ReminderAlarmRecurrenceTests.swift \
		-o ./calkit-alarm-recurrence-tests && ./calkit-alarm-recurrence-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/CreateReminderListTests.swift \
		-o ./calkit-create-list-tests && ./calkit-create-list-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/ReminderSourceSelectionTests.swift \
		-o ./calkit-source-selection-tests && ./calkit-source-selection-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/SetURLCommandTests.swift \
		-o ./calkit-seturl-tests && ./calkit-seturl-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/ReminderURLServiceTests.swift \
		-o ./calkit-reminder-url-tests && ./calkit-reminder-url-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/ParticipantTests.swift \
		-o ./calkit-participant-tests && ./calkit-participant-tests

test-smoke: build
	bash Tests/smoke.sh

test-integration: sign
	bash Tests/integration/calendars_list.sh
	bash Tests/integration/events_today.sh
	bash Tests/integration/events_search.sh
	bash Tests/integration/events_create.sh
	bash Tests/integration/events_update.sh
	bash Tests/integration/events_delete.sh
	bash Tests/integration/reminders_lists.sh
	bash Tests/integration/reminders_list.sh
	bash Tests/integration/reminders_crud.sh
	bash Tests/integration/binary_info_plist.sh
	bash Tests/integration/binary_codesign.sh

test: test-unit test-smoke test-integration
