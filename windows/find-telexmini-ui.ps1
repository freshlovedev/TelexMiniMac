$ErrorActionPreference='Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$root=[System.Windows.Automation.AutomationElement]::RootElement
$items=$root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
foreach($x in $items) {
 try {
   $n=$x.Current.Name
   if($n -and ($n -like '*TelexMini*' -or $n -like '*Telex Mini*')) {
    $b=$x.Current.BoundingRectangle
    Write-Host ("UI_NAME="+$n+" x="+[math]::Round($b.X)+" y="+[math]::Round($b.Y)+" w="+[math]::Round($b.Width)+" h="+[math]::Round($b.Height)+" type="+$x.Current.ControlType.ProgrammaticName)
   }
 } catch {}
}
