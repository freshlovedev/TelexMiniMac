Add-Type -AssemblyName System.Drawing
$icon=[System.Drawing.Icon]::ExtractAssociatedIcon((Join-Path $PSScriptRoot 'TelexMini.exe'))
if($null -eq $icon){throw 'Missing executable icon resource'}
Write-Host ("APP_ICON=" + $icon.Width + "x" + $icon.Height)
Write-Host ("EXE_BYTES=" + (Get-Item (Join-Path $PSScriptRoot 'TelexMini.exe')).Length)
$icon.Dispose()
