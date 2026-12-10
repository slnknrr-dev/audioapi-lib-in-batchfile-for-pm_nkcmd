@rem audio: sound devices, volume, mute, default device, per-app volume, wav. nkcmd package, PowerShell build, ABI 1..1
@rem nkcmd-features: list volume mute unmute toggle muted default apps app play
@if not defined NKCMD_VER (@echo audio - part of nkcmd. Install it with: nkcmd pm add audio, then: nkcmd audio --help>&2&@"%WinDir%\System32\cmd.exe" /D /C exit /b -1&@goto :eof)
@set /a ".audio.bad=((NKCMD_VER-1)|(1-NKCMD_VER))>>31"
@if not "%.audio.bad%" == "0" (@set ".audio.bad="&@echo audio: needs nkcmd ABI 1, this nkcmd has ABI %NKCMD_VER%>&2&@"%WinDir%\System32\cmd.exe" /D /C exit /b -5&@goto :eof)
@set ".audio.bad="&@set "NK_SELF=%~f0"&@set NK_ARGS=%*
@"%WinDir%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:NK_SELF);iex $t.Substring($t.IndexOf('#PS'+'-BEGIN'))"
@rem the main script is a .cmd, so "set" clears the errorlevel even in this .bat: give it back in the same line
@set "NK_SELF="&@set "NK_ARGS="&@"%WinDir%\System32\cmd.exe" /D /C exit /b %ERRORLEVEL%
@goto :eof
#PS-BEGIN
$ErrorActionPreference = 'Stop'
$PKG = 'audio'
function Say([string]$s) { [Console]::Out.WriteLine($s) }
function Fail([string]$s) { [Console]::Error.WriteLine("${PKG}: $s"); exit -1 }
function NoDevice([string]$s) { [Console]::Error.WriteLine("${PKG}: $s"); exit -5 }
function NoMute { [Console]::Error.WriteLine("${PKG}: this Windows does not let other programs mute an app; set its volume to 0 instead"); exit -5 }
$argv = @(); foreach ($m in [regex]::Matches([string]$env:NK_ARGS, '"([^"]*)"|(\S+)')) { if ($m.Groups[1].Success) { $argv += $m.Groups[1].Value } else { $argv += $m.Groups[2].Value } }
$a = @($argv | Select-Object -Skip 1)
function Use-Native([string]$code, [string]$type) {
  if ($type -as [type]) { return }
  $dir = Join-Path $env:LOCALAPPDATA 'nkcmd.cli\native'
  $sha = [BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($code))).Replace('-', '').Substring(0, 16)
  $dll = Join-Path $dir "$PKG-$sha.dll"
  if (-not (Test-Path $dll)) {
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory $dir | Out-Null }
    $tmp = "$dll.$PID.tmp"
    Add-Type -TypeDefinition $code -OutputAssembly $tmp -OutputType Library
    try { Move-Item $tmp $dll -Force } catch { $dll = $tmp }
  }
  if (-not ($type -as [type])) { Add-Type -Path $dll }
}
function Help {
  Say 'audio - sound devices, volume, mute, default device, per-app volume, wav'
  Say '  audio                                <n> PLAYBACK|RECORDING DEFAULT|- <volume> MUTED|- <name>; errorlevel = count'
  Say '  audio volume                         <volume> of the device; errorlevel = the volume'
  Say '  audio volume <0..100|+N|-N>          OK|FAIL VOLUME <volume>; errorlevel = failures'
  Say '  audio mute|unmute|toggle             OK|FAIL MUTE|UNMUTE; errorlevel = failures'
  Say '  audio muted                          MUTED|UNMUTED; errorlevel 1 when muted'
  Say '  audio default <n|name text>          makes the device the default for every role: OK|FAIL DEFAULT <n> <name>'
  Say '  audio apps                           <pid> <volume> MUTED|- <process> per app that plays; errorlevel = count'
  Say '  audio app <process|pid> volume       <pid> <volume> per session of the app; errorlevel = count'
  Say '  audio app <process|pid> volume <0..100|+N|-N>   <pid> OK|FAIL VOLUME <volume>; errorlevel = failures'
  Say '  audio app <process|pid> mute|unmute|toggle      <pid> OK|FAIL MUTE|UNMUTE; errorlevel = failures'
  Say '  audio app <process|pid> muted        <pid> MUTED|UNMUTED; errorlevel = muted sessions'
  Say '  audio play <file.wav>                plays the file and returns when it ends: OK|FAIL PLAY <path> [REASON]'
  Say '  --mic       the default recording device instead of the default playback device'
  Say '  --dev <n>   the device with this number in the list'
  Say '  -5 when there is no such default device (no sound card, or the service is stopped),'
  Say '     and for app mute on Windows builds that do not offer it (26H1): use app volume 0 there'
}
$rest = @(); $mic = $false; $dev = $null
for ($i = 0; $i -lt $a.Count; $i++) {
  $x = $a[$i]
  if ($x -eq '--help' -or $x -eq '-h' -or $x -eq '/?' -or $x -eq '-?') { Help; exit 0 }
  if ($x -eq '--mic') { $mic = $true; continue }
  if ($x -eq '--dev') {
    $i++; if ($i -ge $a.Count -or $a[$i] -notmatch '^\d+$') { Fail '--dev needs a device number' }
    $dev = [int]$a[$i]; continue
  }
  if ($x.StartsWith('--')) { Fail "unknown option $x" }
  $rest += $x
}
$verb = ''; if ($rest.Count) { $verb = $rest[0].ToLower() }
$NATIVE = @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)] public struct NkPropKey { public Guid fmtid; public int pid; }
[StructLayout(LayoutKind.Sequential)] public struct NkPropVar { public ushort vt, r1, r2, r3; public IntPtr p, p2; }
[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkDevEnum {
  INkDevCol EnumAudioEndpoints(int flow, int mask); INkDev GetDefaultAudioEndpoint(int flow, int role);
  INkDev GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id);
}
[ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkDevCol { int GetCount(); INkDev Item(int i); }
[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkDev {
  [return: MarshalAs(UnmanagedType.IUnknown)] object Activate(ref Guid iid, int ctx, IntPtr p);
  INkProps OpenPropertyStore(int access);
  [return: MarshalAs(UnmanagedType.LPWStr)] string GetId();
}
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkProps { int GetCount(); NkPropKey GetAt(int i); NkPropVar GetValue(ref NkPropKey k); }
[ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkEpVol {
  void RegisterControlChangeNotify(); void UnregisterControlChangeNotify(); int GetChannelCount();
  void SetMasterVolumeLevel(float db, ref Guid ctx); void SetMasterVolumeLevelScalar(float v, ref Guid ctx);
  float GetMasterVolumeLevel(); float GetMasterVolumeLevelScalar();
  void SetChannelVolumeLevel(); void SetChannelVolumeLevelScalar(); void GetChannelVolumeLevel(); void GetChannelVolumeLevelScalar();
  void SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid ctx); [return: MarshalAs(UnmanagedType.Bool)] bool GetMute();
}
[ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkSessMgr { void GetAudioSessionControl(); void GetSimpleAudioVolume(); INkSessEnum GetSessionEnumerator(); }
[ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkSessEnum { int GetCount(); INkSess GetSession(int i); }
[ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkSess {
  int GetState(); void GetDisplayName(); void SetDisplayName(); void GetIconPath(); void SetIconPath();
  void GetGroupingParam(); void SetGroupingParam(); void RegisterAudioSessionNotification(); void UnregisterAudioSessionNotification();
  void GetSessionIdentifier(); void GetSessionInstanceIdentifier(); uint GetProcessId();
  [PreserveSig] int IsSystemSoundsSession();
}
[ComImport, Guid("87CE5498-68D6-44E5-9215-6F9FCE0E7DC0"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkSimpleVol {
  void SetMasterVolume(float v, ref Guid ctx); float GetMasterVolume();
  void SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid ctx); [return: MarshalAs(UnmanagedType.Bool)] bool GetMute();
}
[ComImport, Guid("1C158861-B533-4B30-B1CF-E853E51C59B8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkChanVol { int GetChannelCount(); void SetChannelVolume(int i, float v, ref Guid ctx); float GetChannelVolume(int i); }
[ComImport, Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface INkPolicy {
  void GetMixFormat(); void GetDeviceFormat(); void ResetDeviceFormat(); void SetDeviceFormat(); void GetProcessingPeriod();
  void SetProcessingPeriod(); void GetShareMode(); void SetShareMode(); void GetPropertyValue(); void SetPropertyValue();
  void SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
}
// COM objects stay inside these classes: PowerShell sees only plain .NET values
public class NkAudioDev { public int N; public string Flow; public bool IsDefault; public string Id; public string Name; internal INkDev Dev; }
public class NkAudioSess { public uint Pid; public bool System; public int Volume; public bool Muted; public bool CanMute; public bool Ok; internal INkSimpleVol Vol; internal INkChanVol Chan; }
public static class NkAudio {
  [DllImport("ole32.dll")] static extern int PropVariantClear(ref NkPropVar v);
  static object Create(string clsid) { return Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid(clsid))); }
  public static List<NkAudioDev> Devices() {
    INkDevEnum en = (INkDevEnum)Create("BCDE0395-E52F-467C-8E3D-C4579291692E");
    List<NkAudioDev> list = new List<NkAudioDev>(); int n = 0;
    for (int f = 0; f < 2; f++) {
      string def = null;
      try { def = en.GetDefaultAudioEndpoint(f, 0).GetId(); } catch (COMException) { }
      INkDevCol c = en.EnumAudioEndpoints(f, 1);
      int cnt = c.GetCount();
      for (int i = 0; i < cnt; i++) {
        NkAudioDev d = new NkAudioDev(); d.Dev = c.Item(i); d.N = n++; d.Flow = f == 0 ? "PLAYBACK" : "RECORDING";
        d.Id = d.Dev.GetId(); d.IsDefault = d.Id == def; d.Name = Name(d.Dev); list.Add(d);
      }
    }
    return list;
  }
  static string Name(INkDev d) {
    try {
      NkPropKey k = new NkPropKey(); k.fmtid = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0"); k.pid = 14;
      NkPropVar v = d.OpenPropertyStore(0).GetValue(ref k);
      string s = v.vt == 31 ? Marshal.PtrToStringUni(v.p) : "";
      PropVariantClear(ref v); return s;
    } catch (COMException) { return ""; }
  }
  static INkEpVol EpVol(NkAudioDev d) { Guid g = typeof(INkEpVol).GUID; return (INkEpVol)d.Dev.Activate(ref g, 23, IntPtr.Zero); }
  public static int GetVolume(NkAudioDev d) { return (int)Math.Round(EpVol(d).GetMasterVolumeLevelScalar() * 100); }
  public static void SetVolume(NkAudioDev d, int v) { Guid c = Guid.Empty; EpVol(d).SetMasterVolumeLevelScalar(v / 100f, ref c); }
  public static bool GetMute(NkAudioDev d) { return EpVol(d).GetMute(); }
  public static void SetMute(NkAudioDev d, bool m) { Guid c = Guid.Empty; EpVol(d).SetMute(m, ref c); }
  public static void SetDefault(NkAudioDev d) { INkPolicy p = (INkPolicy)Create("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9"); for (int r = 0; r < 3; r++) p.SetDefaultEndpoint(d.Id, r); }
  // An app session has ISimpleAudioVolume (volume and mute) on most Windows builds; some builds (26H1) answer only
  // IChannelAudioVolume: then the volume is set on every channel and mute is not available.
  public static List<NkAudioSess> Apps(NkAudioDev d) {
    Guid g = typeof(INkSessMgr).GUID;
    INkSessEnum e = ((INkSessMgr)d.Dev.Activate(ref g, 23, IntPtr.Zero)).GetSessionEnumerator();
    List<NkAudioSess> list = new List<NkAudioSess>(); int cnt = e.GetCount();
    for (int i = 0; i < cnt; i++) {
      INkSess s = e.GetSession(i);
      if (s.GetState() == 2) continue;
      NkAudioSess x = new NkAudioSess(); x.Pid = s.GetProcessId(); x.System = s.IsSystemSoundsSession() == 0;
      x.Vol = s as INkSimpleVol; x.Chan = s as INkChanVol; x.CanMute = x.Vol != null; x.Ok = true;
      if (x.Vol != null) { x.Volume = (int)Math.Round(x.Vol.GetMasterVolume() * 100); x.Muted = x.Vol.GetMute(); }
      else if (x.Chan != null) { float m = 0; for (int c = 0; c < x.Chan.GetChannelCount(); c++) m = Math.Max(m, x.Chan.GetChannelVolume(c)); x.Volume = (int)Math.Round(m * 100); }
      else { x.Volume = -1; }
      list.Add(x);
    }
    return list;
  }
  // mode: 0 set the volume to value, 1 add value to it, 2 mute, 3 unmute, 4 toggle mute; only sessions of the given pids
  public static List<NkAudioSess> AppApply(NkAudioDev d, uint[] pids, int mode, int value) {
    List<NkAudioSess> done = new List<NkAudioSess>(); Guid ctx = Guid.Empty;
    foreach (NkAudioSess x in Apps(d)) {
      if (Array.IndexOf(pids, x.Pid) < 0) continue;
      try {
        if (mode < 2) {
          x.Volume = Math.Max(0, Math.Min(100, mode == 0 ? value : x.Volume + value));
          if (x.Vol != null) x.Vol.SetMasterVolume(x.Volume / 100f, ref ctx);
          else if (x.Chan != null) { for (int c = 0; c < x.Chan.GetChannelCount(); c++) x.Chan.SetChannelVolume(c, x.Volume / 100f, ref ctx); }
          else x.Ok = false;
        }
        else if (x.Vol != null) { x.Muted = mode == 2 || (mode == 4 && !x.Muted); x.Vol.SetMute(x.Muted, ref ctx); }
        else x.Ok = false;
      } catch (COMException) { x.Ok = false; }
      done.Add(x);
    }
    return done;
  }
}
'@
function Level([string]$s, [int]$cur) {
  if ($s -match '^[+-]\d{1,3}$') { $v = $cur + [int]$s }
  elseif ($s -match '^\d{1,3}$' -and [int]$s -le 100) { $v = [int]$s }
  else { Fail 'volume is 0..100, +N or -N' }
  [Math]::Max(0, [Math]::Min(100, $v))
}
function Flag([bool]$m, [string]$yes, [string]$no) { if ($m) { $yes } else { $no } }
function Target {
  $all = @([NkAudio]::Devices())
  if ($null -ne $script:dev) {
    $d = @($all | Where-Object { $_.N -eq $script:dev })
    if (-not $d.Count) { Fail "no device $($script:dev); see: nkcmd audio" }
    return $d[0]
  }
  $flow = Flag $script:mic 'RECORDING' 'PLAYBACK'
  $d = @($all | Where-Object { $_.Flow -eq $flow -and $_.IsDefault })
  if (-not $d.Count) { NoDevice "no default $($flow.ToLower()) device" }
  $d[0]
}
function ProcName([uint32]$id, [bool]$system) {
  if ($system) { return 'SystemSounds' }
  $p = Get-Process -Id $id -ErrorAction SilentlyContinue
  if ($p) { $p.ProcessName } else { '-' }
}
function Mute-Wanted([string]$v, [bool]$cur) {
  switch ($v) { 'mute' { $true } 'unmute' { $false } default { -not $cur } }
}
if ($verb -ne 'play') { Use-Native $NATIVE 'NkAudio' }
switch ($verb) {
  '' {
    $all = @([NkAudio]::Devices())
    foreach ($d in $all) {
      $v = '-'; $m = '-'
      try { $v = [NkAudio]::GetVolume($d); $m = Flag ([NkAudio]::GetMute($d)) 'MUTED' '-' } catch { }
      Say ('{0} {1} {2} {3} {4} {5}' -f $d.N, $d.Flow, (Flag $d.IsDefault 'DEFAULT' '-'), $v, $m, $d.Name)
    }
    exit $all.Count
  }
  'volume' {
    if ($rest.Count -gt 2) { Fail 'volume takes one value' }
    if ($rest.Count -eq 2) { [void](Level $rest[1] 0) }
    $d = Target; $cur = [NkAudio]::GetVolume($d)
    if ($rest.Count -lt 2) { Say $cur; exit $cur }
    $v = Level $rest[1] $cur
    try { [NkAudio]::SetVolume($d, $v); Say "OK VOLUME $v"; exit 0 } catch { Say "FAIL VOLUME $v"; exit 1 }
  }
  { $_ -in 'mute', 'unmute', 'toggle' } {
    if ($rest.Count -gt 1) { Fail "$verb takes no value" }
    $d = Target; $m = Mute-Wanted $verb ([NkAudio]::GetMute($d)); $w = Flag $m 'MUTE' 'UNMUTE'
    try { [NkAudio]::SetMute($d, $m); Say "OK $w"; exit 0 } catch { Say "FAIL $w"; exit 1 }
  }
  'muted' {
    if ($rest.Count -gt 1) { Fail 'muted takes no value' }
    $d = Target; $m = [NkAudio]::GetMute($d)
    Say (Flag $m 'MUTED' 'UNMUTED'); if ($m) { exit 1 } else { exit 0 }
  }
  'default' {
    if ($rest.Count -lt 2) { Fail 'default needs a device number or a part of its name' }
    if ($mic -or $null -ne $dev) { Fail 'default takes the device as an argument, not --mic or --dev' }
    $all = @([NkAudio]::Devices()); $q = ($rest | Select-Object -Skip 1) -join ' '
    if ($q -match '^\d+$') { $d = @($all | Where-Object { $_.N -eq [int]$q }) }
    else { $d = @($all | Where-Object { $_.Name.IndexOf($q, [StringComparison]::OrdinalIgnoreCase) -ge 0 }) }
    if (-not $d.Count) { Fail "no device $q; see: nkcmd audio" }
    if ($d.Count -gt 1) { Fail ("$q matches devices " + (($d | ForEach-Object { $_.N }) -join ', ') + '; give the number') }
    $d = $d[0]
    try { [NkAudio]::SetDefault($d); Say "OK DEFAULT $($d.N) $($d.Name)"; exit 0 } catch { Say "FAIL DEFAULT $($d.N) $($d.Name)"; exit 1 }
  }
  'apps' {
    if ($rest.Count -gt 1) { Fail 'apps takes no value' }
    $d = Target; $s = @([NkAudio]::Apps($d))
    foreach ($x in $s) { Say ('{0} {1} {2} {3}' -f $x.Pid, $x.Volume, (Flag $x.Muted 'MUTED' '-'), (ProcName $x.Pid $x.System)) }
    exit $s.Count
  }
  'app' {
    if ($rest.Count -lt 3 -or $rest.Count -gt 4) { Fail 'usage: audio app <process|pid> volume|mute|unmute|toggle|muted [value]' }
    $who = $rest[1]; $act = $rest[2].ToLower(); $name = $who -replace '\.exe$', ''
    if ($act -notin 'volume', 'mute', 'unmute', 'toggle', 'muted') { Fail "unknown app action $act" }
    if ($act -ne 'volume' -and $rest.Count -gt 3) { Fail "$act takes no value" }
    if ($act -eq 'volume' -and $rest.Count -eq 4) { [void](Level $rest[3] 0) }
    $d = Target
    $s = @([NkAudio]::Apps($d) | Where-Object {
      if ($who -match '^\d+$') { $_.Pid -eq [uint32]$who } else { (ProcName $_.Pid $_.System) -eq $name }
    })
    if ($act -eq 'volume' -and $rest.Count -eq 3) { foreach ($x in $s) { Say "$($x.Pid) $($x.Volume)" }; exit $s.Count }
    if ($act -ne 'volume' -and $s.Count -and -not @($s | Where-Object { $_.CanMute }).Count) { NoMute }
    if ($act -eq 'muted') { $n = 0; foreach ($x in $s) { if ($x.Muted) { $n++ }; Say "$($x.Pid) $(Flag $x.Muted 'MUTED' 'UNMUTED')" }; exit $n }
    $w = 'VOLUME'; $val = 0
    switch ($act) { 'volume' { $mode = 0; $val = [int]$rest[3]; if ($rest[3] -match '^[+-]') { $mode = 1 } } 'mute' { $mode = 2; $w = 'MUTE' } 'unmute' { $mode = 3; $w = 'UNMUTE' } default { $mode = 4; $w = 'MUTE' } }
    if (-not $s.Count) { Say "$who FAIL $w NOTFOUND"; exit 1 }
    $pids = [uint32[]]@($s | ForEach-Object { $_.Pid } | Select-Object -Unique)
    $fails = 0
    foreach ($x in @([NkAudio]::AppApply($d, $pids, $mode, $val))) {
      if ($mode -ge 2) { $w = Flag $x.Muted 'MUTE' 'UNMUTE' }
      $tail = ''; if ($mode -lt 2) { $tail = " $($x.Volume)" }
      if ($x.Ok) { Say "$($x.Pid) OK $w$tail" } else { $fails++; Say "$($x.Pid) FAIL $w$tail" }
    }
    exit $fails
  }
  'play' {
    if ($rest.Count -ne 2) { Fail 'play needs one .wav file' }
    $f = [IO.Path]::GetFullPath($rest[1])
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { Say "FAIL PLAY $f NOTFOUND"; exit 1 }
    try { $p = New-Object Media.SoundPlayer $f; $p.Load(); $p.PlaySync(); Say "OK PLAY $f"; exit 0 }
    catch [InvalidOperationException] { Say "FAIL PLAY $f FORMAT"; exit 1 }
    catch { Say "FAIL PLAY $f"; exit 1 }
  }
  default { Fail "unknown command $verb" }
}
