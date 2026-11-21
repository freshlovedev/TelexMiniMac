$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$root=$PSScriptRoot
$flutterRoot = if (Test-Path (Join-Path $root 'flutter_ui')) { $root } else { Split-Path $root -Parent }
$input=Join-Path $root 'Resources\TelexMini-Brand-Icon-2.png'
$master=Join-Path $root 'Resources\TelexMini-Brand-Master.png'
$source=[System.Drawing.Bitmap]::new($input)
$dest=[System.Drawing.Bitmap]::new(1024,1024,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g=[System.Drawing.Graphics]::FromImage($dest)
$clip=[System.Drawing.Drawing2D.GraphicsPath]::new()
try {
  $g.SmoothingMode=[System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.InterpolationMode=[System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.Clear([System.Drawing.Color]::Transparent)
  $r=218; $d=2*$r
  $clip.AddArc(0,0,$d,$d,180,90)
  $clip.AddArc(1024-$d,0,$d,$d,270,90)
  $clip.AddArc(1024-$d,1024-$d,$d,$d,0,90)
  $clip.AddArc(0,1024-$d,$d,$d,90,90)
  $clip.CloseFigure()
  $g.SetClip($clip)
  $src=[System.Drawing.Rectangle]::new(124,124,1006,1006)
  $dst=[System.Drawing.Rectangle]::new(0,0,1024,1024)
  $g.DrawImage($source,$dst,$src,[System.Drawing.GraphicsUnit]::Pixel)
  $dest.Save($master,[System.Drawing.Imaging.ImageFormat]::Png)
} finally { $clip.Dispose(); $g.Dispose(); $source.Dispose(); $dest.Dispose() }
Copy-Item -LiteralPath $master -Destination (Join-Path $flutterRoot 'flutter_ui\assets\telexmini-icon.png') -Force
& (Join-Path $flutterRoot 'flutter_ui\windows\runner\make-icon.ps1') -SourcePath $master -OutputPath (Join-Path $flutterRoot 'flutter_ui\windows\runner\resources\app_icon.ico')
Write-Host ('BRAND_MASTER='+$master)
