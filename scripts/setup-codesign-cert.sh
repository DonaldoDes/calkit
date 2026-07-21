#!/bin/bash
# setup-codesign-cert.sh — resolve or bootstrap a stable (non-adhoc) code
# signing identity for calkit (fix/calendar-tcc-real-signing).
#
# Why this is needed: calkit is a bare swiftc-built executable (no app
# bundle, no Apple Developer Program membership required). Left unsigned
# or signed adhoc (`Signature=adhoc`, `TeamIdentifier=not set`), macOS can
# attribute TCC (Calendar/Reminders) authorization to the *parent process*
# that launched calkit (e.g. the terminal app) instead of to calkit itself,
# because an adhoc signature has no stable identity for TCC to bind a grant
# to across rebuilds. A real, stable code identity (any signing certificate
# with a Team Identifier -- Apple-issued or self-signed local) fixes this
# attribution.
#
# This script is a *resolver*, not a forced creator: it prefers any
# already-valid, already-trusted identity over minting a new one, since a
# free "Apple Development" identity (created once via Xcode > Settings >
# Accounts > Manage Certificates, or already present from prior Xcode use)
# is more turnkey than a self-signed certificate and needs no manual trust
# step. It only falls back to guiding a self-signed certificate creation
# when no usable identity exists.
#
# Usage:
#   scripts/setup-codesign-cert.sh                 # resolve/print identity name
#   CALKIT_CODESIGN_IDENTITY="My Cert" scripts/setup-codesign-cert.sh
#
# Output: prints the resolved identity name (usable as `codesign -s "<name>"`)
# on stdout. Prints diagnostics/instructions on stderr. Exit 0 = identity
# resolved and printed; exit 1 = no identity available, manual step required.

set -euo pipefail

# 1. Explicit override always wins.
if [ -n "${CALKIT_CODESIGN_IDENTITY:-}" ]; then
  echo "$CALKIT_CODESIGN_IDENTITY"
  exit 0
fi

IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"

# 2. Prefer a local self-signed "calkit-codesign" identity if one was
#    already created on this machine by a previous run of this script.
if echo "$IDENTITIES" | grep -q "calkit-codesign"; then
  echo "calkit-codesign"
  exit 0
fi

# 3. Otherwise, prefer any "Apple Development" identity already in the
#    keychain (created by Xcode / an Apple ID with no paid Program needed).
#    It has a real Team Identifier and needs no extra trust step.
APPLE_DEV_LINE="$(echo "$IDENTITIES" | grep '"Apple Development:' | head -1 || true)"
if [ -n "$APPLE_DEV_LINE" ]; then
  # Line format: '  1) HASH "Apple Development: Name (TEAMID)"'
  NAME="$(echo "$APPLE_DEV_LINE" | sed -E 's/^[[:space:]]*[0-9]+\)[[:space:]]+[0-9A-F]+[[:space:]]+"(.*)"$/\1/')"
  echo "$NAME"
  exit 0
fi

# 4. No usable identity -- guide the user through creating a local
#    self-signed "Code Signing" certificate. Certificate Assistant's trust
#    step (adding the cert to the login/System keychain with "Always
#    Trust" for code signing) requires an interactive confirmation dialog
#    and cannot be scripted headlessly without triggering a GUI prompt
#    anyway -- so this is intentionally a documented manual step, not a
#    silent fallback.
cat >&2 <<'EOF'
No usable code signing identity found (no local "calkit-codesign" cert,
no "Apple Development" identity in the keychain).

Create a local self-signed Code Signing certificate (one-time, per-machine
setup -- this does not sync between machines):

  1. Open Keychain Access (Applications > Utilities > Keychain Access).
  2. Menu: Keychain Access > Certificate Assistant > Create a Certificate...
  3. Name:              calkit-codesign
     Identity Type:     Self Signed Root
     Certificate Type:  Code Signing
     Let me override defaults: leave unchecked (defaults are fine)
  4. Click Create, then Done.
  5. Find the new certificate in the "login" keychain, double-click it,
     expand "Trust", set "Code Signing" to "Always Trust". You will be
     prompted for your login password to confirm.

After creating it, re-run:

  scripts/setup-codesign-cert.sh

It will now resolve to "calkit-codesign" automatically.
EOF
exit 1
