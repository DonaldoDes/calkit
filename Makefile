BINARY = calkit
ENTITLEMENTS = Sources/calkit/calkit.entitlements
SOURCES = $(shell find Sources -name '*.swift')
TEST_FW = Tests/unit/TestFramework.swift

# App bundle packaging (BUG-002): LaunchServices does not recognize a bare
# swiftc executable -- even one with a Mach-O-embedded Info.plist -- as a
# registered app identity, which the strict kTCCServiceCalendar path
# (requestFullAccessToEvents, macOS 14+) requires. See constitution.md
# Build section ("App bundle & LaunchServices registration") for the full
# rationale and the 4 prior insufficient attempts.
APP_INSTALL_DIR ?= /Applications
APP_BUNDLE = $(APP_INSTALL_DIR)/$(BINARY).app
APP_CONTENTS = $(APP_BUNDLE)/Contents
APP_MACOS = $(APP_CONTENTS)/MacOS
APP_BINARY = $(APP_MACOS)/$(BINARY)
CLI_SYMLINK = $(HOME)/.local/bin/$(BINARY)
LSREGISTER = /System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister

.PHONY: build clean install sign bundle register test test-unit test-smoke test-integration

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

# Assembles calkit.app/Contents/{Info.plist,MacOS/calkit} from the bare
# swiftc binary. A real bundle structure -- not just an embedded Info.plist
# section -- is what LaunchServices actually needs to recognize calkit as
# an app identity (BUG-002). The embedded __TEXT,__info_plist section from
# `build` is kept too (harmless, and covers callers that inspect the raw
# binary directly), but it is NOT what makes LaunchServices registration
# work -- that's `Contents/Info.plist` on disk inside the bundle.
bundle: build
	mkdir -p "$(APP_MACOS)"
	cp Sources/calkit/Info.plist "$(APP_CONTENTS)/Info.plist"
	cp $(BINARY) "$(APP_BINARY)"

# Signs the *bundle* (not the bare ./calkit binary) in place with a stable
# (non-adhoc) code signing identity. Resolved via
# scripts/setup-codesign-cert.sh (Apple Development identity if present,
# else a local self-signed "calkit-codesign" cert). Adhoc/unstable
# signatures let macOS mis-attribute TCC (Calendar/Reminders) grants to the
# parent process instead of calkit -- see constitution.md Build section.
# --deep signs the bundle and its embedded binary in one pass.
sign: bundle $(ENTITLEMENTS)
	@IDENTITY=$$(scripts/setup-codesign-cert.sh) || exit 1; \
	echo "Signing $(APP_BUNDLE) with identity: $$IDENTITY"; \
	codesign -s "$$IDENTITY" --force --options runtime --entitlements "$(ENTITLEMENTS)" --deep "$(APP_BUNDLE)"

# Forces LaunchServices to index calkit.app immediately (rather than
# waiting for its periodic background scan). This is the step that makes
# `tccutil reset Calendar app.sowell.calkit` and the strict
# kTCCServiceCalendar path recognize app.sowell.calkit at all -- see
# constitution.md Build section.
register: sign
	"$(LSREGISTER)" -f "$(APP_BUNDLE)"

# Builds, signs, registers with LaunchServices, and (re)points the CLI
# symlink at the binary inside the bundle -- `calkit <command>` keeps
# working exactly as before, argv[0] included.
install: register
	mkdir -p "$(dir $(CLI_SYMLINK))"
	ln -sf "$(APP_BINARY)" "$(CLI_SYMLINK)"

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
		Tests/unit/EventStoreDouble.swift \
		Tests/unit/UpdateCommandTests.swift \
		-o ./calkit-update-tests && ./calkit-update-tests
	swiftc \
		-framework EventKit \
		-framework Foundation \
		Sources/calkit/Models/*.swift \
		Sources/calkit/Output/*.swift \
		Sources/calkit/Services/*.swift \
		$(TEST_FW) \
		Tests/unit/EventStoreDouble.swift \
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

test-integration: register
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
	CALKIT_CODESIGN_CHECK_PATH="$(APP_BINARY)" bash Tests/integration/binary_codesign.sh
	CALKIT_APP_BUNDLE_CHECK_PATH="$(APP_BUNDLE)" bash Tests/integration/launchservices_registration.sh

test: test-unit test-smoke test-integration
