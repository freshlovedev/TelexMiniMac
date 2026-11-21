$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'test.ps1') *> (Join-Path $PSScriptRoot 'build\icon2-regression.log')
if($LASTEXITCODE -ne 0){throw 'REGRESSION FAILED'}
Write-Host 'REGRESSION_PASS'
Select-String -Path (Join-Path $PSScriptRoot 'build\icon2-regression.log') -Pattern 'Failures: 0|TSF_NATIVE_ORACLE|ORACLE cases' | Select-Object -Last 8 | ForEach-Object { Write-Host $_.Line }
