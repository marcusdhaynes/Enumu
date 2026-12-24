#!/usr/bin/env bash
# Credential-free public metadata fixture. No keytool, keystore or APK signing.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$root/signing-policy.sh"
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/tools"; tools="$tmp/tools"
export F_PACKAGE="${1:?fixture app id}" F_VERSION=1000 F_PIN
F_PIN=$(printf 'a%.0s' {1..64})
export F_PERMS=0 F_DEBUG=0 F_AAPT_FAIL=0 F_SIGNED=0 F_V2=true F_V3=true F_MULTI=0 F_VERIFY_FAIL=0 F_ALIGN=0 F_SDK=26 F_TARGET=35
cat > "$tools/aapt" <<'MOCK'
#!/usr/bin/env bash
[[ "$F_AAPT_FAIL" == 0 ]] || exit 3
case "$2" in
badging)
 printf "package: name='%s' versionCode='%s' versionName='fixture'\nsdkVersion:'%s'\ntargetSdkVersion:'%s'\n" "$F_PACKAGE" "$F_VERSION" "$F_SDK" "$F_TARGET"
 if [[ "$F_DEBUG" == 1 ]]; then echo application-debuggable; fi;;
permissions)
 echo "package: $F_PACKAGE"
 if [[ "$F_PERMS" == 1 ]]; then echo "uses-permission: name='android.permission.INTERNET'"; fi;;
*) exit 4;;
esac
MOCK
cat > "$tools/apksigner" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == verify ]] || exit 9
[[ "$F_SIGNED" == 1 && "$F_VERIFY_FAIL" == 0 ]] || exit 1
if [[ "$2" == --verbose ]]; then
 printf 'Verified using v2 scheme (APK Signature Scheme v2): %s\nVerified using v3 scheme (APK Signature Scheme v3): %s\nSigner #1 certificate SHA-256 digest: %s\n' "$F_V2" "$F_V3" "$F_PIN"
 if [[ "$F_MULTI" == 1 ]]; then printf 'Signer #2 certificate SHA-256 digest: %s\n' "$F_PIN"; fi
fi
MOCK
cat > "$tools/zipalign" <<'MOCK'
#!/usr/bin/env bash
exit "$F_ALIGN"
MOCK
chmod +x "$tools/"*
printf 'DELIBERATELY NOT AN APK - never publish' > "$tmp/fixture.apk"
app="$F_PACKAGE"; pin="$F_PIN"; apk="$tmp/fixture.apk"
pass(){ "$@" >/dev/null; echo "PASS: $*"; }
deny(){ if "$@" >/dev/null 2>&1; then echo "Unexpected acceptance: $*" >&2; exit 1; fi; echo "PASS deny: $*"; }
pass check_version 1000 0
pass check_version 1001 1000
deny check_version 1000 1000
deny check_version 999 0
deny check_version 9999999999 0
deny check_version 1000 -1
pass check_unsigned "$apk" 1000 "$app"
F_PACKAGE=other.app deny check_unsigned "$apk" 1000 "$app"
F_VERSION=1001 deny check_unsigned "$apk" 1000 "$app"
F_TARGET=34 deny check_unsigned "$apk" 1000 "$app"
F_SDK=25 deny check_unsigned "$apk" 1000 "$app"
F_DEBUG=1 deny check_unsigned "$apk" 1000 "$app"
F_PERMS=1 deny check_unsigned "$apk" 1000 "$app"
F_AAPT_FAIL=1 deny check_unsigned "$apk" 1000 "$app"
F_SIGNED=1 deny check_unsigned "$apk" 1000 "$app"
F_SIGNED=1 pass check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_VERIFY_FAIL=1 deny check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_V2=false deny check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_V3=false deny check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_MULTI=1 deny check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_PIN=$(printf 'b%.0s' {1..64}) deny check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_ALIGN=1 deny check_signed "$apk" 1000 "$app" "$pin"
F_SIGNED=1 F_PERMS=1 deny check_signed "$apk" 1000 "$app" "$pin"
ln -s "$apk" "$tmp/link.apk"; deny check_unsigned "$tmp/link.apk" 1000 "$app"
echo 'PASS credential-free synthetic public metadata gate only; no real APK, signer, install or release.'
