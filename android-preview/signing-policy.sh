#!/usr/bin/env bash
# Pure, credential-free metadata and public certificate gates. Never log key material.
set -euo pipefail
fail() { echo "Signing qualification failed: $*" >&2; return 1; }
check_version() {
  local version="$1" watermark="$2"
  [[ "$version" =~ ^[1-9][0-9]{0,9}$ ]] && [[ "$watermark" =~ ^(0|[1-9][0-9]{0,9})$ ]] || { fail "invalid version/watermark"; return 1; }
  ((10#$version >= 1000 && 10#$version <= 2100000000 && 10#$version > 10#$watermark)) || { fail "not a strictly increasing durable version"; return 1; }
}
check_metadata() {
  local apk="$1" version="$2" package="$3" debug_allowed="${4:-0}" report perms
  [[ -f "$apk" && ! -L "$apk" && -s "$apk" ]] || { fail "APK missing or not regular"; return 1; }
  report=$("$tools/aapt" dump badging "$apk") || { fail "badging unavailable"; return 1; }
  grep -Fq "package: name='$package' versionCode='$version'" <<<"$report" || { fail "wrong package/version"; return 1; }
  [[ $(grep -c '^package: ' <<<"$report") = 1 ]] || { fail "ambiguous package"; return 1; }
  grep -Fxq "sdkVersion:'26'" <<<"$report" && grep -Fxq "targetSdkVersion:'35'" <<<"$report" || { fail "wrong SDK level"; return 1; }
  if [[ "$debug_allowed" != 1 ]] && grep -q '^application-debuggable' <<<"$report"; then fail "debuggable durable APK"; return 1; fi
  perms=$("$tools/aapt" dump permissions "$apk") || { fail "permission inventory unavailable"; return 1; }
  if grep -q 'uses-permission' <<<"$perms"; then fail "permission added to offline app"; return 1; fi
}
check_unsigned() {
  check_metadata "$@" || return 1
  if "$tools/apksigner" verify "$1" >/dev/null 2>&1; then fail "unsigned input already signed"; return 1; fi
}
check_signed() {
  local apk="$1" version="$2" package="$3" pin="$4" debug_allowed="${5:-0}" report digest
  [[ "$pin" =~ ^[a-f0-9]{64}$ ]] || { fail "invalid public certificate pin"; return 1; }
  check_metadata "$apk" "$version" "$package" "$debug_allowed" || return 1
  report=$("$tools/apksigner" verify --verbose --print-certs "$apk") || { fail "signature invalid"; return 1; }
  grep -Fxq 'Verified using v2 scheme (APK Signature Scheme v2): true' <<<"$report" &&
    grep -Fxq 'Verified using v3 scheme (APK Signature Scheme v3): true' <<<"$report" || { fail "required v2/v3 signature missing"; return 1; }
  [[ $(grep -Ec '^Signer #[0-9]+ certificate SHA-256 digest:' <<<"$report") = 1 ]] || { fail "multiple/missing signers"; return 1; }
  digest=$(sed -n 's/^Signer #1 certificate SHA-256 digest: //p' <<<"$report")
  [[ "$digest" = "$pin" ]] || { fail "wrong certificate"; return 1; }
  "$tools/zipalign" -c -p 4 "$apk" >/dev/null || { fail "APK alignment invalid"; return 1; }
}
