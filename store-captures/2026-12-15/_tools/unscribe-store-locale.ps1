param([Parameter(Mandatory=$true)][string]$Locale)
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations
$Pkg = 'com.josspatech.snip'
$Activity = 'com.josspatech.snip/.MainActivity'
$Store = 'unscribe/unscribe-main'
$LangPick = @{
  es = @('Español'); de = @('Deutsch'); fr = @('Français'); pt = @('Português')
  it = @('Italiano'); zh = @('中文'); hi = @('हिन्दी'); en = @('English')
}
$LangRow = @('Language','Idioma','Sprache','Langue','Lingua','语言','भाषा')
$SettingsNeedles = @('Settings','Ajustes','Einstellungen','Réglages','Paramètres','Impostazioni','设置','सेटिंग्स','Configurações')
$ProNeedles = @('Unscribe Pro','Pro')
$CancelCard = @('What you can still cancel','Lo que aún puedes cancelar','Was du noch kündigen kannst','Ce que vous pouvez encore résilier','O que ainda dá para cancelar','Cosa puoi ancora cancellare','还能取消的','अभी भी रद्द कर सकते हो')
$ImportNeedles = @('Import a statement','Importar un extracto','Kontoauszug importieren','Importer un relevé','Importar um extrato','Importa un estratto','导入对账单','स्टेटमेंट आयात करें')
$CalNeedles = @('Calendar','Calendario','Kalender','Calendrier','Calendário','日历','कैलेंडर')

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
function Go-Home {
  1..5 | ForEach-Object { adb shell input keyevent 4 | Out-Null; Start-Sleep -Milliseconds 350 }
  Ensure-App
  Start-Sleep 1
}
function Set-InAppLanguage([string]$code) {
  Ensure-App
  $opened = $false
  foreach ($s in $SettingsNeedles) { if (Tap-Needle $s) { $opened = $true; break } }
  if (-not $opened) { adb shell input tap 1180 220 | Out-Null; Start-Sleep 2 }
  $langOk = $false
  foreach ($lr in $LangRow) { if (Tap-Needle $lr) { $langOk = $true; break } }
  if (-not $langOk) { throw "no Language row ($code)" }
  $hit = $false
  foreach ($lab in $LangPick[$code]) { if (Tap-Needle $lab) { $hit = $true; break } }
  if (-not $hit) { throw "lang pick miss $code" }
  Start-Sleep 2
  adb shell input keyevent 4 | Out-Null
  Start-Sleep 2
  Ensure-App
}

adb shell service call statusbar 2 2>$null | Out-Null
adb shell am force-stop $Pkg 2>$null | Out-Null
adb shell am start -n $Activity | Out-Null
Start-Sleep 6
Ensure-App
if ($Locale -ne 'en') { Set-InAppLanguage $Locale }

# C16 — full subscription list (home monthly)
$xml = Ui
if ($xml -notmatch 'Brightwave|Streamly|Fitsphere|\$110|110,96|US\$110') { throw "C16 home miss $Locale" }
Save-Shot "$Store/C16_$Locale.png"

# C16b — forgotten-one variant: scroll home so flagged rows dominate
adb shell input swipe 645 2200 645 900 280 | Out-Null
Start-Sleep 1
adb shell input swipe 645 2200 645 1100 280 | Out-Null
Start-Sleep 1
Save-Shot "$Store/C16b_$Locale.png"

# C17 — cancel path on Brightwave detail
Go-Home
if (-not (Tap-Needle 'Brightwave Mobile')) { if (-not (Tap-Needle 'Brightwave')) { throw "C17 sub miss $Locale" } }
Start-Sleep 2
1..3 | ForEach-Object { adb shell input swipe 645 2100 645 900 250 | Out-Null; Start-Sleep -Milliseconds 250 }
Save-Shot "$Store/C17_$Locale.png"
Go-Home

# C4 — Free first look / Pro paywall (real screen; Play Billing unavailable on emulator — note in MANIFEST)
$opened = $false
foreach ($s in $SettingsNeedles) { if (Tap-Needle $s) { $opened = $true; break } }
if (-not $opened) { adb shell input tap 1180 220 | Out-Null; Start-Sleep 2 }
$pro = $false
foreach ($p in $ProNeedles) { if (Tap-Needle $p) { $pro = $true; break } }
if (-not $pro) { throw "C4 paywall miss $Locale" }
Start-Sleep 2
Save-Shot "$Store/C4_$Locale.png"
Go-Home

# C14 — renewals ahead (Calendar)
$cal = $false
foreach ($c in $CalNeedles) { if (Tap-Needle $c) { $cal = $true; break } }
if (-not $cal) { adb shell input tap 900 220 | Out-Null; Start-Sleep 2 }
Save-Shot "$Store/C14_$Locale.png"
Go-Home

# C11 — statement in (Add → import card)
adb shell input tap 1100 2550 | Out-Null
Start-Sleep 2
# Stay on Add screen which shows statement import CTA (results-out needs a real file — capture the statement-in surface)
Save-Shot "$Store/C11_$Locale.png"

Write-Output "STORE_DONE $Locale"
