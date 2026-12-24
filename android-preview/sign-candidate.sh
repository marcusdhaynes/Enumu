#!/usr/bin/env bash
set -euo pipefail
umask 077
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$root/signing-policy.sh"
pkg="${1:?expected app package}"; app="${2:?safe app asset name}"
[[ "$pkg" == com.somniel.enumu.android && "$app" =~ ^[A-Za-z0-9._-]+$ ]]
[[ "${GITHUB_REPOSITORY:-}" == marcusdhaynes/Enumu ]]
[[ "${GITHUB_REF:-}" == refs/heads/main || "${GITHUB_REF:-}" == refs/heads/verify/android-owner-custody-qualification-20261224 ]]
[[ "${GITHUB_REF_PROTECTED:-}" == true ]]
[[ "${GITHUB_SHA:-}" =~ ^[a-f0-9]{40}$ && "${OWNER_APPROVED_SOURCE_SHA:-}" == "$GITHUB_SHA" ]]
check_version "${APK_CODE:?required durable version}" "${LAST_PUBLISHED_VERSION_CODE:?verified public watermark}"
# The candidate must be built on a credential-free runner and staged together
# with the source SHA and hash. The signing runner never rebuilds it.
input=signing-input/Android-unsigned.apk
[[ -f signing-input/source-sha && ! -L signing-input/source-sha ]]
[[ "$(cat signing-input/source-sha)" == "$GITHUB_SHA" ]]
[[ "${SIGNING_INPUT_SHA256:-}" =~ ^[a-f0-9]{64}$ ]]
[[ "$(sha256sum "$input" | cut -d' ' -f1)" == "$SIGNING_INPUT_SHA256" ]]
tools="$ANDROID_HOME/build-tools/35.0.0"
check_unsigned "$input" "$APK_CODE" "$pkg"
for name in KEY_ALIAS KEYSTORE_B64 STORE_PASSWORD KEY_PASSWORD CERT_SHA256; do
  [[ -n "${!name:-}" ]] || { echo 'App-specific signing inputs must be configured'; exit 1; }
done
[[ "$CERT_SHA256" =~ ^[a-f0-9]{64}$ && "$CERT_SHA256" != b6e9691208ac218aa59fefd7a8fd44ed3c31ef3b8cfa51df8a54c1e6c160a0a2 ]]
[[ ! -e signed-candidate ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
printf '%s' "$KEYSTORE_B64" | base64 --decode > "$work/app.p12"
unset KEYSTORE_B64
"$tools/zipalign" -f -p 4 "$input" "$work/aligned.apk"
mkdir "$work/held"
apk="$work/held/$app.apk"
"$tools/apksigner" sign --ks "$work/app.p12" --ks-key-alias "$KEY_ALIAS" --ks-pass env:STORE_PASSWORD --key-pass env:KEY_PASSWORD --v2-signing-enabled true --v3-signing-enabled true --out "$apk" "$work/aligned.apk"
check_signed "$apk" "$APK_CODE" "$pkg" "$CERT_SHA256"
python3 - "$apk" "$pkg" <<'PY'
import hashlib, json, os, pathlib, sys
p=pathlib.Path(sys.argv[1])
with p.open('rb') as f:
    sha=hashlib.file_digest(f,'sha256').hexdigest()
p.with_name('update-candidate.json').write_text(json.dumps(dict(packageName=sys.argv[2],versionCode=int(os.environ['APK_CODE']),signerSha256=os.environ['CERT_SHA256'],targetSdk=35,size=p.stat().st_size,sha256=sha,sourceCommit=os.environ['GITHUB_SHA'],candidateOnly=True),indent=2)+'\n')
PY
rm -f -- "$work/app.p12"
mv "$work/held" signed-candidate
echo "Exact protected signed candidate produced; no release publication."
