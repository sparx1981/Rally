# Rally Timberline dirt-sector diagnosis (5 short runs, ~3 minutes): c:\platform-tools> powershell -ExecutionPolicy Bypass -File .\patch_diag.ps1 -Apk "C:\Users\craig\Downloads\PaperRally.apk"
# Run from c:\platform-tools:
#   powershell -ExecutionPolicy Bypass -File .\stage_survey.ps1 -Apk "C:\Users\craig\Downloads\PaperRally.apk"
# Options:
#   -Tiers "low+medium+high+ultra"   which quality presets to run (default all four; e.g. "high" for one)
#   -Secs 20                         seconds of autopilot driving per run (default 20)
#   -From 0 -To 113                  stage range (indexes; default all 114 stages)
#   -Resume                          carry on an interrupted survey instead of starting a new one
# Each run: loads a stage at its own time of day and weather, the autopilot drives, and the game records frame rate,
# 1% low, worst frame, hitches, memory, draw calls, stalls and a screenshot. If the game crashes the script relaunches
# it and the survey carries on with the next run (the crash is recorded). Results land in a survey_<time> folder.
param(
  [string]$Apk = "",
  [string]$Tiers = "low+medium+high+ultra",
  [int]$Secs = 20,
  [int]$From = 0,
  [int]$To = 113,
  [switch]$Resume,
  [int]$StallMinutes = 12
)
$pkg = "com.paperrally.game"
$adb = ".\adb"
$stamp = Get-Date -Format "yyyyMMdd_HHmm"
$out = "survey_$stamp"
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-Item -ItemType Directory -Force -Path "$out\shots" | Out-Null

function Run-As([string]$cmd) { & $adb shell "run-as $pkg sh -c '$cmd'" 2>$null }

function Start-Game {
  & $adb shell input keyevent KEYCODE_WAKEUP | Out-Null
  & $adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1 | Out-Null
  Start-Sleep -Seconds 6
  # The boot screen waits for a held press (an instant tap is missed between frames).
  foreach ($i in 1..4) { & $adb shell input swipe 500 500 500 500 400 | Out-Null; Start-Sleep -Seconds 2 }
}

function Get-State {
  $txt = (Run-As "cat files/autotest.json") -join ""
  $active = $null; $idx = -1
  if ($txt -match '"active":\s*(true|false)') { $active = ($Matches[1] -eq "true") }
  if ($txt -match '"idx":\s*(\d+)') { $idx = [int]$Matches[1] }
  return @{ active = $active; idx = $idx; text = $txt }
}

if ($Apk -ne "") { & $adb install -r $Apk | Out-Host }
& $adb shell svc power stayon true | Out-Null   # keep the screen on while plugged in

$tierCount = ($Tiers -split "\+").Count
$expected = 30

if (-not $Resume) {
  & $adb shell am force-stop $pkg | Out-Null
  Run-As "rm -rf files/autotest.json files/autotest_report.txt files/autotest_shots files/autotest_crash_*.log files/autotest_request.txt"
  $req = "patchdiag2"
  Run-As "echo $req > files/autotest_request.txt"
  Write-Host "Survey requested: $req  ($expected runs, roughly $([math]::Round($expected * ($Secs + 14) / 3600.0, 1)) hours)"
  Start-Game
} else {
  & $adb shell am force-stop $pkg | Out-Null
  Start-Game
}

$crashes = 0
$lastIdx = -2
$lastProgress = Get-Date
$started = Get-Date
while ($true) {
  Start-Sleep -Seconds 20
  $st = Get-State
  $running = ((& $adb shell pidof $pkg) -join "").Trim() -ne ""
  if ($st.active -eq $false) { break }
  if ($st.idx -ne $lastIdx) {
    $lastIdx = $st.idx; $lastProgress = Get-Date
    $mins = [math]::Round(((Get-Date) - $started).TotalMinutes, 0)
    Write-Host ("{0}  run {1} of about {2}   crashes so far: {3}   ({4} min)" -f (Get-Date -Format "HH:mm:ss"), $st.idx, $expected, $crashes, $mins)
  }
  $stalled = (((Get-Date) - $lastProgress).TotalMinutes -gt $StallMinutes)
  if (-not $running -or $stalled) {
    $crashes++
    $why = if ($running) { "no progress for $StallMinutes min" } else { "game not running" }
    Write-Host ("  -> {0} at run {1}; recording and relaunching" -f $why, $st.idx)
    & $adb logcat -b crash -d -v time 2>$null | Out-File -Encoding ascii ("{0}\crash_{1}_run{2}.log" -f $out, $crashes, $st.idx)
    & $adb logcat -c
    & $adb shell am force-stop $pkg | Out-Null
    Start-Sleep -Seconds 3
    Start-Game
    $lastProgress = Get-Date
  }
}

Write-Host "`nSurvey finished. Collecting results..."
(Run-As "cat files/autotest_report.txt") | Out-File -Encoding ascii "$out\report.txt"
(Run-As "cat files/autotest.json") | Out-File -Encoding ascii "$out\state.json"
$crashLogs = (Run-As "ls files") | Where-Object { $_ -match "^autotest_crash_" }
foreach ($c in $crashLogs) { (Run-As "cat files/$c") | Out-File -Encoding ascii "$out\$c" }
$shots = (Run-As "ls files/autotest_shots") | Where-Object { $_ -match "\.jpg$" }
$n = 0
foreach ($f in $shots) {
  $f = $f.Trim()
  cmd /c ".\adb exec-out run-as $pkg cat files/autotest_shots/$f > `"$out\shots\$f`""
  $n++
}
Write-Host "Report: $out\report.txt   Screenshots: $n   Game crashes during the survey: $crashes"
Write-Host "Send me report.txt (and the shots folder and any crash_*.log files, zipped if easier)."
& $adb shell svc power stayon false | Out-Null
