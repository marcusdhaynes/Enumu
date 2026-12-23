#!/usr/bin/env bash
set -euo pipefail
pkg=$1; app=$2
for name in KEY_ALIAS KEYSTORE_B64 STORE_PASSWORD KEY_PASSWORD CERT_SHA256 APK_CODE; do
  [[ -n "${!name:-}" ]] || { echo 'Approved app-specific signing inputs must be configured'; exit 1; }
done
[[ "$CERT_SHA256" =~ ^[a-f0-9]{64}$ ]]
[[ "$CERT_SHA256" != 'b6e9691208ac218aa59fefd7a8fd44ed3c31ef3b8cfa51df8a54c1e6c160a0a2' ]]
[[ "$APK_CODE" =~ ^[1-9][0-9]{0,9}$ ]]
(( APK_CODE >= 1000 && APK_CODE <= 2100000000 ))
tools="$ANDROID_HOME/build-tools/35.0.0"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
umask 077
printf '%s' "$KEYSTORE_B64" | base64 -d > "$work/app.jks"
mkdir signed-candidate
apk=signed-candidate/$app.apk
"$tools/zipalign" -f -p 4 android-preview/app/build/outputs/apk/release/app-release-unsigned.apk "$work/aligned.apk"
"$tools/apksigner" sign --ks "$work/app.jks" --ks-key-alias "$KEY_ALIAS" --ks-pass env:STORE_PASSWORD --key-pass env:KEY_PASSWORD --v2-signing-enabled true --v3-signing-enabled true --out "$apk" "$work/aligned.apk"
report=$("$tools/apksigner" verify --verbose --print-certs "$apk")
grep -Eq '^Verified using v2 .*: true
test "$(grep -Ec '^Signer #[0-9]+ certificate SHA-256 digest:' <<<"$report")" = 1
test "$(awk '/Signer #1 certificate SHA-256 digest:/ {print $NF}' <<<"$report")" = "$CERT_SHA256"
badging=$("$tools/aapt" dump badging "$apk")
grep -F "package: name='$pkg' versionCode='$APK_CODE'" <<<"$badging"
grep -F "targetSdkVersion:'35'" <<<"$badging"
if grep -q '^application-debuggable' <<<"$badging"; then exit 1; fi
python3 - "$apk" "$pkg" <<'PY'
import hashlib, json, os, pathlib, sys
p=pathlib.Path(sys.argv[1])
with p.open('rb') as f:
    sha=hashlib.file_digest(f,'sha256').hexdigest()
version=int(os.environ['APK_CODE'])
pathlib.Path('signed-candidate/update-candidate.json').write_text(json.dumps(dict(packageName=sys.argv[2],versionCode=version,signerSha256=os.environ['CERT_SHA256'],targetSdk=35,size=p.stat().st_size,sha256=sha,sourceCommit=os.environ['GITHUB_SHA'],candidateOnly=True),indent=2)+'\n')
PY
 <<<"$report"
grep -Eq '^Verified using v3 .*: true
test "$(grep -Ec '^Signer #[0-9]+ certificate SHA-256 digest:' <<<"$report")" = 1
test "$(awk '/Signer #1 certificate SHA-256 digest:/ {print $NF}' <<<"$report")" = "$CERT_SHA256"
badging=$("$tools/aapt" dump badging "$apk")
grep -F "package: name='$pkg' versionCode='$APK_CODE'" <<<"$badging"
grep -F "targetSdkVersion:'35'" <<<"$badging"
if grep -q '^application-debuggable' <<<"$badging"; then exit 1; fi
python3 - "$apk" "$pkg" <<'PY'
import hashlib, json, os, pathlib, sys
p=pathlib.Path(sys.argv[1])
with p.open('rb') as f:
    sha=hashlib.file_digest(f,'sha256').hexdigest()
version=int(os.environ['APK_CODE'])
pathlib.Path('signed-candidate/update-candidate.json').write_text(json.dumps(dict(packageName=sys.argv[2],versionCode=version,signerSha256=os.environ['CERT_SHA256'],targetSdk=35,size=p.stat().st_size,sha256=sha,sourceCommit=os.environ['GITHUB_SHA'],candidateOnly=True),indent=2)+'\n')
PY
 <<<"$report"
"$tools/zipalign" -c -p 4 "$apk"
! "$tools/aapt" dump permissions "$apk" | grep -q 'uses-permission'
test "$(grep -Ec '^Signer #[0-9]+ certificate SHA-256 digest:' <<<"$report")" = 1
test "$(awk '/Signer #1 certificate SHA-256 digest:/ {print $NF}' <<<"$report")" = "$CERT_SHA256"
badging=$("$tools/aapt" dump badging "$apk")
grep -F "package: name='$pkg' versionCode='$APK_CODE'" <<<"$badging"
grep -F "targetSdkVersion:'35'" <<<"$badging"
if grep -q '^application-debuggable' <<<"$badging"; then exit 1; fi
python3 - "$apk" "$pkg" <<'PY'
import hashlib, json, os, pathlib, sys
p=pathlib.Path(sys.argv[1])
with p.open('rb') as f:
    sha=hashlib.file_digest(f,'sha256').hexdigest()
version=int(os.environ['APK_CODE'])
pathlib.Path('signed-candidate/update-candidate.json').write_text(json.dumps(dict(packageName=sys.argv[2],versionCode=version,signerSha256=os.environ['CERT_SHA256'],targetSdk=35,size=p.stat().st_size,sha256=sha,sourceCommit=os.environ['GITHUB_SHA'],candidateOnly=True),indent=2)+'\n')
PY
