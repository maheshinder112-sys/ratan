#!/usr/bin/env bash
# Runs in GitHub Actions after `flutter create`. Adds permissions, app name and min SDK.
set -euo pipefail

MANIFEST=android/app/src/main/AndroidManifest.xml

if ! grep -q "ACCESS_FINE_LOCATION" "$MANIFEST"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>\
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\
    <uses-permission android:name="android.permission.WAKE_LOCK"/>\
    <application#' "$MANIFEST"
fi

sed -i 's#android:label="hunt"#android:label="Hunt"#' "$MANIFEST"

for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 23/' "$f"
    sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 23/' "$f"
  fi
done

# Local notifications need Java 8+ API desugaring.
G=android/app/build.gradle
if [ -f "$G" ] && ! grep -q coreLibraryDesugaringEnabled "$G"; then
  sed -i 's/compileOptions {/compileOptions {\n        coreLibraryDesugaringEnabled true/' "$G"
  printf '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.3"\n}\n' >> "$G"
fi
K=android/app/build.gradle.kts
if [ -f "$K" ] && ! grep -q isCoreLibraryDesugaringEnabled "$K"; then
  sed -i 's/compileOptions {/compileOptions {\n        isCoreLibraryDesugaringEnabled = true/' "$K"
  printf '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.3")\n}\n' >> "$K"
fi
[ -f "$G" ] && grep -n -A3 "compileOptions" "$G" || true

echo "Manifest:"; cat "$MANIFEST"
