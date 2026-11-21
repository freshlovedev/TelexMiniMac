$ErrorActionPreference='Stop'
$rows = @()
for($i=1; $i -le 6; $i++) {
  $p=Get-Process TelexMini -ErrorAction Stop
  $prev=$p.TotalProcessorTime.TotalMilliseconds
  Start-Sleep -Seconds 5
  $p.Refresh()
  $delta=$p.TotalProcessorTime.TotalMilliseconds-$prev
  $cpu=[math]::Round(100*$delta/(5000*[Environment]::ProcessorCount),3)
  $rows += [PSCustomObject]@{ Sample=$i; CpuPercent=$cpu; PrivateMB=[math]::Round($p.PrivateMemorySize64/1MB,1); WorkingMB=[math]::Round($p.WorkingSet64/1MB,1) }
}
$rows | Format-Table -AutoSize
Write-Host ("AVG_CPU_PERCENT=" + [math]::Round(($rows|Measure-Object CpuPercent -Average).Average,3))
Write-Host ("MAX_CPU_PERCENT=" + [math]::Round(($rows|Measure-Object CpuPercent -Maximum).Maximum,3))
