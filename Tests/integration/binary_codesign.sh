#!/bin/bash
# Integration test — installed binary carries a real (non-adhoc) code
# signature (fix/calendar-tcc-real-signing)
#
# Root cause: calkit was signed adhoc (`codesign -s -` / linker-signed
# default), which has no stable Team Identifier. Without a stable code
# identity, macOS can attribute TCC responsibility to the parent process
# (e.g. the terminal) instead of to calkit itself, making calkit's own
# Info.plist usage-description keys irrelevant to the TCC prompt.
#
# This test asserts the freshly built binary (signed via `make sign`,
# a prerequisite of `make test-integration`) carries a real identity
# (Signature != adhoc) and a Team Identifier. Override BINARY_PATH to check
# an installed copy instead (e.g. CALKIT_CODESIGN_CHECK_PATH=~/.local/bin/calkit).

set -e

BINARY_PATH="${CALKIT_CODESIGN_CHECK_PATH:-./calkit}"

echo "=== Integration Test: binary code signature (TCC identity) ==="

# Test 1: binary exists
[ -f "$BINARY_PATH" ] && echo "✓ Binary exists at $BINARY_PATH" || {
  echo "✗ Binary not found at $BINARY_PATH"; exit 1
}

CODESIGN_OUTPUT=$(codesign -dvvv "$BINARY_PATH" 2>&1)

# Test 2: signature is not adhoc
if echo "$CODESIGN_OUTPUT" | grep -q "^Signature=adhoc"; then
  echo "✗ Binary is signed adhoc (no stable code identity)"; exit 1
else
  echo "✓ Binary is not signed adhoc"
fi

# Test 3: a Team Identifier is set
TEAM_ID=$(echo "$CODESIGN_OUTPUT" | grep "^TeamIdentifier=" | cut -d= -f2)
if [ -z "$TEAM_ID" ] || [ "$TEAM_ID" = "not set" ]; then
  echo "✗ TeamIdentifier not set"; exit 1
else
  echo "✓ TeamIdentifier set: $TEAM_ID"
fi

echo ""
echo "=== All binary code signature tests passed ==="
