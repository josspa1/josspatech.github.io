param([Parameter(Mandatory=$true)][string]$Locale)
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations
$Pkg = 'com.josspatech.handyhorology'
$Activity = "$Pkg/.MainActivity"
$Upgrade = @{
  en = @('Upgrade to Pro'); es = @('Actualizar a Pro'); de = @('Auf Pro upgraden')
  fr = @('Passer à Pro'); pt = @('Atualizar para Pro'); it = @('Passa a Pro')
  zh = @('升级专业版'); hi = @('प्रो में अपग्रेड करें')
}
$Sample = @{
  en = @('Explore with sample','sample collection'); es = @('Explorar con colección','muestras')
  de = @('Probensammlung','Entdecken'); fr = @('collection d','échantillon'); pt = @('amostra','Explorar')
  it = @('campione','Esplora'); zh = @('示例','样本'); hi = @('नमूना')
}

function Ui {
  for ($i=0; $i -lt 5; $i++) {
    adb shell uiautomator dump --compressed /sdcard/ui.xml 2>$null | Out-Null
    adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
    if (Test-Path "$script:Scratch\ui-live.xml") {
      $xml = Get-Content "$script:Scratch\ui-live.xml" -Raw -Encoding UTF8
      if ($xml.Length -gt 1200) { return $xml }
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
      Start-Sleep 2
      return $true
    }
  }
  return $false
}

adb shell pm clear $Pkg 2>$null | Out-Null
$locTag = if ($Locale -eq 'zh') { 'zh-Hans' } else { $Locale }
adb shell cmd locale set-app-locales $Pkg --locales $locTag 2>$null | Out-Null
adb shell am start -n $Activity | Out-Null
Start-Sleep 10

# Progress through welcome / carousel / starter chooser
for ($i=0; $i -lt 10; $i++) {
  $xml = Ui
  if ($xml -match 'Upgrade to Pro|Actualizar a Pro|Auf Pro|Passer à Pro|Atualizar para Pro|Passa a Pro|升级专业版|प्रो में') { break }
  if ($xml -match 'Home|Inicio|Startseite|Accueil|Início|Casa|首页|होम|My Museum|Mi Museo') { break }
  # Prefer Skip on carousel, else bottom primary
  $acted = $false
  foreach ($t in @('Skip','Omitir','Überspringen','Passer','Pular','Ignora','跳过','छोड़ें','Ignorar')) {
    if (Tap-Needle $t) { $acted = $true; break }
  }
  if (-not $acted) {
    foreach ($t in $Sample[$Locale]) { if (Tap-Needle $t) { $acted = $true; break } }
  }
  if (-not $acted) {
    foreach ($t in @('Continue','Continuar','Weiter','Continuer','Continua','继续','जारी','Continuar')) {
      if (Tap-Needle $t) { $acted = $true; break }
    }
  }
  if (-not $acted) { Tap-Pct 0.5 0.90 }
  Start-Sleep 2
}

# Settings tab
$settings = $false
foreach ($s in @('Settings','Ajustes','Einstellungen','Réglages','Paramètres','Impostazioni','设置','सेटिंग्स','Configurações')) {
  if (Tap-Needle $s) { $settings = $true; break }
}
if (-not $settings) { Tap-Pct 0.875 0.95 }
Start-Sleep 2
1..5 | ForEach-Object { adb shell input swipe 645 900 645 2200 180 | Out-Null; Start-Sleep -Milliseconds 100 }
$hit = $false
foreach ($p in $Upgrade[$Locale]) { if (Tap-Needle $p) { $hit = $true; break } }
if (-not $hit) { foreach ($p in @('Upgrade to Pro','Pro')) { if (Tap-Needle $p) { $hit = $true; break } } }
if (-not $hit) {
  $xml = Ui
  Write-Output "FAIL_CLUES=$(([regex]::Matches($xml,'text=\"([^\"]{2,50})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 15) -join ' | ')"
  throw "no paywall $Locale"
}
Start-Sleep 3
Save-Shot "hhh/watches-main/C4_$Locale.png"
if ($Locale -in @('en','de','fr','es','it')) {
  Copy-Item (Join-Path $script:OutRoot "hhh\watches-main\C4_$Locale.png") (Join-Path $script:OutRoot "hhh\clocks\C4_$Locale.png") -Force
}
Write-Output "HHH_C4_DONE $Locale"
