$ErrorActionPreference = 'Stop'
$env:Path = "C:\Users\jossp\AppData\Local\Android\Sdk\platform-tools;$env:Path"
. "$PSScriptRoot\capture-lib.ps1"
Disable-Animations

function Ui-Texts {
  adb shell uiautomator dump /sdcard/ui.xml | Out-Null
  adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
  $t = Get-Content "$script:Scratch\ui-live.xml" -Raw -ErrorAction SilentlyContinue
  if (-not $t) { return @() }
  return @(([regex]::Matches($t,'text="([^"]{1,80})"')) | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_.Trim() } | Select-Object -Unique)
}

function Assert-Screen([string]$name, [string]$pattern) {
  $joined = (Ui-Texts) -join ' | '
  if ($joined -match 'Choose a plan|Processing\.\.\.') { throw "PAYWALL blocking $name :: $joined" }
  if ($joined -notmatch $pattern) { throw "Screen assert failed for $name. Want /$pattern/ got: $joined" }
  Write-Output "OK $name"
}

function Tap-ClickableText([string]$text) {
  adb shell uiautomator dump /sdcard/ui.xml | Out-Null
  adb pull /sdcard/ui.xml "$script:Scratch\ui-live.xml" 2>$null | Out-Null
  $xml = Get-Content "$script:Scratch\ui-live.xml" -Raw
  $escaped = [regex]::Escape($text)
  $patterns = @(
    "clickable=`"true`"[^>]*text=`"$escaped`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
    "text=`"$escaped`"[^>]*clickable=`"true`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
    "clickable=`"true`"[^>]*content-desc=`"[^`"]*$escaped[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
    "content-desc=`"[^`"]*$escaped[^`"]*`"[^>]*clickable=`"true`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
    "text=`"$escaped`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`"",
    "content-desc=`"[^`"]*$escaped[^`"]*`"[^>]*bounds=`"\[(\d+),(\d+)\]\[(\d+),(\d+)\]`""
  )
  $m = $null
  foreach ($pat in $patterns) {
    $m = [regex]::Match($xml, $pat)
    if ($m.Success) { break }
  }
  if (-not $m -or -not $m.Success) { throw "Tap miss: $text" }
  $cx = [int](([int]$m.Groups[1].Value + [int]$m.Groups[3].Value)/2)
  $cy = [int](([int]$m.Groups[2].Value + [int]$m.Groups[4].Value)/2)
  adb shell input tap $cx $cy | Out-Null
  Write-Output "TAP $text @$cx,$cy"
  Start-Sleep -Seconds 2
}

# Ensure foreground
adb shell am start -n com.josspatech.handyhorology/.MainActivity | Out-Null
Start-Sleep 4
Assert-Screen 'home' 'QUICK COMMANDS|Late night collecting|Identify'

# Museum
Tap-ClickableText 'My Museum'
Start-Sleep 2
Assert-Screen 'museum' 'MY MUSEUM|Museum \(|Wish \('
Save-Shot 'hhh/website/en/02-my-museum.png'

# Open a piece row (content-desc branded)
Swipe-Up; Start-Sleep 1
$opened = $false
foreach ($piece in @('Audemars Piguet','Casio G-Shock','Grand Seiko','Hamilton','Omega','Rolex','Seiko','Tissot')) {
  try { Tap-ClickableText $piece; $opened = $true; break } catch { }
}
if (-not $opened) { throw 'Could not open any museum piece' }
Start-Sleep 2
Assert-Screen 'detail' 'Provenance|Service|Estimated|Brand|Notes|Purchase|Serial|Calibre|Omega|Seamaster|Royal Oak|G-Shock|Snowflake|Hamilton|Reference|Worth'
Save-Shot 'hhh/website/en/03-piece-detail.png'
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Identify
Tap-ClickableText 'Home'
Start-Sleep 1
Tap-ClickableText 'Identify'
Start-Sleep 3
$texts = (Ui-Texts) -join ' | '
if ($texts -match 'Google Lens|Allow access|Search with your camera') {
  adb shell input keyevent 4 | Out-Null
  Start-Sleep 1
  throw "Identify opened system Lens/picker: $texts"
}
Assert-Screen 'identify' 'Identify|Photo|Clue|Take|Gallery|Watch|Clock|Analyze|Scan'
Save-Shot 'hhh/website/en/04-ai-identify.png'
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Clockworks
Tap-ClickableText 'Home'
Start-Sleep 1
Tap-ClickableText 'Clock Repair Help'
Start-Sleep 3
Assert-Screen 'clockworks' 'Clock|Symptom|Repair|Chime|Beat|Wizard|Troubleshoot|Movement'
Save-Shot 'hhh/website/en/05-clockworks-repair.png'
adb shell input keyevent 4 | Out-Null
Start-Sleep 1

# Wish/Grail
Tap-ClickableText 'My Museum'
Start-Sleep 1
Tap-ClickableText 'Wish'
Start-Sleep 2
Assert-Screen 'wish' 'Wish|Grail|Alert|Want|Submariner|Daytona|Nautilus'
Save-Shot 'hhh/website/en/06-grail-radar.png'

Write-Output 'EN website captures OK'
Get-FileHash (Get-ChildItem 'C:\Users\jossp\Documents\GitHub\josspatech.github.io\store-captures\2026-12-15\hhh\website\en\*.png').FullName |
  Format-Table Hash, Path -AutoSize
Write-Output "C_FREE=$([math]::Round((Get-PSDrive C).Free/1GB,2))"
