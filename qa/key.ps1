param([int]$Target, [string]$Keys)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'){throw 'Only on disposable Windows CI'}
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class NativeKey {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint key, uint kind);
}
'@
$p=Get-Process -Id $Target
if ($p.Name -notin 'vlc-experiment','affect-runner'){throw 'Unexpected application'}
[void][NativeKey]::SetForegroundWindow($p.MainWindowHandle)
Start-Sleep -Milliseconds 240
foreach ($key in $Keys.Split(',')){
  $proc=[uint32]0
  [void][NativeKey]::GetWindowThreadProcessId([NativeKey]::GetForegroundWindow(),[ref]$proc)
  if($proc -ne $Target){throw "Different foreground process $proc"}
  $vk=[byte]$key
  $sc=[byte][NativeKey]::MapVirtualKey($vk,0)
  [NativeKey]::keybd_event($vk,$sc,1,[UIntPtr]::Zero)
  try {Start-Sleep -Milliseconds 112} finally {[NativeKey]::keybd_event($vk,$sc,3,[UIntPtr]::Zero)}
  Start-Sleep -Milliseconds 110
}
