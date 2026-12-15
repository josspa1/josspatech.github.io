param(
  [Parameter(Mandatory = $true)][string]$Locale
)
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations

$Pkg = 'com.josspatech.cts'
$Labels = @{
  es = @{ collection = @('Mi colección','Mi coleccion'); wishTab = @('Deseos'); owned = @('En posesión','En posesion'); portfolio = @('Rendimiento','Cartera','Portfolio'); home = @('Inicio'); assertPnl = 'pérdidas y ganancias|GANANCIAS|Cartera|ROI' }
  de = @{ collection = @('Meine Sammlung'); wishTab = @('Wünsche','Wunsche'); owned = @('Im Besitz'); portfolio = @('Portfolio','G&amp;V','G&V'); home = @('Startseite'); assertPnl = 'Portfolio|G&amp;V|ROI|GuV|Gewinn' }
  fr = @{ collection = @('Ma collection'); wishTab = @('Souhaits'); owned = @('Possédés','Possedes','possédés'); portfolio = @('Portefeuille','Plus/moins','Portfolio'); home = @('Accueil'); assertPnl = 'portefeuille|Portefeuille|ROI|Plus' }
  pt = @{ collection = @('Minha coleção','Minha colecao'); wishTab = @('Desejos'); owned = @('Tenho','possuídos','possuidos'); portfolio = @('Portfólio','Portfol','Lucros','Portfolio'); home = @('Início','Inicio'); assertPnl = 'portfólio|Portfólio|ROI|Lucros' }
  it = @{ collection = @('La mia collezione'); wishTab = @('Desideri'); owned = @('Posseduti'); portfolio = @('Portafoglio','P&amp;L','Portfolio'); home = @('Home'); assertPnl = 'portafoglio|Portafoglio|ROI|P&amp;L' }
  zh = @{ collection = @('我的收藏'); wishTab = @('心愿'); owned = @('已拥有'); portfolio = @('收藏盈亏','收藏组合','Portfolio'); home = @('首页'); assertPnl = '盈亏|ROI|组合|收藏' }
  hi = @{ collection = @('मेरा संग्रह'); wishTab = @('इच्छा'); owned = @('मेरे पास','आपके पास'); portfolio = @('पोर्टफ़ोलियो','पोर्टफोलियो','Portfolio'); home = @('होम'); assertPnl = 'पोर्टफ़ोलियो|पोर्टफोलियो|ROI|लाभ' }
}
if (-not $Labels.ContainsKey($Locale)) { throw "unknown locale $Locale" }
$L = $Labels[$Locale]

function Dismiss-Shade {
  # Collapse only — never KEYCODE_BACK (exits the app / opens system settings).
  adb shell service call statusbar 2 2>$null | Out-Null
  Start-Sleep -Milliseconds 300
}

function Ensure-App {
  $focus = adb shell dumpsys window 2>$null | Select-String 'mCurrentFocus'
  if ("$focus" -notmatch 'com\.josspatech\.cts') {
    Write-Output "RELAUNCH (focus=$focus)"
    adb shell am start -n "$Pkg/.MainActivity" | Out-Null
    Start-Sleep 5
  }
}

function Refresh-Ui {
  adb shell uiautomator dump /sdcard/ui.xml | Out-Null
  adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
  Get-Content "$script:Scratch\ui-live.xml" -Raw
}

function Tap-Any([string[]]$needles, [int]$minY = 0, [int]$maxY = 2796) {
  $xml = Refresh-Ui
  foreach ($label in $needles) {
    $esc = [regex]::Escape($label)
    foreach ($pat in @(
        "text=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
        "content-desc=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
        "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*text=`"[^`"]*$esc[^`"]*`"",
        "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*content-desc=`"[^`"]*$esc[^`"]*`""
      )) {
      foreach ($m in [regex]::Matches($xml, $pat)) {
        $x1 = [int]$m.Groups[1].Value; $y1 = [int]$m.Groups[2].Value
        $x2 = [int]$m.Groups[3].Value; $y2 = [int]$m.Groups[4].Value
        if ($x2 -lt $x1) { $x2 = [Math]::Min(1180, $x1 + 220) }
        $cx = [int](($x1 + $x2) / 2)
        $cy = [int](($y1 + $y2) / 2)
        if ($cy -lt $minY -or $cy -gt $maxY) { continue }
        if ($cx -lt 10 -or $cy -lt 10 -or $cx -gt 1280) { continue }
        adb shell input tap $cx $cy | Out-Null
        Write-Output "TAP $label @$cx,$cy"
        Start-Sleep 2
        return $true
      }
    }
  }
  return $false
}

function Go-Collection {
  Dismiss-Shade
  Ensure-App
  if (-not (Tap-Any $L.collection -minY 2500)) {
    adb shell input tap 484 2663 | Out-Null
    Start-Sleep 2
  }
  1..3 | ForEach-Object { adb shell input swipe 645 900 645 2100 250 | Out-Null; Start-Sleep -Milliseconds 150 }
  Start-Sleep 1
}

function Open-Portfolio {
  Go-Collection
  if (-not (Tap-Any $L.owned -minY 1150 -maxY 1400)) {
    adb shell input tap 284 1270 | Out-Null
    Start-Sleep 1
  }
  # Reset manage row to left, then nudge to reveal 4th chip (Portfolio)
  1..5 | ForEach-Object { adb shell input swipe 280 1460 1050 1460 240 | Out-Null; Start-Sleep -Milliseconds 200 }
  Start-Sleep 1
  adb shell input swipe 950 1460 580 1460 280 | Out-Null
  Start-Sleep 1
  if (Tap-Any $L.portfolio -minY 1350 -maxY 1550) { return $true }
  adb shell input swipe 950 1460 580 1460 280 | Out-Null
  Start-Sleep 1
  if (Tap-Any $L.portfolio -minY 1350 -maxY 1550) { return $true }
  # Last resort: tap approximate 4th chip center after nudge
  adb shell input tap 960 1462 | Out-Null
  Start-Sleep 2
  return $true
}

function Assert-Pnl {
  $xml = Refresh-Ui
  return [bool]($xml -match $L.assertPnl -or $xml -match 'P&amp;L Dashboard|PORTFOLIO P&amp;L|ROI')
}

function Set-AppLanguage([string]$code) {
  Dismiss-Shade
  adb shell cmd locale set-app-locales $Pkg --locales $code 2>$null | Out-Null
  adb shell am force-stop $Pkg
  Start-Sleep 1
  adb shell am start -n "$Pkg/.MainActivity" | Out-Null
  Start-Sleep 9
  Dismiss-Shade
}

Set-AppLanguage $Locale
$out = "cvc/website/$Locale"
Ensure-App

Go-Collection
Ensure-App
Save-Shot "$out/02-collection.png"

# Wish tab on collection (not the separate Wish List screen)
Go-Collection
if (-not (Tap-Any $L.wishTab -minY 1150 -maxY 1400)) {
  adb shell input tap 645 1270 | Out-Null
  Start-Sleep 2
}
Ensure-App
Save-Shot "$out/05-wish-list.png"

if (-not (Open-Portfolio)) { throw "portfolio miss $Locale" }
Start-Sleep 2
Ensure-App
$ok = Assert-Pnl
Write-Output "PNL_ASSERT=$ok"
if (-not $ok) {
  $xml = Refresh-Ui
  $clues = ([regex]::Matches($xml, 'text="([^"]{2,40})"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 20) -join ' | '
  Write-Output "PNL_CLUES $clues"
  Open-Portfolio | Out-Null
  Start-Sleep 2
  Ensure-App
}
Save-Shot "$out/04-analytics.png"
# Close portfolio sheet only if still in-app
Ensure-App
adb shell input tap 80 160 | Out-Null  # top-left back/close if present
Start-Sleep 1
Ensure-App

if (-not (Tap-Any $L.home -minY 2500)) { adb shell input tap 161 2663 | Out-Null; Start-Sleep 2 }
Ensure-App
Start-Sleep 1
Save-Shot "$out/01-home.png"

Get-ChildItem (Join-Path $script:OutRoot $out) -ErrorAction SilentlyContinue | Format-Table Name, Length
Write-Output "DONE locale=$Locale C_FREE=$([math]::Round((Get-PSDrive C).Free/1GB,2))"
