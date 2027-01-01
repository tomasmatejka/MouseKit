#!/bin/zsh
# Run once per Mac: creates the local certificate build.sh signs with, so that macOS keeps the
# Accessibility permission between builds. The key stays in the login keychain and cannot be exported.
set -euo pipefail
umask 077

name="MouseKit Local Signing"
if security find-certificate -c "$name" >/dev/null 2>&1; then echo "\"$name\" already exists."; exit 0; fi

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
print -l "[req]" "distinguished_name=dn" "x509_extensions=ext" "prompt=no" \
  "[dn]" "CN=$name" \
  "[ext]" "basicConstraints=critical,CA:false" "keyUsage=critical,digitalSignature" "extendedKeyUsage=critical,codeSigning" \
  > "$dir/config"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$dir/config" \
  -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>/dev/null
export P12_PASSWORD=$(/usr/bin/openssl rand -hex 16)  # protects a file that lives for a second
/usr/bin/openssl pkcs12 -export -inkey "$dir/key.pem" -in "$dir/cert.pem" -name "$name" -out "$dir/id.p12" -passout env:P12_PASSWORD
# -x: not exportable. -T: only codesign may ask for the key.
security import "$dir/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$P12_PASSWORD" -x -T /usr/bin/codesign
echo "Created \"$name\"."
