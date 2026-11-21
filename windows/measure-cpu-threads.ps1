$p=Get-Process TelexMini -ErrorAction Stop
$before=@{}
foreach($t in $p.Threads) { try {$before[$t.Id]=$t.TotalProcessorTime.TotalMilliseconds} catch {} }
Start-Sleep -Seconds 4
$p.Refresh()
$results=@()
foreach($t in $p.Threads) {
 try {
  if($before.ContainsKey($t.Id)) {
   $ms=$t.TotalProcessorTime.TotalMilliseconds-$before[$t.Id]
   if($ms -gt 0) { $results += [PSCustomObject]@{ThreadId=$t.Id;CPUms=[math]::Round($ms,0);State=$t.ThreadState;Priority=$t.CurrentPriority} }
  }
 } catch {}
}
$results | Sort-Object CPUms -Descending | Select-Object -First 18 | Format-Table -AutoSize
