#!/bin/zsh
# resign-emacs-mic.sh — re-sign Emacs.app so its child processes can use the mic.
#
# Problem: every shipping Emacs build for macOS (emacs-plus AND the official GNU
# Emacs for OSX) runs under the hardened runtime WITHOUT the
# `com.apple.security.device.audio-input` entitlement. Under the hardened
# runtime macOS HARD-BLOCKS microphone access for any app missing that
# entitlement — no permission prompt, just all-zero audio (rms=0.0) and no
# menu-bar mic indicator. This breaks in-editor dictation, whose python helper
# records from the mic as a child of Emacs.
#
# Fix: re-sign Emacs.app with a local self-signed code-signing identity, the
# hardened runtime, and the audio-input entitlement (the same combination
# Ghostty ships with, which is why dictation works from a Ghostty shell but not
# from Emacs). Idempotent and build-agnostic — run it again after ANY Emacs
# reinstall / upgrade (which restores the original signature).
#
# Usage:
#   resign-emacs-mic.sh [/path/to/Emacs.app]
#
# After running: fully quit Emacs (pkill -f Emacs), relaunch, trigger the mic
# (e.g. `s-d` dictation), and grant the microphone prompt.
#

set -euo pipefail

APP="${1:-/Applications/Emacs.app}"
ENTITLEMENTS="$(cd "$(dirname "$0")" && pwd)/emacs-mic-entitlements.plist"
KC_DIR="$HOME/Library/Keychains"
KC="$KC_DIR/emacs-signer.keychain-db"
PASS_FILE="$HOME/.config/emacs-signer-keychain-pass"   # low-secrecy: guards a local-only signing cert
CERT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/emacs-signer"
KEY="$CERT_DIR/emacs-signer.key"
CRT="$CERT_DIR/emacs-signer.crt"

command -v openssl >/dev/null || { echo "openssl not found"; exit 1; }
command -v codesign >/dev/null || { echo "codesign not found"; exit 1; }
[[ -d "$APP" ]] || { echo "Emacs.app not found at $APP"; exit 1; }
[[ -f "$ENTITLEMENTS" ]] || { echo "entitlements plist not found at $ENTITLEMENTS"; exit 1; }

mkdir -p "$KC_DIR" "$CERT_DIR" "$(dirname "$PASS_FILE")"

# --- 1. ensure a self-signed code-signing identity exists -------------------

ensure_identity() {
  # If the identity is already present and usable, nothing to do.
  if security find-identity -v -p codesigning "$KC" >/dev/null 2>&1 \
     && [[ "$(security find-identity -v -p codesigning "$KC" | grep -c emacs-signer)" -gt 0 ]]; then
    return 0
  fi

  echo "==> creating self-signed code-signing identity 'emacs-signer'"
  # Keychain password: reuse if recorded, else generate + record.
  if [[ ! -f "$PASS_FILE" ]]; then
   LC_ALL=C head -c 16 /dev/urandom | xxd -p > "$PASS_FILE"
    chmod 600 "$PASS_FILE"
  fi
  local kcpass; kcpass="$(cat "$PASS_FILE")"

  # Fresh keychain.
  security delete-keychain "$KC" 2>/dev/null || true
  security create-keychain -p "$kcpass" "$KC"

  # Self-signed cert: CA so it can act as its own trust root, with the
  # codeSigning extended key usage (without it `find-identity -p codesigning`
  # won't list it).
  local cnf="$CERT_DIR/openssl.cnf"
  cat > "$cnf" <<'EOF'
[req]
distinguished_name = dn
prompt = no
x509_extensions = v3
[dn]
CN = emacs-signer
O = connor
[v3]
basicConstraints = critical, CA:TRUE
keyUsage = critical, digitalSignature, keyCertSign
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
EOF
  openssl req -x509 -newkey rsa:2048 -nodes -newhdr \
    -keyout "$KEY" -out "$CRT" -config "$cnf" -days 3650 2>/dev/null

  security import "$KEY" -k "$KC" -T /usr/bin/codesign
  security import "$CRT" -k "$KC" -T /usr/bin/codesign
  # Establish trust non-interactively (works without a GUI prompt).
  security add-trusted-cert -r trustRoot -k "$KC" "$CRT"
  # Put the keychain on the search list (preserving existing keychains).
  security list-keychains -d user -s "$KC" \
    $(security list-keychains -d user | grep -v emacs-signer | tr -d '"')

  echo "    (identity created). On the FIRST signing run, macOS may show a"
  echo "    keychain access prompt for codesign — enter the keychain password"
  echo "    (in $PASS_FILE) and click 'Always Allow'."
}

ensure_identity
KCPASS="$(cat "$PASS_FILE")"
security unlock-keychain -p "$KCPASS" "$KC" 2>/dev/null || true

# Sanity: identity must be findable now.
security find-identity -v -p codesigning "$KC" | grep -q emacs-signer \
  || { echo "ERROR: emacs-signer identity not found/usable"; exit 1; }

# --- 2. sign every nested binary/dylib individually, then deep-sign ---------
# `codesign --deep` alone hits "internal error in Code Signing subsystem" on
# some nested binaries (ebrowse) and silently leaves the original signature,
# so the entitlement never applies. Signing each Mach-O first, then deep-signing
# the bundle, is reliable.

echo "==> signing nested executables + dylibs under $APP"
# Executables in the bin*/ dirs and the helper tools.
# ponytail: newline-delimited find output; paths under Emacs.app won't contain newlines
find "$APP" -type f \( -name "emacs" -o -name "emacsclient" -o -name "ebrowse" \
  -o -name "etags" -o -name "ctags" \) 2>/dev/null \
  | while IFS= read -r f; do
      codesign --force --sign "emacs-signer" --keychain "$KC" \
        --options runtime --entitlements "$ENTITLEMENTS" "$f" 2>/dev/null && echo "    signed: ${f#"$APP"/}"
    done
# All bundled dylibs.
find "$APP" -type f -name "*.dylib" 2>/dev/null \
  | while IFS= read -r f; do
      codesign --force --sign "emacs-signer" --keychain "$KC" \
        --options runtime --entitlements "$ENTITLEMENTS" "$f" 2>/dev/null
    done
echo "    (dylibs signed)"

echo "==> deep-signing $APP (hardened runtime + audio-input entitlement)"
codesign --force --deep --sign "emacs-signer" --keychain "$KC" \
  --options runtime --entitlements "$ENTITLEMENTS" "$APP"

# --- 3. verify --------------------------------------------------------------

if codesign --verify --strict --deep "$APP" 2>/dev/null; then
  echo "==> signature verifies OK"
else
  echo "ERROR: signature failed to verify — Emacs may be in a bad state."
  echo "       Recover with: brew reinstall emacs-plus   (or reinstall the official build)"
  exit 1
fi
echo "    flags:  $(codesign -dv --verbose=2 "$APP" 2>&1 | grep -o 'flags=[^ ]*')"
echo "    signed by: $(codesign -dv --verbose=2 "$APP" 2>&1 | grep -o 'Authority=.*' | head -1)"
if codesign -d --entitlements - "$APP" 2>&1 | grep -q audio-input; then
  echo "    audio-input entitlement: present"
else
  echo "ERROR: audio-input entitlement missing after resign"; exit 1
fi

# --- 4. reset the mic TCC grant so the freshly-signed app prompts cleanly ----
tccutil reset Microphone >/dev/null 2>&1 && echo "==> reset microphone TCC grants"

cat <<EOF

==> Done. Now:
  1. Fully quit Emacs:   pkill -f Emacs
  2. Relaunch:           open -a Emacs
  3. Trigger the mic (e.g. \`s-d\` dictation) and GRANT the prompt.

Re-run this script after any Emacs reinstall/upgrade (it restores the original,
entitlement-less signature).
EOF
