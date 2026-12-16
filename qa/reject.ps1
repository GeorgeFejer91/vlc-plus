$case=$env:REJECT_STUDY
Start-Sleep -Seconds 5
function Get-Rejection {
    $elt=Get-RunnerNode 'runner-error'
    if($elt){return ($elt.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | ForEach-Object {$_.Current.Name}) -join ' '}
}
for($i=0;$i -lt 100;$i++){
    $launch=Get-RunnerNode 'runner-launch'
    if(($launch -and $launch.Current.IsEnabled) -or (Get-Rejection)){break}
    Start-Sleep -Milliseconds 180
}
if($launch -and $launch.Current.IsEnabled -and $case -ne 'future'){
    Invoke-RunnerClick 'runner-launch'
    Invoke-RunnerClick '=Study languages'
    Invoke-RunnerClick '=en'
    Start-Sleep 2
    for($i=0;$i -lt 45 -and !(Get-Rejection);$i++){Start-Sleep -Milliseconds 200}
}
Show-RunnerView
$reason=Get-Rejection
Write-Host "Rejected $case with reason $reason"
if($case -eq 'future' -and $launch.Current.IsEnabled){throw 'Unknown mandatory field was accepted'}
if(!$reason -or $reason -match 'fresh test|test all four' -or (Get-RunnerNode 'runner-session-menu')){throw 'Missing a clear refusal'}
if((Get-RunnerNode 'runner-prepare').Current.IsEnabled){throw 'Preparation still allowed'}
