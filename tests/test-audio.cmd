@rem audio tests through nkcmd. Usage: tests\test-audio.cmd   (errorlevel = number of failed checks)
@rem Works on a temporary copy of nkcmd.cmd with its own LOCALAPPDATA.
@rem Every change is undone: the volume is set to the value it had, mute is set to the state it had, toggle runs twice,
@rem the default device is made default again. The only sound is tests\fixtures\silence.wav.
@setlocal
@set "NK=%NKCMD%"
@if not defined NK set "NK=%~dp0..\..\..\nkcmd-cli-in-batchfile-for-sysadmin\main\nkcmd.cmd"
@set "T=%TEMP%\audio-test-%RANDOM%%RANDOM%"
@set "F=%~dp0fixtures"
@mkdir "%T%\lad"
@set "LOCALAPPDATA=%T%\lad"
@copy /y "%NK%" "%T%\nkcmd.cmd" >NUL
@set "N=%T%\nkcmd.cmd"
@set /a "FAILS=0, CHECKS=0"
@call "%~dp0..\build.cmd" >NUL
@call :rc 0 "build"
@call "%N%" pm add "%~dp0..\dist\audio.nkpkg" >NUL
@call :rc 0 "pm add"
@rem every check runs once per build: NKCMD_HOST puts that build first, and a command it lacks (-9) still reaches the other
@for %%H in (ps) do @call :suite %%H
@set "NKCMD_HOST="
@echo # %CHECKS% checks, %FAILS% failed
@rmdir /s /q "%T%" 2>NUL
@endlocal&@exit /b %FAILS%

:suite
@set "NKCMD_HOST=%~1"
@echo # build: %~1
@call "%N%" pm ls >"%T%\o.txt"
@call :has "+%~1 " "the %~1 build is installed"
@call "%N%" audio --help >"%T%\o.txt"
@call :rc 0 "--help"
@call :first "audio - sound devices, volume, mute, default device, per-app volume, wav" "--help: first line"
@call "%N%" audio --no-such-option >NUL 2>NUL
@call :rc -1 "unknown option: -1"
@call "%N%" audio louder >NUL 2>NUL
@call :rc -1 "unknown command: -1"
@call "%N%" audio volume 101 >NUL 2>NUL
@call :rc -1 "volume 101: -1"
@call "%N%" audio volume loud >NUL 2>NUL
@call :rc -1 "volume that is not a number: -1"
@call "%N%" audio --dev >NUL 2>NUL
@call :rc -1 "--dev without a number: -1"
@call "%N%" audio app >NUL 2>NUL
@call :rc -1 "app without a process: -1"
@call "%N%" audio app x frobnicate >NUL 2>NUL
@call :rc -1 "app with an unknown action: -1"
@call "%N%" audio default >NUL 2>NUL
@call :rc -1 "default without a device: -1"
@call "%N%" audio play >NUL 2>NUL
@call :rc -1 "play without a file: -1"
@call "%N%" audio play "%T%\no-such-file.wav" >"%T%\o.txt"
@call :rc 1 "play a missing file: 1"
@call :has " NOTFOUND" "play a missing file: NOTFOUND"

@call "%N%" audio >"%T%\o.txt"
@set "RC=%ERRORLEVEL%"
@for /f %%C in ('@type "%T%\o.txt" ^| "%WinDir%\System32\find.exe" /c /v ""') do @set "LINES=%%C"
@if "%RC%" == "%LINES%" (@call :ok "list: errorlevel = lines (%RC%)") else (@call :fail "list: errorlevel %RC%, lines %LINES%")
@set "DEF="
@for /f "tokens=1" %%D in ('@"%WinDir%\System32\findstr.exe" /c:" PLAYBACK DEFAULT " "%T%\o.txt"') do @set "DEF=%%D"
@if defined DEF (@call :devices) else (@call :nodevices)
@goto :eof

:nodevices
@echo # no default playback device: only the -5 answers are checked
@call "%N%" audio volume >NUL 2>NUL
@call :rc -5 "volume without a device: -5"
@call "%N%" audio muted >NUL 2>NUL
@call :rc -5 "muted without a device: -5"
@goto :eof

:devices
@"%WinDir%\System32\findstr.exe" /r /c:"^[0-9]* PLAYBACK DEFAULT [0-9-]* [MUTED-]* " "%T%\o.txt" >NUL && (@call :ok "list: the line of the default device") || (@call :fail "list: the line of the default device")
@call "%N%" audio --dev 999 volume >NUL 2>NUL
@call :rc -1 "--dev with a number not in the list: -1"
@call "%N%" audio default 999 >NUL 2>NUL
@call :rc -1 "default with a number not in the list: -1"

@call "%N%" audio volume >"%T%\o.txt"
@set "RC=%ERRORLEVEL%"
@set "V="
@set /p V=<"%T%\o.txt"
@if "%RC%" == "%V%" (@call :ok "volume: errorlevel = the volume (%V%)") else (@call :fail "volume: errorlevel %RC%, printed %V%")
@call "%N%" audio volume %V% >"%T%\o.txt"
@call :rc 0 "volume set to the same value: 0"
@call :first "OK VOLUME %V%" "volume set: OK VOLUME %V%"
@call "%N%" audio volume +0 >"%T%\o.txt"
@call :first "OK VOLUME %V%" "volume +0 keeps the value"
@call "%N%" audio --dev %DEF% volume >"%T%\o.txt"
@call :first "%V%" "--dev of the default device: the same volume"

@call "%N%" audio muted >"%T%\o.txt"
@set "M=%ERRORLEVEL%"
@set "MW=unmute"&@set "MS=UNMUTED"
@if "%M%" == "1" (@set "MW=mute"&@set "MS=MUTED")
@call :first "%MS%" "muted: the word matches the errorlevel"
@call "%N%" audio %MW% >"%T%\o.txt"
@call :rc 0 "%MW% to the state it has: 0"
@call "%N%" audio toggle >NUL
@call :rc 0 "toggle: 0"
@call "%N%" audio muted >NUL
@set "GOT=%ERRORLEVEL%"
@if not "%GOT%" == "%M%" (@call :ok "toggle changes the state") else (@call :fail "toggle changes the state")
@call "%N%" audio toggle >NUL
@call "%N%" audio muted >NUL
@call :rc %M% "toggle twice: the state it had"

@call "%N%" audio default %DEF% >"%T%\o.txt"
@call :rc 0 "default: the default device again: 0"
@call :has "OK DEFAULT %DEF% " "default: OK DEFAULT %DEF%"

@call "%N%" audio apps >"%T%\o.txt"
@set "RC=%ERRORLEVEL%"
@for /f %%C in ('@type "%T%\o.txt" ^| "%WinDir%\System32\find.exe" /c /v ""') do @set "LINES=%%C"
@if "%RC%" == "%LINES%" (@call :ok "apps: errorlevel = lines (%RC%)") else (@call :fail "apps: errorlevel %RC%, lines %LINES%")
@call "%N%" audio app no-such-app-here volume >"%T%\o.txt"
@call :rc 0 "app that does not play: 0 sessions"
@call :lines 0 "app that does not play: no lines"
@call "%N%" audio app no-such-app-here mute >"%T%\o.txt"
@call :rc 1 "app mute that does not play: 1"
@call :first "no-such-app-here FAIL MUTE NOTFOUND" "app mute that does not play: NOTFOUND"

@call "%N%" audio --mic volume >"%T%\o.txt" 2>NUL
@set "RC=%ERRORLEVEL%"
@set "GOT="
@set /p GOT=<"%T%\o.txt"
@if "%RC%" == "-5" (@call :ok "--mic volume: -5 without a microphone, or the volume")
@if not "%RC%" == "-5" @if "%RC%" == "%GOT%" (@call :ok "--mic volume: errorlevel = the volume") else (@call :fail "--mic volume: errorlevel %RC%, printed %GOT%")

@call "%N%" audio play "%F%\silence.wav" >"%T%\o.txt"
@call :rc 0 "play a wav: 0"
@call :has "OK PLAY " "play a wav: OK PLAY"
@call "%N%" audio play "%F%\not-a-wav.wav" >"%T%\o.txt"
@call :rc 1 "play a file that is not a wav: 1"
@call :has " FORMAT" "play a file that is not a wav: FORMAT"
@goto :eof

:rc
@set "GOT=%ERRORLEVEL%"
@if "%GOT%" == "%~1" (@call :ok "%~2") else (@call :fail "%~2 (errorlevel %GOT%)")
@goto :eof

:first
@set "GOT="
@set /p GOT=<"%T%\o.txt"
@if "%GOT%" == "%~1" (@call :ok "%~2") else (@call :fail "%~2 (got: %GOT%)")
@goto :eof

:lines
@for /f %%C in ('@type "%T%\o.txt" ^| "%WinDir%\System32\find.exe" /c /v ""') do @set "GOT=%%C"
@if "%GOT%" == "%~1" (@call :ok "%~2") else (@call :fail "%~2 (lines: %GOT%)")
@goto :eof

:has
@"%WinDir%\System32\findstr.exe" /l /c:"%~1" "%T%\o.txt" >NUL && (@call :ok "%~2") || (@call :fail "%~2")
@goto :eof

:ok
@set /a "CHECKS+=1"
@echo ok %CHECKS% - [%NKCMD_HOST%] %~1
@goto :eof

:fail
@set /a "CHECKS+=1, FAILS+=1"
@echo not ok %CHECKS% - [%NKCMD_HOST%] %~1
@goto :eof
