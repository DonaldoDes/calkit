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

echo ""
echo "=== All binary Info.plist tests passed ==="
