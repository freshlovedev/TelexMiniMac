Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class IconProbe3 {
 [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h,int msg,IntPtr w,IntPtr l);
}
'@
$p=Get-Process TelexMini | Select-Object -First 1
$h=$p.MainWindowHandle
foreach($kind in 0,1,2) {
 $iconHandle=[IconProbe3]::SendMessage($h,0x7F,[IntPtr]$kind,[IntPtr]::Zero)
 if($iconHandle -ne [IntPtr]::Zero) {
   $icon=[System.Drawing.Icon]::FromHandle($iconHandle)
   $bitmap=$icon.ToBitmap()
   $path=Join-Path $PSScriptRoot ("window-icon-"+$kind+".png")
   $bitmap.Save($path,[System.Drawing.Imaging.ImageFormat]::Png)
   Write-Host ("ICON_KIND="+$kind+" FILE="+$path)
 }
}
