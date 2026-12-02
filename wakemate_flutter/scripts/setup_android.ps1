# Windows: generates android/ and patches it for the alarm plugin. Run once from wakemate_flutter/.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$tmp = Join-Path $env:TEMP ("wm_gen_" + [guid]::NewGuid().ToString("N"))
flutter create --platforms=android --project-name wakemate --org com.wakemate $tmp | Out-Null
if (Test-Path android) { Remove-Item android -Recurse -Force }
Copy-Item (Join-Path $tmp "android") android -Recurse

$manifest = "android\app\src\main\AndroidManifest.xml"
$s = Get-Content $manifest -Raw
$perms = "INTERNET","WAKE_LOCK","VIBRATE","POST_NOTIFICATIONS","SCHEDULE_EXACT_ALARM","USE_EXACT_ALARM",
         "USE_FULL_SCREEN_INTENT","RECEIVE_BOOT_COMPLETED","FOREGROUND_SERVICE","FOREGROUND_SERVICE_MEDIA_PLAYBACK"
$add = ""
foreach ($p in $perms) {
  $name = "android.permission.$p"
  if ($s -notmatch [regex]::Escape($name)) { $add += "    <uses-permission android:name=`"$name`"/>`n" }
}
if ($add) { $s = ([regex]'<application').Replace($s, "$add    <application", 1) }
if ($s -notmatch "showWhenLocked") {
  $s = ([regex]'<activity').Replace($s, '<activity android:showWhenLocked="true" android:turnScreenOn="true"', 1)
}
Set-Content $manifest $s -NoNewline

foreach ($f in "android\app\build.gradle.kts","android\app\build.gradle") {
  if (Test-Path $f) {
    $t = Get-Content $f -Raw
    $rep = if ($f.EndsWith(".kts")) { "minSdk = 26" } else { "minSdkVersion 26" }
    $t = $t -replace 'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion', $rep
    Set-Content $f $t -NoNewline
  }
}
Write-Host "Android project ready. Next: flutter pub get; flutter run"
