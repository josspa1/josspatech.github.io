param([Parameter(Mandatory=$true)][string]$Locale)
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations
$Pkg = 'com.josspatech.snip'
$Activity = 'com.josspatech.snip/.MainActivity'
$LangPick = @{
  es = @('Español'); de = @('Deutsch'); fr = @('Français'); pt = @('Português')
  it = @('Italiano'); zh = @('中文'); hi = @('हिन्दी'); en = @('English')
}
$LangRow = @('Language','Idioma','Sprache','Langue','Lingua','语言','भाषा')
$SettingsNeedles = @('Settings','Ajustes','Einstellungen','Réglages','Paramètres','Impostazioni','设置','सेटिंग्स','Configurações','Configurações')
$InsightsNeedles = @('Insights','Estadísticas','Statistiken','Aperçus','Insights','Statistiche','洞察','इनसाइट्स','Estatísticas','Análises')
# Assert home still has demo total or subscription names (names stay English in seed)
$AssertHome = '\$110\.96|110,96|Brightwave|Streamly|Fitsphere|Tunebox|Cloudnest'
$AssertYear = '\$1,?331\.52|1\.331,52|1,331\.52|a year|al año|pro Jahr|par an|por ano|all.?anno|一年|साल'
$AssertInsights = 'Insight|Categor|Estadíst|Statistik|Aperçu|Categ|洞察|श्रेण|categoria|categoria|类别'
$AssertDetail = 'Open the cancel|cancel page|Cancel|Anul|Kündig|Annul|Annull|取消|रद्द|Cancelar|Cancella|Brightwave|Streamly|Fitsphere'

function Ui {
  for ($i=0; $i -lt 8; $i++) {
    adb shell uiautomator dump --compressed /sdcard/ui.xml 2>$null | Out-Null
    adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
    if (Test-Path "$script:Scratch\ui-live.xml") {
      $xml = Get-Content "$script:Scratch\ui-live.xml" -Raw -Encoding UTF8
      if ($xml.Length -gt 2000) { return $xml }
    }
    Start-Sleep 1
  }
  return ''
}
function Tap-Needle([string]$needle) {
  $xml = Ui
  if (-not $xml) { return $false }
  $esc = [regex]::Escape($needle)
  foreach ($pat in @(
      "content-desc=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "text=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*content-desc=`"[^`"]*$esc[^`"]*`"",
      "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*text=`"[^`"]*$esc[^`"]*`""
    )) {
    foreach ($m in [regex]::Matches($xml, $pat)) {
      $cx=[int](([int]$m.Groups[1].Value+[int]$m.Groups[3].Value)/2)
      $cy=[int](([int]$m.Groups[2].Value+[int]$m.Groups[4].Value)/2)
      if ($cx -lt 5 -or $cy -lt 5) { continue }
      adb shell input tap $cx $cy | Out-Null
      Write-Output "TAP $needle @$cx,$cy"
      Start-Sleep 2
      return $true
    }
  }
  return $false
}
function Ensure-App {
  adb shell service call statusbar 2 2>$null | Out-Null
  $focus = adb shell dumpsys window 2>$null | Select-String 'mCurrentFocus'
  if ("$focus" -notmatch $Pkg) {
    adb shell am start -n $Activity | Out-Null
    Start-Sleep 4
  }
}
function Back-Home {
  # Prefer hardware back a few times then relaunch if needed
  1..4 | ForEach-Object { adb shell input keyevent 4 | Out-Null; Start-Sleep -Milliseconds 400 }
  Ensure-App
  Start-Sleep 1
  $xml = Ui
  if ($xml -notmatch $AssertHome) {
    adb shell am force-stop $Pkg | Out-Null
    adb shell am start -n $Activity | Out-Null
    Start-Sleep 5
    if ($Locale -ne 'en') { Set-InAppLanguage $Locale }
  }
}
function Set-InAppLanguage([string]$code) {
  Ensure-App
  $opened = $false
  foreach ($s in $SettingsNeedles) { if (Tap-Needle $s) { $opened = $true; break } }
  if (-not $opened) {
    # Top-right settings chip approx
    adb shell input tap 1180 220 | Out-Null
    Start-Sleep 2
  }
  Start-Sleep 1
  # Language is near top of settings
  $langOk = $false
  foreach ($lr in $LangRow) { if (Tap-Needle $lr) { $langOk = $true; break } }
  if (-not $langOk) { throw "no Language row ($code)" }
  Start-Sleep 1
  $hit = $false
  foreach ($lab in $LangPick[$code]) { if (Tap-Needle $lab) { $hit = $true; break } }
  if (-not $hit) { throw "lang pick miss $code" }
  Start-Sleep 2
  # Back to home
  adb shell input keyevent 4 | Out-Null
  Start-Sleep 2
  Ensure-App
}

adb shell service call statusbar 2 2>$null | Out-Null
adb shell am force-stop $Pkg 2>$null | Out-Null
adb shell am start -n $Activity | Out-Null
Start-Sleep 6
Ensure-App

if ($Locale -ne 'en') {
  Set-InAppLanguage $Locale
}

$out = "unscribe/website/$Locale"

# 01 home monthly
$xml = Ui
Write-Output "HOME_OK=$($xml -match $AssertHome) clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,40})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 10) -join ' | ')"
if ($xml -notmatch $AssertHome) { throw "home assert failed $Locale" }
Save-Shot "$out/01-home-monthly.png"

# 04 home yearly — tap hero total
$tapped = $false
foreach ($n in @('Tap to switch','$110.96','110,96','a month','al mes','pro Monat','par mois','por mês','al mese','每月','महीने','a year')) {
  if (Tap-Needle $n) { $tapped = $true; break }
}
if (-not $tapped) {
  # Hero panel center-ish
  adb shell input tap 645 520 | Out-Null
  Start-Sleep 2
}
$xml = Ui
Write-Output "YEAR_OK=$($xml -match $AssertYear) clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,40})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 8) -join ' | ')"
# If still monthly, tap once more
if ($xml -notmatch $AssertYear -and $xml -match 'a month|al mes|Monat|mois|mês|mese|每月|महीने') {
  adb shell input tap 645 520 | Out-Null
  Start-Sleep 2
  $xml = Ui
  Write-Output "YEAR_RETRY=$($xml -match $AssertYear)"
}
Save-Shot "$out/04-home-yearly.png"

# 03 insights
$hitI = $false
foreach ($n in $InsightsNeedles) { if (Tap-Needle $n) { $hitI = $true; break } }
if (-not $hitI) {
  # second chip from right-ish: calendar, insights, settings — insights is middle of the three on the right
  adb shell input tap 1000 220 | Out-Null
  Start-Sleep 2
}
$xml = Ui
Write-Output "INSIGHTS_OK=$($xml -match $AssertInsights) clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,40})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 10) -join ' | ')"
Save-Shot "$out/03-insights.png"
adb shell input keyevent 4 | Out-Null
Start-Sleep 2
Ensure-App

# 02 detail cancel — open Brightwave (highest / utilities)
$hitD = $false
foreach ($n in @('Brightwave Mobile','Brightwave')) { if (Tap-Needle $n) { $hitD = $true; break } }
if (-not $hitD) { throw "detail sub miss $Locale" }
Start-Sleep 2
# Scroll to cancel button
1..3 | ForEach-Object { adb shell input swipe 645 2100 645 900 250 | Out-Null; Start-Sleep -Milliseconds 300 }
$xml = Ui
Write-Output "DETAIL_OK=$($xml -match $AssertDetail) clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,50})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 12) -join ' | ')"
Save-Shot "$out/02-detail-cancel.png"

Write-Output "DONE $Locale"
