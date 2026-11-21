$ErrorActionPreference = 'Stop'
Write-Host "CPU SAMPLE"
$p = Get-Process TelexMini -ErrorAction Stop
$start = $p.TotalProcessorTime.TotalMilliseconds
Start-Sleep -Seconds 5
$p.Refresh()
$delta = $p.TotalProcessorTime.TotalMilliseconds - $start
$cores = [Environment]::ProcessorCount
Write-Host ("PID: " + $p.Id + " CPU delta ms/5s: " + [math]::Round($delta,1) + " logical cores: " + $cores + " whole-system percent: " + [math]::Round(100 * $delta / (5000 * $cores),2))
Write-Host ("Private MB: " + [math]::Round($p.PrivateMemorySize64 / 1MB,1) + " working-set MB: " + [math]::Round($p.WorkingSet64 / 1MB,1))
Write-Host "ICON DEFINITIONS"
Get-ChildItem -Filter *.cs | Select-String -Pattern "class AppIcons|Brand |Brand=>|Icon-Teal" | Select-Object -First 35 | ForEach-Object { $_.Path + ":" + $_.LineNumber + " " + $_.Line }
Write-Host "SHELL SETTINGS"
Get-ChildItem flutter_ui/windows -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'ico|rc$|CMakeLists|png' } | Select-Object -First 35 -ExpandProperty FullName
Write-Host "FLUTTER ASSET"
Get-ChildItem flutter_ui/assets -File | Select-Object -ExpandProperty FullName
