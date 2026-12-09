#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MOBILE_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
FIREBASE_IOS_SDK_PATH="${FIREBASE_IOS_SDK_PATH:-$HOME/Library/Caches/firebase-ios-sdk-13.2.0}"
FIREBASE_IOS_SDK_URL="https://github.com/firebase/firebase-ios-sdk"
GENERATED_PACKAGE="$MOBILE_DIR/ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage"
API_BASE_URL="${API_BASE_URL:-http://localhost:3000/api}"

if [[ ! -f "$FIREBASE_IOS_SDK_PATH/Package.swift" ]]; then
  printf 'Firebase iOS SDK package not found at: %s\n' "$FIREBASE_IOS_SDK_PATH" >&2
  printf 'Set FIREBASE_IOS_SDK_PATH to the local firebase-ios-sdk 13.2.0 checkout.\n' >&2
  exit 1
fi

cd "$MOBILE_DIR"
flutter pub get

if [[ ! -f "$GENERATED_PACKAGE/Package.swift" ]]; then
  printf 'Flutter did not generate the Swift package at: %s\n' "$GENERATED_PACKAGE" >&2
  exit 1
fi

SDK_URL="$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).resolve().as_uri())' "$FIREBASE_IOS_SDK_PATH")"
(
  cd "$GENERATED_PACKAGE"
  swift package config set-mirror \
    --original "$FIREBASE_IOS_SDK_URL" \
    --mirror "$SDK_URL"
)

GIT_CONFIG_COUNT=1 \
GIT_CONFIG_KEY_0=safe.bareRepository \
GIT_CONFIG_VALUE_0=all \
  flutter run --no-pub "--dart-define=API_BASE_URL=$API_BASE_URL" "$@"
