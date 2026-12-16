param([int]$Target,[string]$Study)
$ErrorActionPreference='Stop'
if($env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Only run on disposable CI hosts'}
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$p=Get-Process -Id $Target
if ($p.Name -notin 'vlc-experiment','affect-runner'){throw 'Unexpected application'}
for($i=0;$i -lt 100 -and !$p.MainWindowHandle;$i++){Start-Sleep -Milliseconds 150;$p.Refresh()}
$win=[Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class Pointer {
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hwnd);
 [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr hwnd,IntPtr hdc);
 [DllImport("gdi32.dll")] public static extern int GetPixel(IntPtr dc,int x,int y);
 [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr dc);
 [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleBitmap(IntPtr dc,int w,int h);
 [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr dc,IntPtr obj);
 [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr obj);
 [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr dc);
 [DllImport("gdi32.dll")] public static extern bool BitBlt(IntPtr dest,int x,int y,int w,int h,IntPtr source,int sx,int sy,uint op);
 public static int CountNeutral(int w,int h) {
   IntPtr src=GetDC(IntPtr.Zero),dc=CreateCompatibleDC(src),bmp=CreateCompatibleBitmap(src,w,h),orig=SelectObject(dc,bmp);
   BitBlt(dc,0,0,w,h,src,0,0,0xCC0020);
   try {
     // Four saved corner colors average to #30c040. At fixed saturation 0.4,
     // the neutral fill rounds to RGB(115,192,123), quite distinct from the grey base.
     int count=0;
     for(int y=h/2;y<h;y+=2)for(int x=w/2-110;x<w/2+110;x+=2){
        int c=GetPixel(dc,x,y);
        if(Math.Abs((c&255)-115)<=2 && Math.Abs(((c>>8)&255)-192)<=2 && Math.Abs(((c>>16)&255)-123)<=2)count++;
     }
     return count;
   }finally{SelectObject(dc,orig);DeleteObject(bmp);DeleteDC(dc);ReleaseDC(IntPtr.Zero,src);}
 }
 public static string Observe(int w,int h) {
   IntPtr src=GetDC(IntPtr.Zero),dc=CreateCompatibleDC(src),bmp=CreateCompatibleBitmap(src,w,h),orig=SelectObject(dc,bmp);
   BitBlt(dc,0,0,w,h,src,0,0,0xCC0020);
   try {
     int x=w/2,y=(int)(h*0.3);
     int c=GetPixel(dc,x,y);
     bool red=(c&255)>160 && ((c>>16)&255)<70;
     bool blue=(c&255)<70 && ((c>>16)&255)>160;
     if(!red && !blue)return "no video "+c;
     int l=x,r=x,t=y,b=y;
     while(l>0 && GetPixel(dc,l-1,y)==c)l--;
     while(r<w-1 && GetPixel(dc,r+1,y)==c)r++;
     while(t>0 && GetPixel(dc,x,t-1)==c)t--;
     while(b<h-1 && GetPixel(dc,x,b+1)==c)b++;
     return (red?"red":"blue")+" "+(r-l+1)+"x"+(b-t+1)+" at "+l+","+t;
   }finally{ SelectObject(dc,orig);DeleteObject(bmp);DeleteDC(dc);ReleaseDC(IntPtr.Zero,src); }
 }
 [DllImport("user32.dll")] public static extern void mouse_event(uint flags,uint x,uint y,uint button,UIntPtr extra);
}
'@
function Invoke-ClickNode($elt){
    [void][Pointer]::SetForegroundWindow($p.MainWindowHandle)
    try{$elt.GetCurrentPattern([Windows.Automation.ScrollItemPattern]::Pattern).ScrollIntoView()}catch{}
    Start-Sleep -Milliseconds 150
    $b=$elt.Current.BoundingRectangle
    if([Pointer]::GetForegroundWindow() -ne $p.MainWindowHandle -or $b.Width -lt 1 -or $b.Height -lt 1){throw "Missing focused window or control geometry $b"}
    if(![Pointer]::SetCursorPos([int]($b.Left+$b.Width/2),[int]($b.Top+$b.Height/2))){throw 'Cursor movement failed'}
    Start-Sleep -Milliseconds 80
    [Pointer]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
    [Pointer]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
}
function Get-RunnerNode($key) {
    $name=$key.StartsWith('=')
    $prop=if($name){[Windows.Automation.AutomationElement]::NameProperty}else{[Windows.Automation.AutomationElement]::AutomationIdProperty}
    $cond=[Windows.Automation.PropertyCondition]::new($prop,$key.TrimStart('='))
    $win.FindFirst([Windows.Automation.TreeScope]::Descendants,$cond)
}
function Show-RunnerView {
    $win.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition) | ForEach-Object {
        $el=$_.Current
        if($el.Name -or $el.AutomationId){ "$($el.AutomationId) $($el.Name) $($el.IsEnabled)" }
    }| Select-Object -Last 46 | Write-Host
}
function Wait-RunnerControl($key,$seconds=20){
    $until=(Get-Date).AddSeconds($seconds)
    do{
        $node=Get-RunnerNode $key
        if($node -and $node.Current.IsEnabled){return $node}
        Start-Sleep -Milliseconds 180
    }while((Get-Date) -lt $until)
    throw "Unavailable control $key"
}
function Invoke-RunnerClick($key){
    $node=Wait-RunnerControl $key
    Write-Host "Invoke $key $($node.Current.Name)"
    Invoke-ClickNode $node
    Start-Sleep -Milliseconds 350
}
function Close-RunnerDialog {
    $close=$win.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)|Where-Object {$_.Current.ControlType.ProgrammaticName -eq 'ControlType.Button' -and $_.Current.Name -match '^(Done|Close|Return to experiment)$'}|Select-Object -First 1
    if(!$close){throw 'Close button missing'}
    Invoke-ClickNode $close
    Start-Sleep -Milliseconds 350
}
try{
    if($Study){
        Invoke-RunnerClick 'runner-open'
        $app=$p
    $dlg=$null
    for($i=0;$i -lt 100 -and !$dlg;$i++){
        Start-Sleep -Milliseconds 200
        $id=[uint32]0
        $fg=[Pointer]::GetForegroundWindow()
        [void][Pointer]::GetWindowThreadProcessId($fg,[ref]$id)
        if($id -ne $app.Id){continue}
        $cur=[Windows.Automation.AutomationElement]::FromHandle($fg)
        if($cur.Current.ClassName -eq '#32770' -and $cur.Current.Name -match 'Open|Select|Choose|Experiment|JSON'){$dlg=$cur}
    }
    if(!$dlg){throw "File picker not found $($cur.Current.ClassName) $($cur.Current.Name)"}
    Add-Type -AssemblyName System.Windows.Forms
    function Send-FileKeys([string]$keys) {
        if([Pointer]::GetForegroundWindow() -ne $fg -or $dlg.Current.ProcessId -ne $app.Id){throw 'File dialog lost focus'}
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

    }
    if($env:REJECT_STUDY){
        & "$PSScriptRoot/reject.ps1"
        return
    }
    $variant=Wait-RunnerControl 'runner-variant-button'
    if($variant.Current.Name -notmatch 'Repeated and interval edges'){throw 'Wrong selection'}
    Write-Host $variant.Current.Name
    Invoke-RunnerClick 'runner-settings'
    Invoke-RunnerClick 'runner-record-start'
    $null=Wait-RunnerControl 'runner-record-stop'
    Close-RunnerDialog
    Invoke-RunnerClick 'runner-launch'
    Invoke-RunnerClick '=Study languages'
    Invoke-RunnerClick '=en'
    $null=Wait-RunnerControl 'runner-preparation-settings' 60
    Start-Sleep 2
    Show-RunnerView
    Invoke-RunnerClick 'runner-preparation-settings'
    Invoke-RunnerClick 'runner-test'
    & "$PSScriptRoot/key.ps1" -Target $Target -Keys '38,39,40,37'
    Start-Sleep 1
    Show-RunnerView
    Close-RunnerDialog
    Invoke-RunnerClick 'runner-prepare'
    $until=(Get-Date).AddSeconds(55)
    $forms=0;$paused=$false;$lastTap=(Get-Date).AddSeconds(-15);$last=''
    while((Get-Date) -lt $until){
        $elements=$win.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
        $labels=@($elements|ForEach-Object {$_.Current.Name}|Where-Object {$_})
        $view=($labels -join ' | ')
        if($view -ne $last){Write-Host $view.Substring(0,[Math]::Min(390,$view.Length));$last=$view}
        if($forms -gt 3){throw "Repeated navigation"}
        if($view -match 'Run complete|attempt completed|experiment complete|Session complete|Thank you|Experiment finished' -or ($forms -ge 3 -and (Get-RunnerNode 'runner-launch'))){break}
        if($view -match 'Fictitious survey|Provide details|Details angeben'){
            if($view -match '0 / 1 answered'){
                Invoke-RunnerClick '=No'
                Show-RunnerView
                continue
            }
            $button=$elements | Where-Object {$_.Current.ControlType.ProgrammaticName -eq 'ControlType.Button' -and $_.Current.Name -match '^(Complete|Finish|Next|Done|Submit)$'}| Select-Object -First 1
            if($button){
                Invoke-ClickNode $button
                $forms++;Start-Sleep -Milliseconds 650;continue
            }
        }
        if(($view -match 'Recipe feedback|Video|Session controls') -and ((Get-Date)-$lastTap).TotalSeconds -gt 1.1){
            if($view -match '(2D Grid|Responsive Face|Classic Flubber) design preview'){
                Add-Content -Path renderer.txt -Value $Matches[1]
            }
            $box=$win.Current.BoundingRectangle
            if([Pointer]::GetForegroundWindow() -ne $p.MainWindowHandle){throw 'Lost focus'}
            $frame=[Pointer]::Observe($box.Width,$box.Height)
            Write-Host "Frame observed $frame in $box"
            Add-Content -Path frames.txt -Value "$frame in $box"
            if($frame.StartsWith('no video')){ Start-Sleep -Milliseconds 250;continue }
            if(!$paused -and $env:RENDERER -eq 'flubber'){
                for($i=0;$i -lt 6;$i++){
                    $pixels=[Pointer]::CountNeutral($box.Width,$box.Height)
                    Write-Host "Neutral Flubber matching samples $pixels"
                    if($pixels -ge 20){break}
                    Start-Sleep -Milliseconds 100
                }
                if($pixels -lt 20){throw 'Missing the mapped neutral Flubber fill before input'}
                Set-Content -Path neutral.txt -Value $pixels
            }
            & "$PSScriptRoot/key.ps1" -Target $Target -Keys '39'
            $lastTap=Get-Date
            if(!$paused){
                & "$PSScriptRoot/key.ps1" -Target $Target -Keys '27'
                Show-RunnerView
                Invoke-RunnerClick 'runner-pause'
                Start-Sleep -Milliseconds 500
                Invoke-RunnerClick 'runner-pause'
                Close-RunnerDialog
                $paused=$true
            }
        }
        Start-Sleep -Milliseconds 155
    }
    Write-Host "Answered $forms forms, pause and resume $paused"
    if(!$paused -or $forms -lt 3){throw 'Missing playback or forms'}
    Start-Sleep 2
    if(Get-RunnerNode 'runner-settings'){
        Invoke-RunnerClick 'runner-settings'
        $stop=Get-RunnerNode 'runner-record-stop'
        if($stop -and $stop.Current.IsEnabled){Invoke-RunnerClick 'runner-record-stop'}
        Close-RunnerDialog
    }
    Start-Sleep 2
}catch{Show-RunnerView;throw}
