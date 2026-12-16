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
    for($i=0;$i -lt 100 -and !$vlc.MainWindowHandle;$i++){Start-Sleep -Milliseconds 200;$vlc.Refresh()}
    if(!$vlc.MainWindowHandle){throw 'VLC window missing'}
    Start-Sleep 2
    Write-Host "Qt title $($vlc.MainWindowTitle)"
    [void][VlcMenu]::SetForegroundWindow($vlc.MainWindowHandle)
    Start-Sleep -Milliseconds 350
    [VlcMenu]::keybd_event(18,0,0,[UIntPtr]::Zero)
    try{Send-MenuKey 70 $vlc.Id}finally{[VlcMenu]::keybd_event(18,0,2,[UIntPtr]::Zero)}
    Start-Sleep -Milliseconds 400
    Send-MenuKey 76 $vlc.Id
    for($i=0;$i -lt 80 -and !$app;$i++){Start-Sleep -Milliseconds 180;$app=Get-Process vlc-experiment -ErrorAction SilentlyContinue}
    if(!$app -or $app.Path -ne $Exe){throw 'Qt Flubber > Ledger did not launch the installed desktop runner'}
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
    if(!$vlc.HasExited -and (!$vlc.CloseMainWindow() -or !$vlc.WaitForExit(15000))){throw 'VLC did not exit cleanly'}
}
