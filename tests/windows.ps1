# Installs the app on a throwaway Windows machine, types, and checks what was heard and played. For GitHub's build machines only.
if ($env:CI -ne 'true') { throw 'only for CI' }
$bad = @(); $T = $env:RUNNER_TEMP
Add-Type 'using System; using System.Runtime.InteropServices; public static class K { [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr e); [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t); }'
function Put($vk, $up) { [K]::keybd_event($vk, [byte][K]::MapVirtualKey($vk, 0), $(if ($up) { 2 } else { 0 }), [UIntPtr]::Zero); Start-Sleep -Milliseconds 30 }

Start-Process dist\KeySounds-Setup.exe -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES' -Wait
$exe = "$env:LOCALAPPDATA\Programs\Key Sounds\Key Sounds.exe"; $lnk = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Key Sounds.lnk"
"installed: $(Test-Path $exe), start menu: $(Test-Path $lnk), size: $([math]::Round((Get-Item $exe).Length / 1MB, 1)) MB, version: $((Get-Item $exe).VersionInfo.FileVersion)"
if (!(Test-Path $exe) -or !(Test-Path $lnk)) { $bad += 'install' }
Add-Type -AssemblyName System.Drawing; $ic = [Drawing.Icon]::ExtractAssociatedIcon($exe).ToBitmap(); $px = $ic.GetPixel(16, 3); "icon pixel: $px"; if ($px.R -lt 200) { $bad += 'icon' }

$dev = @(Get-CimInstance Win32_SoundDevice).Count; "sound devices: $dev"
$app = Start-Process $exe -ArgumentList '--probe', '12', "`"$T\a.json`"" -PassThru -RedirectStandardError "$T\err.txt"; Start-Sleep 3
Put 65 $false; Put 65 $true; Start-Sleep 2   # opens the sound output, which can take a moment
foreach ($k in (65, 83, 68, 70) * 5 + 32, 13, 8, 160) { Put $k $false; Put $k $true }
1..10 | ForEach-Object { Put 71 $false }; Put 71 $true   # held down: one sound only
$two = Start-Process $exe -PassThru; if (!$two.WaitForExit(5000)) { $bad += 'second copy stayed'; $two.Kill() }
if (!$app.WaitForExit(30000)) { $bad += 'app did not finish'; $app.Kill() }
Get-Content "$T\err.txt"; $j = Get-Content "$T\a.json"; $j; $r = $j | ConvertFrom-Json
foreach ($c in @('Normal', 22), @('Space', 1), @('Ret', 1), @('Del', 1), @('Mod', 1)) { if ($r.($c[0])[0] -ne $c[1] -or $r.($c[0])[1] -ne $c[1]) { $bad += "heard $($c[0]): $($r.($c[0]))" } }
if ($dev -gt 0 -and ($r.played -lt 51 -or $r.peak -lt 0.05 -or $r.peak -gt 0.7)) { $bad += 'not played, or distorted' }

# typing again after a pause, when the sound output has closed
$app = Start-Process $exe -ArgumentList '--probe', '46', "`"$T\b.json`"" -PassThru; Start-Sleep 3
Put 65 $false; Put 65 $true; Start-Sleep 38; Put 65 $false; Put 65 $true; Start-Sleep 1
foreach ($k in (83, 68, 70) * 4) { Put $k $false; Put $k $true }
if (!$app.WaitForExit(30000)) { $bad += 'app did not finish'; $app.Kill() }
$j = Get-Content "$T\b.json"; "after a pause: $j"; $r = $j | ConvertFrom-Json
if ($dev -gt 0 -and ($r.opened -ne 2 -or $r.peak -lt 0.05 -or $r.peak -gt 0.7)) { $bad += 'silent or distorted after a pause' }

$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
Start-Process $exe -ArgumentList '--login', 'on' -Wait; $v = (Get-ItemProperty $run).'Key Sounds'; "open at login: $v"; if (!$v) { $bad += 'open at login' }
$live = Start-Process $exe -PassThru; Start-Sleep 2   # uninstall while it is running
Start-Process "$env:LOCALAPPDATA\Programs\Key Sounds\unins000.exe" -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES' -Wait; Start-Sleep 3
$left = @($exe, $lnk, "$env:APPDATA\Key Sounds") | Where-Object { Test-Path $_ }; if ((Get-ItemProperty $run).'Key Sounds') { $left += 'login entry' }; if (!$live.HasExited) { $left += 'running app' }
"left after uninstall: $left"; if ($left) { $bad += "uninstall left $left" }
if ($bad) { throw ($bad -join '; ') } else { 'all passed' }
