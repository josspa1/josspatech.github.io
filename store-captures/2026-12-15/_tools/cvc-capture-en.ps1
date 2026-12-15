$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations

function Refresh-Ui {
  adb shell uiautomator dump /sdcard/ui.xml | Out-Null
  adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
  Get-Content "$script:Scratch\ui-live.xml" -Raw
}

function Tap-Label([string]$label, [switch]$Contains) {
  $xml = Refresh-Ui
  $esc = [regex]::Escape($label)
  $pats = if ($Contains) {
    @(
      "text=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "content-desc=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*text=`"[^`"]*$esc[^`"]*`"",
      "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*content-desc=`"[^`"]*$esc[^`"]*`""
    )
  } else {
    @(
      "text=`"$esc`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "content-desc=`"$esc`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*text=`"$esc`"",
      "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*content-desc=`"$esc`""
    )
  }
  foreach ($pat in $pats) {
    $m = [regex]::Match($xml, $pat)
    if ($m.Success) {
      $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
      $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
      if ($cx -lt 20 -or $cy -lt 20 -or $cx -gt 1270 -or $cy -gt 2780) { continue }
      adb shell input tap $cx $cy | Out-Null
      Write-Output "TAP $label @$cx,$cy"
      Start-Sleep 2
      return $true
    }
  }
  throw "miss $label"
}

function Ensure-Collection {
  # Prefer bottom-tab content-desc / text near bottom
  $xml = Refresh-Ui
  $m = [regex]::Match($xml, 'content-desc="[^"]*My Collection[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
  if (-not $m.Success) {
    $m = [regex]::Match($xml, 'text="My Collection"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
  }
  if ($m.Success) {
    $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
    if ($cy -gt 2400) {
      $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
      adb shell input tap $cx $cy | Out-Null
      Write-Output "TAB My Collection @$cx,$cy"
      Start-Sleep 2
      return
    }
  }
  # Fallback bottom tab center-left
  adb shell input tap 484 2663 | Out-Null
  Start-Sleep 2
}

$out = 'cvc/website/en'
adb shell am start -n com.josspatech.cts/.MainActivity | Out-Null
Start-Sleep 3

Ensure-Collection
Start-Sleep 1
Save-Shot "$out/02-collection.png"

# Wish tab on collection
Tap-Label 'Wish' -Contains
Start-Sleep 1
Save-Shot "$out/05-wish-list.png"

# Back to Owned, swipe manage row, open Portfolio P&L
Tap-Label 'Owned' -Contains
Start-Sleep 1
adb shell input swipe 1100 1460 400 1460 300 | Out-Null
Start-Sleep 1
Tap-Label 'Portfolio' -Contains
Start-Sleep 2
Save-Shot "$out/04-analytics.png"
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Home
adb shell input tap 161 2663 | Out-Null
Start-Sleep 2
Save-Shot "$out/01-home.png"

Get-ChildItem (Join-Path $script:OutRoot $out) | Format-Table Name, Length
Write-Output "C_FREE=$([math]::Round((Get-PSDrive C).Free/1GB,2))"
