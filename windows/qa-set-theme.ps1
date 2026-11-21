$path=Join-Path $env:LOCALAPPDATA 'TelexMini\preferences.ini'
$backup=Join-Path $env:TEMP 'TelexMini-UX-test-backup.ini'
Copy-Item -LiteralPath $path -Destination $backup -Force
$lines=@()
if(Test-Path $path){$lines=Get-Content -LiteralPath $path}
$lines=@($lines | Where-Object {$_ -notmatch '^(DarkTheme|UILanguage)='})
$lines+='DarkTheme=true'
$lines+='UILanguage=en'
Set-Content -LiteralPath $path -Value $lines -Encoding UTF8
Write-Host 'TEMP_THEME_LANGUAGE_SET'
