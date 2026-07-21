#!/bin/bash
# Integration test — binary embeds an Info.plist with TCC usage-description keys
# (fix/calendar-tcc-info-plist)
#
# Root cause: swiftc-built executables (no app bundle) do not embed an
# Info.plist by default. Without NSCalendarsUsageDescription /
# NSRemindersUsageDescription declared in a linked __TEXT,__info_plist
# section, macOS TCC silently refuses EKEventStore.requestFullAccessToEvents
# (returns granted:false, no popup, authorizationStatus stays .notDetermined).
#
# This test asserts the built binary has that section, and that it contains
# both required usage-description keys.

set -e

BINARY="./calkit"

echo "=== Integration Test: binary Info.plist (TCC) ==="

# Test 1: binary exists
[ -f "$BINARY" ] && echo "✓ Binary exists" || { echo "✗ Binary not found"; exit 1; }

# Test 2: __TEXT,__info_plist section is present and non-empty
SECTION_OUTPUT=$(otool -s __TEXT __info_plist "$BINARY" 2>/dev/null)
SECTION_BODY=$(echo "$SECTION_OUTPUT" | tail -n +3)
if [ -z "$SECTION_BODY" ]; then
  echo "✗ __TEXT,__info_plist section missing or empty"; exit 1
else
  echo "✓ __TEXT,__info_plist section present"
fi

# Test 3: binary contains NSCalendarsUsageDescription (embedded Info.plist strings
# land contiguously in the raw file even though otool's hex dump groups bytes
# in a swapped word order for display — `strings` reads the raw file bytes).
if strings "$BINARY" | grep -q "NSCalendarsUsageDescription"; then
  echo "✓ NSCalendarsUsageDescription present in embedded Info.plist"
else
  echo "✗ NSCalendarsUsageDescription missing from embedded Info.plist"; exit 1
fi

# Test 4: binary contains NSRemindersUsageDescription
if strings "$BINARY" | grep -q "NSRemindersUsageDescription"; then
  echo "✓ NSRemindersUsageDescription present in embedded Info.plist"
else
  echo "✗ NSRemindersUsageDescription missing from embedded Info.plist"; exit 1
fi

# Test 5: binary contains NSCalendarsFullAccessUsageDescription
# (fix/calendar-tcc-real-signing)
# Root cause: macOS 14+ checks this key -- not the legacy
# NSCalendarsUsageDescription -- when the caller uses
# requestFullAccessToEvents(). Without it, the Calendar request never
# reaches tccd (synchronous refusal in-process, no popup, no TCC log entry).
if strings "$BINARY" | grep -q "NSCalendarsFullAccessUsageDescription"; then
  echo "✓ NSCalendarsFullAccessUsageDescription present in embedded Info.plist"
else
  echo "✗ NSCalendarsFullAccessUsageDescription missing from embedded Info.plist"; exit 1
fi

# Test 6: binary contains NSRemindersFullAccessUsageDescription
if strings "$BINARY" | grep -q "NSRemindersFullAccessUsageDescription"; then
  echo "✓ NSRemindersFullAccessUsageDescription present in embedded Info.plist"
else
  echo "✗ NSRemindersFullAccessUsageDescription missing from embedded Info.plist"; exit 1
fi

# Test 7: binary contains NSCalendarsWriteOnlyAccessUsageDescription
# (fix/calendar-writeonly-key)
# Root cause candidate: macOS 14+/iOS 17+ added a third Calendar usage key,
# NSCalendarsWriteOnlyAccessUsageDescription, alongside the legacy and
# full-access keys. A developer-forum report of the exact same symptom here
# (requestFullAccessToEvents failing silently, no tccd contact) was resolved
# by adding this key. Added for parity even though `calkit` only requests
# full access, not write-only.
if strings "$BINARY" | grep -q "NSCalendarsWriteOnlyAccessUsageDescription"; then
  echo "✓ NSCalendarsWriteOnlyAccessUsageDescription present in embedded Info.plist"
else
  echo "✗ NSCalendarsWriteOnlyAccessUsageDescription missing from embedded Info.plist"; exit 1
fi

# Test 8: binary contains NSRemindersWriteOnlyAccessUsageDescription
# (added for consistency across both domains; Reminders already works
# without it but keeping the three-key set symmetric costs nothing)
if strings "$BINARY" | grep -q "NSRemindersWriteOnlyAccessUsageDescription"; then
  echo "✓ NSRemindersWriteOnlyAccessUsageDescription present in embedded Info.plist"
else
  echo "✗ NSRemindersWriteOnlyAccessUsageDescription missing from embedded Info.plist"; exit 1
fi

echo ""
echo "=== All binary Info.plist tests passed ==="
