# Rally Android shadow bisect. Run from c:\platform-tools:  .\shadow_test.ps1 -Apk "C:\Users\craig\Downloads\PaperRally.apk"
# Needs the phone plugged in with USB debugging allowed. Tests that the MENU survives 25 s for each combination.
param([string]$Apk = "", [int]$Seconds = 25)
$pkg = "com.paperrally.game"
$adb = ".\adb"
if ($Apk -ne "") { & $adb install -r $Apk | Out-Host }
# casters: 0 all (road/ground never cast), 1 no paper meshes, 2 no road/ground, 3 none.  shadows-on-phone: 1 cast only, 2 full.
$tests = @(
  @{name="Wind: flags off";        s=2; c=0; l=0; w=2},
  @{name="Wind: plants off";       s=2; c=0; l=0; w=3},
  @{name="Wind: car push off";     s=2; c=0; l=0; w=4}
)
$results = @()
foreach ($t in $tests) {
  & $adb shell am force-stop $pkg | Out-Null
  & $adb shell "run-as $pkg rm -f files/shadow_test_pending" | Out-Null
  & $adb shell "run-as $pkg sh -c 'echo shadows=1 >> files/settings.cfg'" | Out-Null
  & $adb shell "run-as $pkg sh -c 'echo android_shadows=$($t.s) >> files/settings.cfg'" | Out-Null
  & $adb shell "run-as $pkg sh -c 'echo android_casters=$($t.c) >> files/settings.cfg'" | Out-Null
  & $adb shell "run-as $pkg sh -c 'echo android_lean=$($t.l) >> files/settings.cfg'" | Out-Null
  & $adb shell "run-as $pkg sh -c 'echo android_nowind=$($t.w) >> files/settings.cfg'" | Out-Null
  & $adb logcat -c
  & $adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1 | Out-Null
  # The boot screen waits for a tap before it builds the menu scene, so tap it ourselves (a few taps, in case the load is slow).
  Start-Sleep -Seconds 6
  foreach ($i in 1..4) { & $adb shell input swipe 500 500 500 500 400 | Out-Null; Start-Sleep -Seconds 2 }
  Start-Sleep -Seconds $Seconds
  $pid1 = (& $adb shell pidof $pkg) -join ""
  $log = & $adb logcat -d -v time
  $fatal = $log | Select-String "Fatal signal|libllvm-qgl"
  $ok = ($pid1.Trim() -ne "") -and (-not $fatal)
  $res = if ($ok) { "SURVIVED" } else { "CRASHED" }
  Write-Host ("{0,-30} {1}" -f $t.name, $res)
  $results += ("{0,-30} {1}" -f $t.name, $res)
  if (-not $ok) { $log | Out-File -Encoding ascii ("crash_" + ($t.name -replace '[^A-Za-z0-9]','_') + ".log") }
}
# leave the phone safe: shadow test off
& $adb shell am force-stop $pkg | Out-Null
& $adb shell "run-as $pkg sh -c 'echo android_shadows=0 >> files/settings.cfg'" | Out-Null
& $adb shell "run-as $pkg sh -c 'echo android_casters=0 >> files/settings.cfg'" | Out-Null
$results | Out-File -Encoding ascii shadow_results.txt
Write-Host "`nDone. Results saved to shadow_results.txt - paste them to Claude."
