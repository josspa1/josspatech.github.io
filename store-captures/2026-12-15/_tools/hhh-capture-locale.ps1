param(
  [Parameter(Mandatory = $true)][string]$Locale,
  [string]$LangLabel = ''
)
# Capture HHH website slots for one app language (film build). Locale e.g. es, de, fr.
$ErrorActionPreference = 'Stop'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations

function Ui {
  adb shell uiautomator dump /sdcard/ui.xml | Out-Null
  adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
  Get-Content "$script:Scratch\ui-live.xml" -Raw
}

function Tap-Desc([string]$needle) {
  $xml = Ui
  $esc = [regex]::Escape($needle)
  $m = [regex]::Match($xml, "content-desc=`"[^`"]*$esc[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"")
  if (-not $m.Success) {
    $m = [regex]::Match($xml, "bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"[^>]*content-desc=`"[^`"]*$esc[^`"]*`"" )
  }
  if (-not $m.Success) {
    $m = [regex]::Match($xml, "text=`"$esc`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"")
  }
  if (-not $m.Success) { throw "tap miss $needle" }
  $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value) / 2)
  $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value) / 2)
  adb shell input tap $cx $cy | Out-Null
  Start-Sleep 2
}

function Set-AppLanguage([string]$code) {
  # Prefer in-app language settings; also set per-app locales
  adb shell cmd locale set-app-locales com.josspatech.handyhorology --locales $code 2>$null | Out-Null
  adb shell am force-stop com.josspatech.handyhorology
  Start-Sleep 1
  adb shell am start -n com.josspatech.handyhorology/.MainActivity | Out-Null
  Start-Sleep 10
  # Try Settings > Language for app-level i18n (overrides device)
  try {
    Tap-Desc 'Settings'
    Start-Sleep 1
    1..4 | ForEach-Object { Swipe-Up }
    Start-Sleep 1
    $xml = Ui
    if ($xml -match 'Language|Idioma|Sprache|Langue|Lingua|Idioma|语言|भाषा') {
      foreach ($lab in @('Language','Idioma','Sprache','Langue','Lingua','语言','भाषा')) {
        try { Tap-Desc $lab; break } catch {}
      }
      Start-Sleep 1
      # Tap locale row — map codes to common labels
      $labels = @{
        es = @('Español','Spanish','es')
        de = @('Deutsch','German','de')
        fr = @('Français','French','fr')
        pt = @('Português','Portuguese','pt')
        it = @('Italiano','Italian','it')
        zh = @('中文','Chinese','简体','zh')
        hi = @('हिन्दी','Hindi','hi')
        en = @('English','en')
      }
      foreach ($lab in $labels[$code]) {
        try { Tap-Desc $lab; break } catch {}
      }
      Start-Sleep 2
    }
  } catch {
    Write-Output "lang-nav soft-fail: $_"
  }
  adb shell am start -n com.josspatech.handyhorology/.MainActivity | Out-Null
  Start-Sleep 4
}

Set-AppLanguage $Locale
$out = "hhh/website/$Locale"

# Museum
try { Tap-Desc 'My Museum' } catch { Tap-Pct 0.375 0.95 }
Start-Sleep 2
Save-Shot "$out/02-my-museum.png"

# Detail
1..2 | ForEach-Object { Swipe-Up }
Start-Sleep 1
$opened = $false
foreach ($p in @('Audemars','Casio','Grand Seiko','Omega','Rolex','Seiko','Hamilton')) {
  try { Tap-Desc $p; $opened = $true; break } catch {}
}
if (-not $opened) { Tap-Pct 0.5 0.55 }
Start-Sleep 2
Save-Shot "$out/03-piece-detail.png"
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Identify
try { Tap-Desc 'Home' } catch { Tap-Pct 0.125 0.95 }
Start-Sleep 1
try { Tap-Desc 'Identify' } catch { Tap-Pct 0.14 0.26 }
Start-Sleep 2
Save-Shot "$out/04-ai-identify.png"
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Clockworks
try { Tap-Desc 'Home' } catch { Tap-Pct 0.125 0.95 }
Start-Sleep 1
try { Tap-Desc 'Clock Repair' } catch { try { Tap-Desc 'Repair' } catch { Tap-Pct 0.62 0.26 } }
Start-Sleep 2
Save-Shot "$out/05-clockworks-repair.png"
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Wish
try { Tap-Desc 'My Museum' } catch { Tap-Pct 0.375 0.95 }
Start-Sleep 1
1..5 | ForEach-Object { adb shell input swipe 645 900 645 2200 250 | Out-Null; Start-Sleep -Milliseconds 250 }
adb shell input tap 645 1530 | Out-Null
Start-Sleep 2
Save-Shot "$out/06-grail-radar.png"

Write-Output "DONE locale=$Locale"
Get-ChildItem (Join-Path $script:OutRoot $out) | Format-Table Name,Length
