Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class FG2 {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);
}
'@
$h=[FG2]::GetForegroundWindow()
$processId=0
[void][FG2]::GetWindowThreadProcessId($h,[ref]$processId)
$p=Get-Process -Id $processId -ErrorAction SilentlyContinue
Write-Output ("FOREGROUND="+$p.ProcessName+"|"+$p.Id)
Get-Content (Join-Path $env:LOCALAPPDATA 'TelexMini\preferences.ini')
