$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$flutterRoot = if (Test-Path (Join-Path $root 'flutter_ui')) { $root } else { Split-Path $root -Parent }
$source = Join-Path $root 'Resources\TelexMini-Brand-Icon-2.png'
if(-not (Test-Path -LiteralPath $source)) { throw 'Missing selected TelexMini brand source' }
Copy-Item -LiteralPath $source -Destination (Join-Path $flutterRoot 'flutter_ui\assets\telexmini-icon.png') -Force
$ico = Join-Path $flutterRoot 'flutter_ui\windows\runner\resources\app_icon.ico'
& (Join-Path $flutterRoot 'flutter_ui\windows\runner\make-icon.ps1') -SourcePath $source -OutputPath $ico
if(-not(Test-Path $ico)) {throw 'Flutter ICO was not generated'}
Write-Host ('WINDOWS_BRAND_SOURCE=' + $source)
Write-Host ('WINDOWS_FLUTTER_ICO=' + $ico)
