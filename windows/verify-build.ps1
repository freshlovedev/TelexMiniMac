$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$exe = Join-Path $PSScriptRoot 'TelexMini.exe'
$icon = [System.Drawing.Icon]::ExtractAssociatedIcon($exe)
Write-Host ("EXE_ICON=" + $icon.Width + "x" + $icon.Height)
Get-Item -LiteralPath $exe | Select-Object Name,Length,LastWriteTime
Get-Process TelexMini -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Process -FilePath $exe
Start-Sleep -Seconds 2
Get-Process TelexMini | Select-Object Id,MainWindowTitle,Responding,Path | Format-Table -AutoSize
