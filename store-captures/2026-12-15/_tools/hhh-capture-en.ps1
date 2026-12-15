$ErrorActionPreference = 'Continue'
$env:ANDROID_HOME = 'C:\Users\jossp\AppData\Local\Android\Sdk'
$env:Path = "$env:ANDROID_HOME\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations

function Ensure-Hhh {
  $focus = (adb shell dumpsys window 2>$null | Select-String 'mCurrentFocus').ToString()
  if ($focus -notmatch 'handyhorology') {
    adb shell am start -n com.josspatech.handyhorology/.MainActivity | Out-Null
    Start-Sleep -Seconds 10
  }
}

function Wait-Text([string]$pat, [int]$sec = 20) {
  $deadline = (Get-Date).AddSeconds($sec)
  while ((Get-Date) -lt $deadline) {
    $ui = Get-UiXml
    if ($ui -match $pat) { return $true }
    Start-Sleep -Seconds 1
  }
  return $false
}

function Dismiss-If-Paywall {
  $ui = Get-UiXml
  if ($ui -match 'Choose a plan|Processing') {
    Tap-Pct 0.92 0.12
    Start-Sleep 1
    adb shell input keyevent 4 | Out-Null
    Start-Sleep 1
  }
}

Ensure-Hhh
Dismiss-If-Paywall

# HOME sanity
adb shell am start -n com.josspatech.handyhorology/.MainActivity | Out-Null
Start-Sleep 3
if (-not (Wait-Text 'Home|QUICK COMMANDS|Identify' 25)) { throw 'HHH home not visible' }

# My Museum via text
if (-not (Tap-Text 'My Museum' -Contains)) { Hhh-Tab museum }
Start-Sleep 2
Dismiss-If-Paywall
if (-not (Wait-Text 'MY MUSEUM|Museum \(\d+\)|Wish \(' 20)) {
  # retry tab pct slightly higher
  Tap-Pct 0.375 0.92
  Start-Sleep 2
}
Save-Shot 'hhh/website/en/02-my-museum.png'
if (-not (Wait-Text 'MY MUSEUM|Museum \(' 5)) { Write-Output 'WARN museum text missing after shot' }

# Scroll to pieces and open one
Swipe-Up; Swipe-Up; Start-Sleep 1
# Prefer tapping a known demo brand if visible
$opened = $false
foreach ($brand in @('Omega','Rolex','Seiko','Tissot','Hamilton','Patek','Grand Seiko')) {
  if (Tap-Text $brand -Contains) { $opened = $true; break }
}
if (-not $opened) { Tap-Pct 0.3 0.62 }
Start-Sleep 2
Dismiss-If-Paywall
Save-Shot 'hhh/website/en/03-piece-detail.png'
$ui = Get-UiXml
Write-Output ("DETAIL_TEXTS=" + ((([regex]::Matches($ui,'text="([^"]{2,40})"')) | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15) -join '|'))

adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Identify from home quick command via text
if (-not (Tap-Text 'Home' -Contains)) { Hhh-Tab home }
Start-Sleep 1
if (-not (Tap-Text 'Identify')) { Tap-Pct 0.14 0.26 }
Start-Sleep 3
Dismiss-If-Paywall
# Deny/close system pickers if any
$ui = Get-UiXml
if ($ui -match 'Google Lens|Allow access|Search with your camera') {
  adb shell input keyevent 4 | Out-Null
  Start-Sleep 1
  # Try Tools hub identify instead
  if (-not (Tap-Text 'Tools' -Contains)) { Hhh-Tab tools }
  Start-Sleep 1
  Tap-Text 'Identify' -Contains | Out-Null
  Start-Sleep 2
}
Save-Shot 'hhh/website/en/04-ai-identify.png'
$ui = Get-UiXml
Write-Output ("IDENTIFY_TEXTS=" + ((([regex]::Matches($ui,'text="([^"]{2,40})"')) | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15) -join '|'))
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Clock repair
if (-not (Tap-Text 'Home' -Contains)) { Hhh-Tab home }
Start-Sleep 1
if (-not (Tap-Text 'Clock Repair Help' -Contains)) { Tap-Pct 0.62 0.26 }
Start-Sleep 3
Dismiss-If-Paywall
Save-Shot 'hhh/website/en/05-clockworks-repair.png'
$ui = Get-UiXml
Write-Output ("CLOCK_TEXTS=" + ((([regex]::Matches($ui,'text="([^"]{2,40})"')) | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15) -join '|'))
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Wish / Grail
if (-not (Tap-Text 'My Museum' -Contains)) { Hhh-Tab museum }
Start-Sleep 1
Tap-Text 'Wish' -Contains | Out-Null
Start-Sleep 1
Save-Shot 'hhh/website/en/06-grail-radar.png'
$ui = Get-UiXml
Write-Output ("WISH_TEXTS=" + ((([regex]::Matches($ui,'text="([^"]{2,40})"')) | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15) -join '|'))

# Paywall C4: open a gated feature without Pro? We injected Pro — clear cache briefly for C4 only is complex.
# Capture Glass paywall by navigating Settings > Upgrade if present
if (-not (Tap-Text 'Settings' -Contains)) { Hhh-Tab settings }
Start-Sleep 1
Swipe-Up; Swipe-Up
$openedPaywall = $false
foreach ($label in @('Upgrade to Pro','Choose a plan','Go Pro','Pro','Subscribe','Restore purchases')) {
  if (Tap-Text $label -Contains) { $openedPaywall = $true; break }
}
Start-Sleep 2
if ($openedPaywall -or ((Get-UiXml) -match 'Choose a plan')) {
  Save-Shot 'hhh/watches-main/C4_en.png'
} else {
  Write-Output 'GAP C4_en: paywall not reachable while Pro entitlement injected'
}

Get-ChildItem 'C:\Users\jossp\Documents\GitHub\josspatech.github.io\store-captures\2026-12-15\hhh' -Recurse -Filter '*.png' |
  Select-Object FullName, Length | Format-Table -AutoSize
Write-Output "C_FREE=$([math]::Round((Get-PSDrive C).Free/1GB,2))"
