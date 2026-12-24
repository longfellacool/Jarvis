#!/bin/sh
# Makes the signing certificate usable on the build machine and prints its
# SHA-1. JARVIS_SIGNING_KEY is the private key and certificate (PEM, base64),
# from the repository secret. Without it, a throwaway certificate is made: the
# build works, but macOS asks for the permissions again after installing it.
set -eu
umask 077
D="$(mktemp -d)"
trap 'rm -rf "$D"' EXIT
if [ -n "${JARVIS_SIGNING_KEY:-}" ]; then
  printf '%s' "$JARVIS_SIGNING_KEY" | tr -d ' \r\n' | base64 -D > "$D/both.pem" || { echo "error: the signing key is not valid base64" >&2; exit 1; }
  echo "Using the saved signing key: permissions are kept across updates." >&2
else
  printf '[req]\ndistinguished_name=d\nx509_extensions=e\nprompt=no\n[d]\nCN=Jarvis Throwaway\n[e]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > "$D/cnf"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 2 -config "$D/cnf" -keyout "$D/k.pem" -out "$D/c.pem" 2>/dev/null
  cat "$D/k.pem" "$D/c.pem" > "$D/both.pem"
  echo "::warning::No JARVIS_SIGNING_KEY secret yet: this build does not keep permissions." >&2
fi
/usr/bin/openssl x509 -in "$D/both.pem" -noout 2>/dev/null || { echo "error: the signing key has no certificate in it" >&2; exit 1; }
PW="$(/usr/bin/openssl rand -hex 16)"
KC="$RUNNER_TEMP/jarvis-signing.keychain-db"
/usr/bin/openssl pkcs12 -export -in "$D/both.pem" -name "Jarvis Signing" -out "$D/id.p12" -passout "pass:$PW"
security create-keychain -p "$PW" "$KC"
security set-keychain-settings "$KC"
security unlock-keychain -p "$PW" "$KC"
security import "$D/id.p12" -k "$KC" -P "$PW" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$PW" "$KC" >/dev/null
# codesign looks in the search list.
security list-keychains -d user -s "$KC" "$HOME/Library/Keychains/login.keychain-db"
security find-certificate -a -Z "$KC" | awk '/SHA-1/{print $3; exit}'
