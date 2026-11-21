Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class IconProbe2 {
 [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h,int msg,IntPtr w,IntPtr l);
}
'@
$p=Get-Process TelexMini | Select-Object -First 1
$h=$p.MainWindowHandle
foreach($kind in 0,1,2) {
 $iconHandle=[IconProbe2]::SendMessage($h,0x7F,[IntPtr]$kind,[IntPtr]::Zero)
 if($iconHandle -ne [IntPtr]::Zero) {
   $icon=[System.Drawing.Icon]::FromHandle($iconHandle)
   $path=Join-Path $PSScriptRoot ("window-icon-"+$kind+".ico")
   $stream=[System.IO.File]::Create($path)
   try{$icon.Save($stream)}finally{$stream.Dispose()}
   Write-Host ("ICON_KIND="+$kind+" SIZE="+$icon.Width+"x"+$icon.Height+" FILE="+$path)
 }
}
