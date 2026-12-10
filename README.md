# audio: sound devices, volume, mute, default device, per-app volume, wav for nkcmd

| field | value |
|---|---|
| kind | package |
| name | audio |
| version | 0.1.0 |
| category | desktop |
| builds | ps |
| abi | 1 |

Lists the playback and recording devices, reads and sets the volume, mutes and unmutes, makes a device the default one, changes the volume of a single app and plays a `.wav` file. A package for [nkcmd](https://github.com/slnknrr-dev/nkcmd-cli-in-batchfile-for-sysadmin), the command set for Windows in one batch file: it does nothing on its own, run it through `nkcmd`. Builds: PowerShell.

## Install

```bat
nkcmd pm add audio
```

From a local file instead of the index: `nkcmd pm add audio.nkpkg` (built by `build.cmd` or downloaded from the releases).

## Use

```
nkcmd audio                                <n> PLAYBACK|RECORDING DEFAULT|- <volume> MUTED|- <name>; errorlevel = count
nkcmd audio volume                         <volume> of the device; errorlevel = the volume
nkcmd audio volume <0..100|+N|-N>          OK|FAIL VOLUME <volume>; errorlevel = failures
nkcmd audio mute|unmute|toggle             OK|FAIL MUTE|UNMUTE; errorlevel = failures
nkcmd audio muted                          MUTED|UNMUTED; errorlevel 1 when muted
nkcmd audio default <n|name text>          makes the device the default for every role: OK|FAIL DEFAULT <n> <name>
nkcmd audio apps                           <pid> <volume> MUTED|- <process> per app that plays; errorlevel = count
nkcmd audio app <process|pid> volume       <pid> <volume> per session of the app; errorlevel = count
nkcmd audio app <process|pid> volume <0..100|+N|-N>   <pid> OK|FAIL VOLUME <volume>; errorlevel = failures
nkcmd audio app <process|pid> mute|unmute|toggle      <pid> OK|FAIL MUTE|UNMUTE; errorlevel = failures
nkcmd audio app <process|pid> muted        <pid> MUTED|UNMUTED; errorlevel = muted sessions
nkcmd audio play <file.wav>                plays the file and returns when it ends: OK|FAIL PLAY <path> [REASON]
--mic       the default recording device instead of the default playback device
--dev <n>   the device with this number in the list
```

```
> nkcmd audio
0 PLAYBACK DEFAULT 40 - Speakers (Realtek(R) Audio)
1 PLAYBACK - 100 - Headphones (USB Audio)
2 RECORDING DEFAULT 75 - Microphone (Realtek(R) Audio)

> nkcmd audio default headphones
OK DEFAULT 1 Headphones (USB Audio)

> nkcmd audio volume -10
OK VOLUME 90

> nkcmd audio app chrome mute
14812 OK MUTE
```

```bat
call nkcmd audio muted
if errorlevel 1 call nkcmd audio unmute
call nkcmd audio --mic volume 60
```

`volume`, `mute`, `unmute`, `toggle`, `muted`, `apps` and `app` work on the default playback device; `--mic` takes the default recording device and `--dev <n>` any device from the list. `+N` and `-N` change the volume relative to the current one and stop at 0 and 100. `default` takes a number from the list or a part of the device name; when the text matches more than one device, it names them and asks for the number. The device becomes the default for every role (console, multimedia, communications), as in the Sound settings.

`apps` lists the audio sessions of the device, one line per session; an app with several sessions (a browser) has several lines, and `app` changes all of them. System sounds are named `SystemSounds`. An app shows up only after it has opened a sound device. `app` matches the process name with or without `.exe`, or a process id. `app <process> volume` sets the app volume relative to the device volume, as the Volume mixer does. Windows 11 26H1 no longer lets other programs mute an app: there `app ... mute|unmute|toggle|muted` answer -5, the `apps` column shows `-`, and `app <process> volume 0` does the job.

`play` uses the Windows sound player: PCM `.wav` files only. It returns when the sound ends.

Volumes and mute use the Windows Core Audio API; `default` uses the same system interface as the Sound settings. Nothing is installed: the small native part is compiled on the first run and cached in `%LOCALAPPDATA%\nkcmd.cli\native`.

From another batch file, call it with `call nkcmd audio ...`. `for /f` reads the output but loses the errorlevel; read the errorlevel from a direct `call`. An errorlevel below zero is an error of nkcmd or of the call: -1 bad arguments, -5 no such default device (no sound card, or the Windows Audio service is stopped), or app mute on a Windows build without it.

## Build and test

```bat
build.cmd                 :: dist\audio.nkpkg from every src\audio.<host>.bat; version from the table above
tests\test-audio.cmd      :: errorlevel = failed checks
```

Both use `nkcmd.cmd` from the `NKCMD` variable or from the nkcmd repository next to this one. The tests leave the volume, the mute state and the default device as they found them; on a machine without sound devices they check only that the commands answer -5.

## Release

`.github/workflows/release.yml` tests and builds on every push to `main`. When the version in the table above has no release yet, it creates `v<version>` with `audio.nkpkg` and `SHA256SUMS` and tells the nkcmd index (optional secret `NKCMD_DISPATCH_TOKEN`; without it the index finds the release within 15 minutes). The repository carries the topic `nkcmd-package`.

## License

MIT, see [LICENSE](LICENSE).
