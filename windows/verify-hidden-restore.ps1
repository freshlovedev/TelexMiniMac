$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class Win32Hide { [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int n); }'
$p=Get-Process TelexMini | Select-Object -First 1
$h=$p.MainWindowHandle
Write-Host ("MAIN_HWND=" + $h)
[Win32Hide]::ShowWindow($h,0) | Out-Null
Start-Sleep -Milliseconds 500
Start-Process -FilePath (Join-Path $PSScriptRoot 'TelexMini.exe')
Start-Sleep -Seconds 2
Get-Process TelexMini | Select-Object Id,MainWindowTitle,Responding | Format-Table -AutoSize
