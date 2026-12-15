param([Parameter(Mandatory=$true)][string]$Locale)
$ErrorActionPreference = 'Continue'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations
$Pkg = 'com.josspatech.pocketbudjet'
$LangPick = @{
  es = @('Español','Spanish','es')
  de = @('Deutsch','German','de')
  fr = @('Français','French','fr')
  pt = @('Português','Portuguese','pt')
  it = @('Italiano','Italian','it')
  zh = @('中文','Chinese','简体','zh')
  hi = @('हिन्दी','Hindi','hi')
  en = @('English','en')
}
$BudgetNeedles = @{
  en = @('Budget'); es = @('Presupuesto','Budget'); de = @('Budget'); fr = @('Budget'); pt = @('Orçamento','Budget'); it = @('Budget'); zh = @('预算','Budget'); hi = @('बजट','Budget')
}
$AssertBudget = @{
  en = 'THIS MONTH|Budget'; es = 'ESTE MES|Presupuesto|mes'; de = 'DIESER MONAT|Budget|Monat'; fr = 'CE MOIS|Budget|mois'; pt = 'ESTE MÊS|Orçamento|mês'; it = 'QUESTO MESE|Budget|mese'; zh = '本月|预算'; hi = 'इस महीने|बजट'
}
$AssertToolbox = @{
  en = 'Toolbox|Import Center'; es = 'Herramientas|Centro de importación|Importar'; de = 'Werkzeug|Import'; fr = 'Boîte|Import|outils'; pt = 'Caixa|Import|Ferrament'; it = 'Cassetta|Import|attrezzi'; zh = '工具箱|导入'; hi = 'टूलबॉक्स|आयात'
}

function Ui {
  for ($i=0; $i -lt 6; $i++) {
    adb shell uiautomator dump --compressed /sdcard/ui.xml 2>$null | Out-Null
    adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
    $xml = Get-Content "$script:Scratch\ui-live.xml" -Raw -Encoding UTF8
    if ($xml.Length -gt 3000) { return $xml }
    Start-Sleep 1
  }
  return ''
}
function Tap-Needle([string]$needle) {
  $xml = Ui
  $esc = [regex]::Escape($needle)
  foreach ($pat in @(
      "content-desc=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
      "text=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`""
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
function Dismiss-Paywall { $null = Tap-Needle 'Go back without'; $null = Tap-Needle 'Go back' }

function Set-InAppLanguage([string]$code) {
  Dismiss-Paywall
  if (-not (Tap-Needle 'Budget')) { Tap-Needle 'Presupuesto' | Out-Null }
  Start-Sleep 1
  if (-not (Tap-Needle 'Settings')) { adb shell input tap 1200 180 | Out-Null; Start-Sleep 2 }
  Start-Sleep 1
  1..3 | ForEach-Object { adb shell input swipe 645 900 645 2100 200 | Out-Null; Start-Sleep -Milliseconds 150 }
  $langRow = @('Language','Idioma','Sprache','Langue','Lingua','语言','भाषा','Idioma da app')
  $opened = $false
  foreach ($lr in $langRow) { if (Tap-Needle $lr) { $opened = $true; break } }
  if (-not $opened) { throw "no Language row" }
  Start-Sleep 1
  $hit = $false
  foreach ($lab in $LangPick[$code]) { if (Tap-Needle $lab) { $hit = $true; break } }
  if (-not $hit) { throw "lang pick miss $code" }
  Start-Sleep 3
  # Back to main if still in settings
  adb shell input tap 80 160 | Out-Null
  Start-Sleep 2
}

adb shell service call statusbar 2 2>$null | Out-Null
adb shell am start -n "$Pkg/.MainActivity" | Out-Null
Start-Sleep 6
Dismiss-Paywall
Set-InAppLanguage $Locale
Dismiss-Paywall

$out = "pbj/website/$Locale"
# Budget
$hitB = $false
foreach ($n in $BudgetNeedles[$Locale]) { if (Tap-Needle $n) { $hitB = $true; break } }
if (-not $hitB) { Tap-Needle 'Budget' | Out-Null }
Start-Sleep 2
Dismiss-Paywall
$xml = Ui
Write-Output "BUDGET_OK=$($xml -match $AssertBudget[$Locale]) clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,25})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 8) -join ' | ')"
Save-Shot "$out/03-budget-envelopes.png"

# Toolbox header button — label still often contains Toolbox even localized
if (-not (Tap-Needle 'Toolbox')) {
  if (-not (Tap-Needle 'Herramientas')) {
    if (-not (Tap-Needle 'Werkzeug')) {
      if (-not (Tap-Needle 'outils')) {
        if (-not (Tap-Needle 'Ferrament')) {
          if (-not (Tap-Needle 'attrezzi')) {
            if (-not (Tap-Needle '工具')) {
              if (-not (Tap-Needle 'टूल')) {
                adb shell input tap 1050 180 | Out-Null; Start-Sleep 2
              }
            }
          }
        }
      }
    }
  }
}
Start-Sleep 2
$xml = Ui
Write-Output "TOOLBOX_OK=$($xml -match $AssertToolbox[$Locale]) clues=$(([regex]::Matches($xml,'text=\"([^\"]{2,25})\"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -First 8) -join ' | ')"
Save-Shot "$out/01-toolbox-import-center.png"
Get-ChildItem (Join-Path $script:OutRoot $out) | Format-Table Name, Length
Write-Output "DONE $Locale"
