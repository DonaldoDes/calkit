#!/bin/bash
# Integration test — calkit.app is a real LaunchServices-registered bundle
# (fix/calendar-app-bundle, BUG-002)
#
# Root cause: a bare swiftc executable with a Mach-O-embedded Info.plist
# (`-sectcreate __TEXT __info_plist`) is NOT recognized by LaunchServices as
# an application identity, even though the CFBundleIdentifier is readable in
# the binary itself. Proof: `tccutil reset Calendar app.sowell.calkit` fails
# with "No such bundle identifier" -- LaunchServices has no registration for
# it. kTCCServiceCalendar's strict path (`requestFullAccessToEvents`,
# macOS 14+) silently refuses (`granted:false`, no popup, no tccd contact)
# for an identity LaunchServices doesn't know about, while the more tolerant
# Reminders path keeps working regardless.
#
# The fix packages calkit as a real `calkit.app` bundle
# (Contents/Info.plist + Contents/MacOS/calkit), registered explicitly via
# `lsregister -f`. This test asserts that registration actually took effect.
#
# Prerequisite: `make register` (or `make install`) must have run at least
# once on this machine before this test -- it is not self-bootstrapping,
# same as `test-integration`'s existing dependency on `sign`.

set -e

APP_BUNDLE="${CALKIT_APP_BUNDLE_CHECK_PATH:-/Applications/calkit.app}"
BUNDLE_ID="app.sowell.calkit"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

echo "=== Integration Test: LaunchServices registration ==="

# Test 1: the app bundle exists on disk with the expected structure
[ -d "$APP_BUNDLE" ] && echo "✓ $APP_BUNDLE exists" || {
  echo "✗ $APP_BUNDLE not found -- run 'make install' first"; exit 1
}
[ -f "$APP_BUNDLE/Contents/Info.plist" ] && echo "✓ Contents/Info.plist present" || {
  echo "✗ Contents/Info.plist missing"; exit 1
}
[ -x "$APP_BUNDLE/Contents/MacOS/calkit" ] && echo "✓ Contents/MacOS/calkit present and executable" || {
  echo "✗ Contents/MacOS/calkit missing or not executable"; exit 1
}

# Test 2: the bundle's Info.plist declares the expected CFBundleIdentifier
PLIST_BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || true)
if [ "$PLIST_BUNDLE_ID" = "$BUNDLE_ID" ]; then
  echo "✓ Contents/Info.plist declares CFBundleIdentifier=$BUNDLE_ID"
else
  echo "✗ Contents/Info.plist CFBundleIdentifier mismatch (got '$PLIST_BUNDLE_ID', expected '$BUNDLE_ID')"; exit 1
fi

# Test 3: LaunchServices actually has this bundle identifier registered.
# `lsregister -dump` lists every app LaunchServices knows about; grepping
# for the bundle id is the deterministic way to confirm registration took
# (as opposed to just trusting that `lsregister -f` exited 0).
if "$LSREGISTER" -dump 2>/dev/null | grep -q "$BUNDLE_ID"; then
  echo "✓ LaunchServices has $BUNDLE_ID registered (lsregister -dump)"
else
  echo "✗ LaunchServices does NOT list $BUNDLE_ID -- registration did not take"
  exit 1
fi

# Test 4: mdfind corroborates via Spotlight metadata (independent check)
MDFIND_HIT=$(mdfind "kMDItemCFBundleIdentifier == '$BUNDLE_ID'" 2>/dev/null || true)
if [ -n "$MDFIND_HIT" ]; then
  echo "✓ mdfind confirms $BUNDLE_ID resolves to: $MDFIND_HIT"
else
  echo "⚠ mdfind found no match (Spotlight indexing can lag lsregister; not a hard failure)"
fi

echo ""
echo "=== All LaunchServices registration tests passed ==="
