#!/bin/zsh
# Creates a self-signed code-signing identity "Quick Create Local Signing" in the login
# keychain. It is NOT added to any trust settings; it only gives the locally built app a
# stable code identity so macOS privacy permissions (Automation, Files & Folders) survive
# rebuilds. Remove it any time with:
#   security delete-identity -c "Quick Create Local Signing"
source "$(dirname "$0")/common.sh"
if security find-certificate -c "$SIGN_IDENTITY_NAME" >/dev/null 2>&1; then
  echo "Identity '$SIGN_IDENTITY_NAME' already exists."; exit 0
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PASS="$(/usr/bin/openssl rand -hex 16)"
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $SIGN_IDENTITY_NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$SIGN_IDENTITY_NAME" \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 \
  -out "$TMP/id.p12" -passout "pass:$PASS"
security import "$TMP/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -T /usr/bin/codesign
echo "Created '$SIGN_IDENTITY_NAME'."
