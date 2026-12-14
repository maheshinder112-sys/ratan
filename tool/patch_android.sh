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
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>\
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>\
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

# ---- Festival launcher icons -------------------------------------------
# Copies the season icons and adds one launcher alias per season. The app
# switches which alias is enabled (see MainActivity.kt and lib/services/app_icon.dart).
RES=android/app/src/main/res
cp -r tool/season_icons/* "$RES"/
# White status-bar sign for notifications (+ keep.xml so release builds keep it).
cp -r tool/res_extra/* "$RES"/
python3 - "$MANIFEST" <<'PY'
import sys, re
p = sys.argv[1]
s = open(p).read()
if 'IconDefault' not in s:
    seasons = ['kite','basant','holi','baisakhi','summer','monsoon','azadi','utsav','diwali','winter']
    s = s.replace('<category android:name="android.intent.category.LAUNCHER"/>', '', 1)
    def alias(name, icon, enabled):
        return f'''
        <activity-alias
            android:name=".{name}"
            android:targetActivity=".MainActivity"
            android:enabled="{enabled}"
            android:exported="true"
            android:icon="{icon}"
            android:label="Hunt">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>'''
    block = alias('IconDefault', '@mipmap/ic_launcher', 'true') + ''.join(
        alias('Icon_' + x, '@mipmap/ic_season_' + x, 'false') for x in seasons)
    i = s.index('</activity>') + len('</activity>')
    s = s[:i] + block + s[i:]
    open(p, 'w').write(s)
PY
MAIN_KT=$(find android/app/src/main -name MainActivity.kt | head -1)
if [ -n "$MAIN_KT" ]; then
  cat > "$MAIN_KT" <<'KT'
package com.learnandearn.hunt

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val icons = listOf("Default", "kite", "basant", "holi", "baisakhi", "summer",
        "monsoon", "azadi", "utsav", "diwali", "winter")

    private fun aliasOf(n: String) = if (n == "Default") "IconDefault" else "Icon_$n"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hunt/icon").setMethodCallHandler { call, result ->
            if (call.method == "set") {
                val name = call.argument<String>("name") ?: "Default"
                if (!icons.contains(name)) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                try {
                    val pm = packageManager
                    val target = aliasOf(name)
                    pm.setComponentEnabledSetting(
                        ComponentName(this, "$packageName.$target"),
                        PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
                    for (n in icons) {
                        val a = aliasOf(n)
                        if (a != target) {
                            pm.setComponentEnabledSetting(
                                ComponentName(this, "$packageName.$a"),
                                PackageManager.COMPONENT_DISABLED_STATE_DISABLED_PLACEHOLDER, PackageManager.DONT_KILL_APP)
                        }
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("icon", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
KT
  sed -i 's/COMPONENT_DISABLED_STATE_DISABLED_PLACEHOLDER/COMPONENT_ENABLED_STATE_DISABLED/' "$MAIN_KT"
  echo "Wrote $MAIN_KT"
fi
grep -c "activity-alias" "$MANIFEST" || true

# ---- Keep the APK small ---------------------------------------------------
# The voice SDK ships x86 builds and many video/AI extensions we never use.
G=android/app/build.gradle
if [ -f "$G" ] && ! grep -q "libagora_" "$G"; then
  cat >> "$G" <<'GR'

android {
    packagingOptions {
        jniLibs {
            excludes += ['lib/x86/**', 'lib/x86_64/**', 'lib/**/libagora_*_extension.so']
        }
    }
}
GR
fi
K=android/app/build.gradle.kts
if [ -f "$K" ] && ! grep -q "libagora_" "$K"; then
  cat >> "$K" <<'KT'

android {
    packaging {
        jniLibs {
            excludes += listOf("lib/x86/**", "lib/x86_64/**", "lib/**/libagora_*_extension.so")
        }
    }
}
KT
fi
