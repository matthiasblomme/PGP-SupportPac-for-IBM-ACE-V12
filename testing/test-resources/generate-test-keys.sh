#!/bin/bash
# ============================================================================
# Regenerate the PGP test keys and key repositories in Sources/pgp-keys
# ============================================================================
# Usage (Git Bash on Windows, or any bash with a JDK on PATH):
#   ./generate-test-keys.sh [keysize]        default keysize: 2048
#
# Environment overrides:
#   JAVA        java executable (default: java on PATH)
#   PASSPHRASE  key passphrase  (default: passw0rd, matches PGP_Policies)
#
# Identities and repository layout match PGP_Policies and TestPGP_App:
#   sender-private-repository.pgp    Sender private key
#   receiver-private-repository.pgp  Receiver private key
#   sender-public-repository.pgp     Receiver public key (sender encrypts for receiver)
#   receiver-public-repository.pgp   Sender public key   (receiver verifies sender)
#
# pgpkeytool reads the passphrase twice from stdin through separate readers, so a
# plain two-line pipe fails with "Incorrect password"; the lines are fed with a
# delay. pgpkeytool also prints the passphrase and the armored private key to
# stdout - fine for these test keys, never for real ones.
# ============================================================================
set -euo pipefail

KEYSIZE="${1:-2048}"
JAVA="${JAVA:-java}"
PASSPHRASE="${PASSPHRASE:-passw0rd}"

# pwd -W gives D:/... under Git Bash; a Windows JVM cannot resolve /d/... classpath entries.
HERE="$(cd "$(dirname "$0")" && (pwd -W 2>/dev/null || pwd))"
ROOT="$HERE/../.."
KEYS="$HERE/Sources/pgp-keys"
SEP=":"; [[ "$HERE" == ?:/* ]] && SEP=";"
CP="$ROOT/MQSI_BASE_FILEPATH/server/jplugin/PGPSupportPacImpl.jar"
for jar in bcpg bcprov bcutil; do
  CP="$CP$SEP$ROOT/MQSI_REGISTRY/shared-classes/$jar-jdk18on-1.81.jar"
done

# Fail before deleting anything if the tool cannot load.
"$JAVA" -cp "$CP" pgpkeytool listPublicKeys -help >/dev/null 2>&1 \
  || "$JAVA" -cp "$CP" pgpkeytool 2>&1 | grep -q "generatePGPKeyPair" \
  || { echo "ERROR: pgpkeytool not loadable with classpath: $CP" >&2; exit 1; }

kt() { "$JAVA" -cp "$CP" pgpkeytool "$@"; }
kt_pw() { (sleep 2; echo "$PASSPHRASE"; sleep 3; echo "$PASSPHRASE"; sleep 3) | kt "$@"; }

rm -f "$KEYS"/*.asc "$KEYS"/*.pgp
for who in Sender Receiver; do
  lc=$(echo "$who" | tr 'A-Z' 'a-z')
  kt_pw generatePGPKeyPair -kr "$KEYSIZE" -i "$who <$lc@testpgp.com>" \
    -s "$KEYS/$lc-private.asc" -o "$KEYS/$lc-public.asc"
done

kt importPrivateKey -sr "$KEYS/sender-private-repository.pgp"   -i true -sf "$KEYS/sender-private.asc"
kt importPrivateKey -sr "$KEYS/receiver-private-repository.pgp" -i true -sf "$KEYS/receiver-private.asc"
kt importPublicKey  -pr "$KEYS/sender-public-repository.pgp"    -i true -pf "$KEYS/receiver-public.asc"
kt importPublicKey  -pr "$KEYS/receiver-public-repository.pgp"  -i true -pf "$KEYS/sender-public.asc"

for f in sender-private receiver-private; do kt listPrivateKeys -sr "$KEYS/$f-repository.pgp"; done
for f in sender-public receiver-public;   do kt listPublicKeys  -pr "$KEYS/$f-repository.pgp"; done
echo "Done: $KEYSIZE-bit RSA test keys in $KEYS"
