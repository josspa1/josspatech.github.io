# Job 16 capture helpers — 1290x2796 StoreCapture emulator
$ErrorActionPreference = 'Continue'
$script:Adb = if ($env:ANDROID_HOME) { Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe' } else { 'adb' }
$script:W = 1290
$script:H = 2796
$script:OutRoot = 'C:\Users\jossp\Documents\GitHub\josspatech.github.io\store-captures\2026-12-15'
$script:Scratch = Join-Path $script:OutRoot '_scratch'

function Invoke-Adb { param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Args) & $script:Adb @Args }

function Disable-Animations {
  Invoke-Adb shell settings put global window_animation_scale 0
  Invoke-Adb shell settings put global transition_animation_scale 0
  Invoke-Adb shell settings put global animator_duration_scale 0
}

function Tap-Pct([double]$xp, [double]$yp) {
  $x = [int]($script:W * $xp)
  $y = [int]($script:H * $yp)
  Invoke-Adb shell input tap $x $y | Out-Null
  Start-Sleep -Milliseconds 700
}

function Tap-XY([int]$x, [int]$y) {
  Invoke-Adb shell input tap $x $y | Out-Null
  Start-Sleep -Milliseconds 700
}

function Swipe-Up {
  Invoke-Adb shell input swipe 645 2200 645 900 300 | Out-Null
  Start-Sleep -Milliseconds 500
}

function Get-UiXml {
  $remote = '/sdcard/job16-ui.xml'
  Invoke-Adb shell rm $remote 2>$null | Out-Null
  $null = Invoke-Adb shell uiautomator dump --compressed $remote 2>&1
  $local = Join-Path $script:Scratch 'ui-latest.xml'
  Invoke-Adb pull $remote $local 2>$null | Out-Null
  if (Test-Path $local) { return Get-Content $local -Raw -ErrorAction SilentlyContinue }
  return ''
}

function Tap-Text([string]$text, [switch]$Contains) {
  $ui = Get-UiXml
  if (-not $ui) { Write-Output "NO_UI for $text"; return $false }
  if ($Contains) {
    $pat = "text=`"([^`"]*$([regex]::Escape($text))[^`"]*)`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`""
    $m = [regex]::Match($ui, $pat)
    if (-not $m.Success) { Write-Output "NOT_FOUND~$text"; return $false }
    $cx = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
    $cy = [int](([int]$m.Groups[3].Value + [int]$m.Groups[5].Value) / 2)
  } else {
    $pat = "text=`"$([regex]::Escape($text))`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`""
    $m = [regex]::Match($ui, $pat)
    if (-not $m.Success) {
      # attribute order sometimes has bounds before text
      $pat2 = "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*text=`"$([regex]::Escape($text))`""
      $m = [regex]::Match($ui, $pat2)
      if (-not $m.Success) { Write-Output "NOT_FOUND=$text"; return $false }
      $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
      $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
      Tap-XY $cx $cy
      Write-Output "TAP=$text@$cx,$cy"
      return $true
    }
    $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
    $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
  }
  Tap-XY $cx $cy
  Write-Output "TAP=$text@$cx,$cy"
  return $true
}

function Save-Shot([string]$relPath) {
  $full = Join-Path $script:OutRoot $relPath
  $dir = Split-Path $full -Parent
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $stamp = Get-Date -Format 'HHmmssfff'
  $remote = "/sdcard/job16-$stamp.png"
  Invoke-Adb shell rm -f $remote 2>$null | Out-Null
  Invoke-Adb shell screencap -p $remote | Out-Null
  Start-Sleep -Milliseconds 400
  if (Test-Path $full) { Remove-Item $full -Force }
  $pullOut = Invoke-Adb pull $remote $full 2>&1 | Out-String
  Invoke-Adb shell rm -f $remote 2>$null | Out-Null
  if (-not (Test-Path $full) -or (Get-Item $full).Length -lt 1000) {
    cmd /c "adb exec-out screencap -p > `"$full`""
  }
  if (-not (Test-Path $full) -or (Get-Item $full).Length -lt 1000) {
    throw "pull failed $relPath :: $pullOut"
  }
  Add-Type -AssemblyName System.Drawing
  $img = [System.Drawing.Image]::FromFile((Resolve-Path $full))
  $w = $img.Width; $h = $img.Height
  $img.Dispose()
  $len = (Get-Item $full).Length
  Write-Output "SHOT $relPath ${w}x${h} ${len}b"
  if ($w -ne 1290 -or $h -ne 2796) { Write-Output "WARN_SIZE $relPath" }
  return $full
}

function Set-AppLocales([string]$pkg, [string]$locale) {
  # Android 13+ per-app locales; empty resets
  Invoke-Adb shell cmd locale set-app-locales $pkg --locales $locale 2>$null | Out-Null
}

# Bottom tabs for HHH (4 equal) — y near bottom chrome
function Hhh-Tab([string]$name) {
  switch ($name) {
    'home' { Tap-Pct 0.125 0.945 }
    'museum' { Tap-Pct 0.375 0.945 }
    'tools' { Tap-Pct 0.625 0.945 }
    'settings' { Tap-Pct 0.875 0.945 }
  }
  Start-Sleep -Seconds 1
}
