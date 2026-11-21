Add-Type -AssemblyName UIAutomationClient
$p=Get-Process TelexMini | Select-Object -First 1
$r=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
$all=$r.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)
foreach($e in $all){$n=$e.Current.Name;if($n -ne ''){$b=$e.Current.BoundingRectangle;Write-Output ($n+"|"+$b.X+","+ $b.Y+","+ $b.Width+","+ $b.Height)}}
