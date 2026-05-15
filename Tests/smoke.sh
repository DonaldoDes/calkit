#!/bin/bash
# Smoke tests — calkit US-001, US-013

set -e

BINARY="./calkit"

echo "=== Smoke Tests calkit ==="

# Test 1: binaire compilé existe
[ -f "$BINARY" ] && echo "✓ Binary exists" || { echo "✗ Binary not found"; exit 1; }

# Test 2: --help retourne exit code 0
$BINARY --help > /dev/null 2>&1 && echo "✓ --help exits 0" || { echo "✗ --help failed"; exit 1; }

# Test 3: -h retourne exit code 0
$BINARY -h > /dev/null 2>&1 && echo "✓ -h exits 0" || { echo "✗ -h failed"; exit 1; }

# Test 4: aucun argument retourne exit code 0 (affiche help)
$BINARY > /dev/null 2>&1 && echo "✓ No args exits 0" || { echo "✗ No args should exit 0"; exit 1; }

# Test 5: argument inconnu retourne exit code 1
if $BINARY --unknown-arg > /dev/null 2>&1; then
  echo "✗ Unknown arg should exit 1"; exit 1
else
  echo "✓ Unknown arg exits 1"
fi

# Test 6: help domaine calendars
$BINARY calendars --help > /dev/null 2>&1 && echo "✓ calendars --help exits 0" || { echo "✗ calendars --help failed"; exit 1; }

# Test 7: help domaine events
$BINARY events --help > /dev/null 2>&1 && echo "✓ events --help exits 0" || { echo "✗ events --help failed"; exit 1; }

# Test 8: help domaine reminders
$BINARY reminders --help > /dev/null 2>&1 && echo "✓ reminders --help exits 0" || { echo "✗ reminders --help failed"; exit 1; }

# Test 9: domaine inconnu retourne exit code 1
if $BINARY foobar > /dev/null 2>&1; then
  echo "✗ Unknown domain should exit 1"; exit 1
else
  echo "✓ Unknown domain exits 1"
fi

# Test 10: sous-commande inconnue retourne exit code 1
if $BINARY events foobar > /dev/null 2>&1; then
  echo "✗ Unknown subcommand should exit 1"; exit 1
else
  echo "✓ Unknown subcommand exits 1"
fi


# Test 11: events today --json carries attendees and organizer fields (US-013, ADR-002)
# Acceptable outcomes:
#   - exit 0 → output must be valid JSON; if non-empty array, each item must have
#     `attendees` (array) and `organizer` (object or null).
#   - exit 2 → permission denied (e.g. CI without Calendar grant). Acceptable.
OUTPUT_JSON=$($BINARY events today --json 2>&1) || EXIT_JSON=$?
EXIT_JSON=${EXIT_JSON:-0}

if [ "$EXIT_JSON" -eq 2 ]; then
  echo "✓ events today --json exits 2 (permission denied, smoke not exercised)"
elif [ "$EXIT_JSON" -eq 0 ]; then
  # Validate JSON is parseable
  if ! echo "$OUTPUT_JSON" | python3 -m json.tool > /dev/null 2>&1; then
    echo "✗ events today --json produced invalid JSON"; exit 1
  fi
  echo "✓ events today --json produces valid JSON"
  # If at least one event present, assert both fields exist. Use jq if available, fallback to grep.
  if command -v jq > /dev/null 2>&1; then
    COUNT=$(echo "$OUTPUT_JSON" | jq 'length' 2>/dev/null || echo "0")
    if [ "$COUNT" -gt 0 ]; then
      HAS_BOTH=$(echo "$OUTPUT_JSON" | jq '.[0] | has("attendees") and has("organizer")')
      if [ "$HAS_BOTH" = "true" ]; then
        echo "✓ events today --json first event has attendees + organizer keys"
      else
        echo "✗ events today --json first event missing attendees or organizer"; exit 1
      fi
      # attendees must be an array (even if empty)
      ATTENDEES_TYPE=$(echo "$OUTPUT_JSON" | jq -r '.[0].attendees | type')
      if [ "$ATTENDEES_TYPE" = "array" ]; then
        echo "✓ events today --json attendees is an array"
      else
        echo "✗ events today --json attendees is $ATTENDEES_TYPE (expected array)"; exit 1
      fi
      # organizer must be object or null
      ORG_TYPE=$(echo "$OUTPUT_JSON" | jq -r '.[0].organizer | type')
      if [ "$ORG_TYPE" = "object" ] || [ "$ORG_TYPE" = "null" ]; then
        echo "✓ events today --json organizer is object or null"
      else
        echo "✗ events today --json organizer is $ORG_TYPE (expected object or null)"; exit 1
      fi
    else
      echo "✓ events today --json returned empty list (no events today, fields presence not asserted)"
    fi
  else
    # Fallback when jq is unavailable: grep for key presence anywhere in the output
    if echo "$OUTPUT_JSON" | grep -q '"attendees"'; then
      echo "✓ events today --json contains attendees key (grep fallback)"
    else
      # Empty array is fine — no event to inspect
      if echo "$OUTPUT_JSON" | grep -qE '^\s*\[\s*\]\s*$'; then
        echo "✓ events today --json returned empty list (no events, fields presence not asserted)"
      else
        echo "✗ events today --json missing attendees key (grep fallback)"; exit 1
      fi
    fi
  fi
else
  echo "✗ events today --json exited $EXIT_JSON (expected 0 or 2)"; exit 1
fi

echo ""
echo "=== All smoke tests passed ==="
