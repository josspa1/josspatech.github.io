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
$ProNeedles = @('Unscribe Pro')
$CalNeedles = @('Calendar','Calendario','Kalender','Calendrier','Calendário','日历','कैलेंडर')
$HomeAssert = @{
  en = 'a month|subscriptions'
  es = 'al mes|suscripciones'
  de = 'pro Monat|Abos'
  fr = 'par mois|abonnements'
  pt = 'por mês|assinaturas'
  it = 'al mese|abbonamenti'
  zh = '每月|订阅'
  hi = 'हर महीने|सब्सक्रिप्शन'
}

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
    Start-Sleep 5
    return $true # restarted
  }
  return $false
}
function Set-InAppLanguage([string]$code) {
  Ensure-App | Out-Null
  $opened = $false
  foreach ($s in $SettingsNeedles) { if (Tap-Needle $s) { $opened = $true; break } }
  if (-not $opened) { adb shell input tap 1180 220 | Out-Null; Start-Sleep 2 }
  foreach ($lr in $LangRow) { if (Tap-Needle $lr) { break } }
  $hit = $false
  foreach ($lab in $LangPick[$code]) { if (Tap-Needle $lab) { $hit = $true; break } }
  if (-not $hit) { throw "lang pick miss $code" }
  Start-Sleep 2
  # Single back to home — do NOT spam BACK (exits app and reseeds English)
  adb shell input keyevent 4 | Out-Null
  Start-Sleep 2
  Ensure-App | Out-Null
}
function Assert-HomeLang([string]$code) {
  $xml = Ui
  if ($xml -notmatch $HomeAssert[$code]) {
    Write-Output "LANG_DRIFT_$code — reapplying"
    Set-InAppLanguage $code
    $xml = Ui
    if ($xml -notmatch $HomeAssert[$code]) { throw "home lang assert fail $code" }
  }
}
function Soft-Back([int]$n=1) {
  1..$n | ForEach-Object {
    adb shell input keyevent 4 | Out-Null
    Start-Sleep -Milliseconds 500
  }
  $restarted = Ensure-App
  if ($restarted -and $Locale -ne 'en') { Set-InAppLanguage $Locale }
}

adb shell service call statusbar 2 2>$null | Out-Null
adb shell am force-stop $Pkg 2>$null | Out-Null
adb shell am start -n $Activity | Out-Null
Start-Sleep 6
if ($Locale -ne 'en') { Set-InAppLanguage $Locale }
Assert-HomeLang $Locale

# C17
if (-not (Tap-Needle 'Brightwave Mobile')) { if (-not (Tap-Needle 'Brightwave')) { throw "C17 miss" } }
Start-Sleep 2
1..3 | ForEach-Object { adb shell input swipe 645 2100 645 900 250 | Out-Null; Start-Sleep -Milliseconds 250 }
Save-Shot "$Store/C17_$Locale.png"
Soft-Back 1
Assert-HomeLang $Locale

# C4
$opened = $false
foreach ($s in $SettingsNeedles) { if (Tap-Needle $s) { $opened = $true; break } }
if (-not $opened) { adb shell input tap 1180 220 | Out-Null; Start-Sleep 2 }
$pro = $false
foreach ($p in $ProNeedles) { if (Tap-Needle $p) { $pro = $true; break } }
if (-not $pro) { throw "C4 miss" }
Start-Sleep 2
Save-Shot "$Store/C4_$Locale.png"
Soft-Back 2
Assert-HomeLang $Locale

# C14
$cal = $false
foreach ($c in $CalNeedles) { if (Tap-Needle $c) { $cal = $true; break } }
if (-not $cal) { adb shell input tap 900 220 | Out-Null; Start-Sleep 2 }
Save-Shot "$Store/C14_$Locale.png"
Soft-Back 1
Assert-HomeLang $Locale

# C11
adb shell input tap 1100 2550 | Out-Null
Start-Sleep 2
Save-Shot "$Store/C11_$Locale.png"

Write-Output "FIXUP_DONE $Locale"
