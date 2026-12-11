#!/usr/bin/env bash
set -euo pipefail
tools="$ANDROID_HOME/build-tools/35.0.0"
a=$1; av=$2; b=$3; bv=$4
digest() {
  "$tools/apksigner" verify --verbose --print-certs "$1" |
    awk '/Signer #1 certificate SHA-256 digest:/ {print $NF}'
}
for row in "$a:$av" "$b:$bv"; do
  path=${row%:*}; code=${row#*:}
  badging=$("$tools/aapt" dump badging "$path")
  grep -F "package: name='$ANDROID_PACKAGE_ID' versionCode='$code'" <<<"$badging"
  grep -F "targetSdkVersion:'35'" <<<"$badging"
done
signer=$(digest "$a"); test -n "$signer"; test "$signer" = "$(digest "$b")"
