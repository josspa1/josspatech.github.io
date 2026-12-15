param(
  [Parameter(Mandatory = $true)][string]$Locale,
  [string[]]$Slots = @('collection','wish','analytics','home')
)
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations
$Pkg = 'com.josspatech.cts'

$Labels = @{
  es = @{ collection = @('Mi colección'); wishTab = @('Deseos'); owned = @('En posesión','En posesion'); portfolio = @('Rendimiento de la cartera','Rendimiento'); home = @('Inicio'); pnl = 'Panel de pérdidas|GANANCIAS Y PÉRDIDAS|pérdidas y ganancias' }
  de = @{ collection = @('Meine Sammlung'); wishTab = @('Wünsche','Wunsche'); owned = @('Im Besitz'); portfolio = @('Portfolio-G&amp;V','Portfolio'); home = @('Startseite'); pnl = 'Gewinn-und-Verlust|PORTFOLIO GEWINN|Gewinn &amp; Verlust' }
  fr = @{ collection = @('Ma collection'); wishTab = @('Souhaits'); owned = @('Possédés','Possedes','possédés'); portfolio = @('Plus/moins-values','Portefeuille'); home = @('Accueil'); pnl = 'Plus/moins-values|portefeuille|Portefeuille|ROI ·' }
  pt = @{ collection = @('Minha coleção','Minha colecao'); wishTab = @('Desejos'); owned = @('Tenho'); portfolio = @('Lucros e perdas do portfólio','Portfólio','Portfol'); home = @('Início','Inicio'); pnl = 'Lucros e perdas|PORTFÓLIO|portfólio|Painel' }
  it = @{ collection = @('La mia collezione'); wishTab = @('Desideri'); owned = @('Posseduti'); portfolio = @('P&amp;L del portafoglio','Portafoglio'); home = @('Home'); pnl = 'P&amp;L del portafoglio|Dashboard|portafoglio|PORTAFOGLIO' }
  zh = @{ collection = @('我的收藏'); wishTab = @('心愿'); owned = @('已拥有'); portfolio = @('收藏盈亏'); home = @('首页'); pnl = '盈亏|收藏盈亏' }
  hi = @{ collection = @('मेरा संग्रह'); wishTab = @('इच्छा'); owned = @('मेरे पास'); portfolio = @('पोर्टफ़ोलियो लाभ-हानि','पोर्टफ़ोलियो'); home = @('होम'); pnl = 'लाभ-हानि|पोर्टफ़ोलियो लाभ' }
}
$L = $Labels[$Locale]

function Dismiss-Shade { adb shell service call statusbar 2 2>$null | Out-Null; Start-Sleep -Milliseconds 250 }
function Refresh-Ui {
  adb shell uiautomator dump /sdcard/ui.xml | Out-Null
  adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
  Get-Content "$script:Scratch\ui-live.xml" -Raw
}
function Ensure-App {
  Dismiss-Shade
  $focus = "$(adb shell dumpsys window 2>$null | Select-String 'mCurrentFocus')"
  if ($focus -notmatch 'com\.josspatech\.cts') {
    Write-Output "RELAUNCH"
    adb shell am start -n "$Pkg/.MainActivity" | Out-Null
    Start-Sleep 6
    Dismiss-Shade
  }
}
function Tap-Any([string[]]$needles, [int]$minY=0, [int]$maxY=2796) {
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
        $x1=[int]$m.Groups[1].Value; $y1=[int]$m.Groups[2].Value; $x2=[int]$m.Groups[3].Value; $y2=[int]$m.Groups[4].Value
        if ($x2 -lt $x1) { $x2 = [Math]::Min(1180, $x1+220) }
        $cx=[int](($x1+$x2)/2); $cy=[int](($y1+$y2)/2)
        if ($cy -lt $minY -or $cy -gt $maxY -or $cx -lt 10) { continue }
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
  Ensure-App
  if (-not (Tap-Any $L.collection -minY 2500)) { adb shell input tap 484 2663 | Out-Null; Start-Sleep 2 }
  1..3 | ForEach-Object { adb shell input swipe 645 900 645 2100 240 | Out-Null; Start-Sleep -Milliseconds 120 }
  Start-Sleep 1
}
function Open-Portfolio {
  Go-Collection
  if (-not (Tap-Any $L.owned -minY 1150 -maxY 1400)) { adb shell input tap 284 1270 | Out-Null; Start-Sleep 1 }
  1..5 | ForEach-Object { adb shell input swipe 280 1460 1050 1460 230 | Out-Null; Start-Sleep -Milliseconds 180 }
  Start-Sleep 1
  adb shell input swipe 950 1460 560 1460 280 | Out-Null
  Start-Sleep 1
  if (-not (Tap-Any $L.portfolio -minY 1350 -maxY 1550)) {
    adb shell input swipe 950 1460 560 1460 280 | Out-Null
    Start-Sleep 1
    if (-not (Tap-Any $L.portfolio -minY 1350 -maxY 1550)) {
      adb shell input tap 960 1462 | Out-Null
      Start-Sleep 2
    }
  }
  Start-Sleep 2
  Ensure-App
  $xml = Refresh-Ui
  if ($xml -notmatch $L.pnl) {
    Write-Output "PNL_FAIL clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,40})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15) -join ' | ')"
    return $false
  }
  Write-Output 'PNL_OK'
  return $true
}

adb shell cmd locale set-app-locales $Pkg --locales $Locale 2>$null | Out-Null
adb shell am force-stop $Pkg
Start-Sleep 1
adb shell am start -n "$Pkg/.MainActivity" | Out-Null
Start-Sleep 9
Ensure-App
$out = "cvc/website/$Locale"

if ($Slots -contains 'collection') {
  Go-Collection
  Ensure-App
  Save-Shot "$out/02-collection.png"
}
if ($Slots -contains 'wish') {
  Go-Collection
  if (-not (Tap-Any $L.wishTab -minY 1150 -maxY 1400)) { adb shell input tap 645 1270 | Out-Null; Start-Sleep 2 }
  Ensure-App
  Save-Shot "$out/05-wish-list.png"
}
if ($Slots -contains 'analytics') {
  $tries = 0
  while ($tries -lt 3) {
    $tries++
    if (Open-Portfolio) { break }
  }
  Ensure-App
  Save-Shot "$out/04-analytics.png"
}
if ($Slots -contains 'home') {
  Ensure-App
  if (-not (Tap-Any $L.home -minY 2500)) { adb shell input tap 161 2663 | Out-Null; Start-Sleep 2 }
  Ensure-App
  Save-Shot "$out/01-home.png"
}
Get-ChildItem (Join-Path $script:OutRoot $out) | Format-Table Name, Length
Write-Output "DONE $Locale slots=$($Slots -join ',') C_FREE=$([math]::Round((Get-PSDrive C).Free/1GB,2))"
