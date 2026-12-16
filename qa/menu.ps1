param([string]$Exe,[string]$Study)
$ErrorActionPreference='Stop'
if($env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Only run on disposable CI hosts'}
$root=Split-Path -Parent $Exe
if((Get-Process vlc,vlc-experiment -ErrorAction SilentlyContinue) -or !(Test-Path -LiteralPath $Study)){throw 'Must be a fresh environment with an exact study'}
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class VlcMenu {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint flags,uint x,uint y,uint button,UIntPtr extra);
 [DllImport("user32.dll")] public static extern void keybd_event(byte key,byte scan,uint flags,UIntPtr extra);
}
'@
function Send-MenuKey([byte]$vk,$target){
    $id=[uint32]0
    [void][VlcMenu]::GetWindowThreadProcessId([VlcMenu]::GetForegroundWindow(),[ref]$id)
    if($id -ne $target){throw "Different focused process $id"}
    [VlcMenu]::keybd_event($vk,0,0,[UIntPtr]::Zero)
    try {Start-Sleep -Milliseconds 80}finally{[VlcMenu]::keybd_event($vk,0,2,[UIntPtr]::Zero)}
    Start-Sleep -Milliseconds 250
}
$vlc=Start-Process -FilePath (Join-Path $root 'vlc.exe') -ArgumentList '--intf=qt --no-one-instance --ignore-config --no-qt-privacy-ask --no-metadata-network-access --no-qt-error-dialogs --no-plugins-cache --language=en' -PassThru
try{
    # A transient untitled window can appear while scanning the plugin cache.
    for($i=0;$i -lt 180;$i++){
        Start-Sleep -Milliseconds 250
        $vlc.Refresh()
        if($vlc.HasExited){throw "Player exited before startup: $($vlc.ExitCode)"}
        if(!$vlc.MainWindowHandle -or $vlc.MainWindowTitle -notmatch 'VLC media player'){continue}
        $handle=$vlc.MainWindowHandle
        Start-Sleep -Milliseconds 1200
        $vlc.Refresh()
        if($vlc.MainWindowHandle -eq $handle -and $vlc.MainWindowTitle -match 'VLC media player'){break}
    }
    if($i -ge 180){throw 'Timed out waiting for the VLC player window'}
    Write-Host "Qt title $($vlc.MainWindowTitle)"
    [void][VlcMenu]::SetForegroundWindow($vlc.MainWindowHandle)
    Start-Sleep -Milliseconds 350
    $main=[Windows.Automation.AutomationElement]::FromHandle($vlc.MainWindowHandle)
    $all=$main.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
    $all|Select-Object -First 28|ForEach-Object { Write-Host $_.Current.Name $_.Current.ControlType.ProgrammaticName $_.Current.BoundingRectangle }
    $item=$all|Where-Object {$_.Current.Name -match '^&?Flubber$' -and $_.Current.BoundingRectangle.Width -gt 0}|Select-Object -First 1
    if(!$item){throw 'Flubber menu is not accessible'}
    $box=$item.Current.BoundingRectangle
    if([VlcMenu]::GetForegroundWindow() -ne $vlc.MainWindowHandle){throw 'Qt window not active'}
    [void][VlcMenu]::SetCursorPos([int]($box.Left+$box.Width/2),[int]($box.Top+$box.Height/2))
    Start-Sleep -Milliseconds 180
    [VlcMenu]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
    [VlcMenu]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
    Start-Sleep -Milliseconds 420
    $menu=[Windows.Automation.AutomationElement]::FromHandle([VlcMenu]::GetForegroundWindow())
    $menu.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)|Select-Object -First 15|ForEach-Object {Write-Host 'Open menu' $_.Current.Name $_.Current.BoundingRectangle}
    $entry=$menu.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | Where-Object {$_.Current.Name -match '^Open Ledger experiment'} | Select-Object -First 1
    if(!$entry -or !$entry.Current.IsEnabled){throw 'Open Ledger experiment is missing or disabled'}
    $box=$entry.Current.BoundingRectangle
    if([VlcMenu]::GetForegroundWindow() -ne $vlc.MainWindowHandle -or $box.Width -le 0){throw 'Not on the Qt menu'}
    [void][VlcMenu]::SetCursorPos([int]($box.Left+$box.Width/2),[int]($box.Top+$box.Height/2))
    Start-Sleep -Milliseconds 250
    [VlcMenu]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
    Start-Sleep -Milliseconds 100
    [VlcMenu]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
    for($i=0;$i -lt 80 -and !$app;$i++){Start-Sleep -Milliseconds 180;$app=Get-Process vlc-experiment -ErrorAction SilentlyContinue}
    Write-Host "Qt launched process $($app.Id) $($app.Path)"
    if(!$app -or $app.Path -ne $Exe){
        $cur=[Windows.Automation.AutomationElement]::FromHandle([VlcMenu]::GetForegroundWindow())
        Write-Host "After command $($cur.Current.Name) $($cur.Current.ClassName)"
        $cur.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)|Select-Object -First 10|ForEach-Object {Write-Host 'After click' $_.Current.Name}
        throw 'Qt Flubber > Ledger did not launch the installed desktop runner'}
    Write-Host "Verified Qt menu launch of $($app.Path)"
    $dlg=$null
    for($i=0;$i -lt 100 -and !$dlg;$i++){
        Start-Sleep -Milliseconds 200
        $id=[uint32]0
        $fg=[VlcMenu]::GetForegroundWindow()
        [void][VlcMenu]::GetWindowThreadProcessId($fg,[ref]$id)
        if($id -ne $app.Id){continue}
        $cur=[Windows.Automation.AutomationElement]::FromHandle($fg)
        if($cur.Current.ClassName -eq '#32770' -and $cur.Current.Name -match 'Open|Select|Choose|Experiment|JSON'){$dlg=$cur}
    }
    if(!$dlg){throw "File picker not found $($cur.Current.ClassName) $($cur.Current.Name)"}
    Add-Type -AssemblyName System.Windows.Forms
    function Send-FileKeys([string]$keys) {
        if([VlcMenu]::GetForegroundWindow() -ne $fg -or $dlg.Current.ProcessId -ne $app.Id){throw 'File dialog lost focus'}
        [System.Windows.Forms.SendKeys]::SendWait($keys)
        Start-Sleep -Milliseconds 250
    }
    Start-Sleep -Milliseconds 700
    Send-FileKeys '%n'
    Send-FileKeys '^a'
    Set-Clipboard -Value $Study
    Send-FileKeys '^v'
    Write-Host "Selecting synthetic study in $($dlg.Current.Name)"
    Send-FileKeys '{ENTER}'
    Start-Sleep 2
    try {& "$PSScriptRoot/window.ps1" -Target $app.Id}finally{
        $app.Refresh()
        if(!$app.CloseMainWindow() -or !$app.WaitForExit(30000)){throw 'No clean exit'}
    }
}finally{
    $vlc.Refresh()
    if(!$vlc.HasExited -and (!$vlc.CloseMainWindow() -or !$vlc.WaitForExit(30000))){throw 'VLC did not exit cleanly'}
}
