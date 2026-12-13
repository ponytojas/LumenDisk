#!/bin/zsh
# Saves the signing and notarisation secrets the release workflow needs in this
# repository's GitHub settings. GitHub never gives a secret back, so those of another
# repository (Refract's) cannot be copied: they are set again from the original files.
#
#     ./scripts/set-release-secrets.sh path/to/DeveloperID.p12 path/to/AuthKey_XXXXXXXXXX.p8
#
# It asks for the .p12's password and the App Store Connect issuer id (App Store Connect >
# Users and Access > Integrations > App Store Connect API, above the keys). The key id
# is read from the .p8's name. Values go to `gh secret set` on its standard input, so
# they never appear in a command line or in the shell's history.
set -euo pipefail

if (( $# != 2 )); then
    print -u2 "Usage: $0 <Developer ID .p12> <AuthKey_<id>.p8>"
    exit 2
fi
p12_path="$1"
p8_path="$2"
repository="${LUMEN_REPOSITORY:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"

[[ -f "$p12_path" ]] || { print -u2 "No file at $p12_path"; exit 1; }
[[ -f "$p8_path" ]] || { print -u2 "No file at $p8_path"; exit 1; }

key_id="${${p8_path:t:r}#AuthKey_}"
if [[ ! "$key_id" =~ '^[A-Z0-9]{10}$' ]]; then
    read -r "key_id?API key id (10 characters): "
fi

read -rs "p12_password?Password of ${p12_path:t}: "
print
# The certificate must open with that password and hold a Developer ID Application identity.
# Keychain exports use old encryption, which OpenSSL 3 reads only with -legacy; LibreSSL
# reads it as is. Failures are not fatal here: the check below explains them.
certificate_identity() {
    local subjects
    subjects="$(openssl pkcs12 "$@" -in "$p12_path" -nokeys -passin fd:3 3<<<"$p12_password" 2>/dev/null)" || return 0
    print -r -- "$subjects" | sed -n 's/^subject=.*CN *= *\(Developer ID Application: [^,/]*\).*/\1/p' | head -n 1
}
identity="$(certificate_identity)"
[[ -n "$identity" ]] || identity="$(certificate_identity -legacy)"
if [[ -z "$identity" && -x /usr/bin/openssl ]]; then
    identity="$(PATH="/usr/bin:$PATH" certificate_identity)"
fi
if [[ -z "$identity" ]]; then
    print -u2 "Could not open ${p12_path:t}: the password is wrong, or it holds no Developer ID Application certificate."
    exit 1
fi
print "Certificate: $identity"

read -r "issuer_id?App Store Connect issuer id: "
if [[ ! "$issuer_id" =~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' ]]; then
    print -u2 "An issuer id looks like 69a6de70-1234-47e3-e053-5b8c7c11a4d1."
    exit 1
fi

print "Setting the secrets of $repository for \"$identity\", key $key_id"
base64 -i "$p12_path" | gh secret set MACOS_CERT_P12_BASE64 --repo "$repository"
print -rn -- "$p12_password" | gh secret set MACOS_CERT_PASSWORD --repo "$repository"
print -rn -- "$identity" | gh secret set MACOS_SIGN_IDENTITY --repo "$repository"
base64 -i "$p8_path" | gh secret set NOTARY_KEY_P8_BASE64 --repo "$repository"
print -rn -- "$key_id" | gh secret set NOTARY_KEY_ID --repo "$repository"
print -rn -- "$issuer_id" | gh secret set NOTARY_ISSUER_ID --repo "$repository"
gh secret list --repo "$repository"
