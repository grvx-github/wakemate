#!/usr/bin/env python3
"""Idempotently patches the generated android/ folder for the alarm plugin."""
import pathlib, re, sys
root = pathlib.Path(__file__).resolve().parent.parent / "android" / "app"
manifest = root / "src" / "main" / "AndroidManifest.xml"
perms = [
    "android.permission.INTERNET", "android.permission.WAKE_LOCK", "android.permission.VIBRATE",
    "android.permission.POST_NOTIFICATIONS", "android.permission.SCHEDULE_EXACT_ALARM",
    "android.permission.USE_EXACT_ALARM", "android.permission.USE_FULL_SCREEN_INTENT",
    "android.permission.RECEIVE_BOOT_COMPLETED", "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK",
]
s = manifest.read_text(encoding="utf-8")
add = "".join(f'    <uses-permission android:name="{p}"/>\n' for p in perms if p not in s)
if add:
    s = s.replace("<application", add + "    <application", 1)
if "showWhenLocked" not in s:  # lets the full-screen alarm UI appear over the lock screen
    s = s.replace("<activity", '<activity android:showWhenLocked="true" android:turnScreenOn="true"', 1)
manifest.write_text(s, encoding="utf-8")

for name in ("build.gradle.kts", "build.gradle"):
    g = root / name
    if g.exists():
        t = g.read_text(encoding="utf-8")
        new = re.sub(r"minSdk(Version)?\s*=?\s*flutter\.minSdkVersion",
                     "minSdk = 26" if name.endswith(".kts") else "minSdkVersion 26", t)
        g.write_text(new, encoding="utf-8")
print("android patched")
