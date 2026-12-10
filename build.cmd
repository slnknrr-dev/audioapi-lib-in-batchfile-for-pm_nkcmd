@rem Builds dist\<name>.nkpkg with "nkcmd pm pack" from every src\<name>.<host>.bat. Name and version: the table in README.md.
@rem NKCMD = path to nkcmd.cmd; default: the nkcmd repository next to this one.
@setlocal
@set "NK=%NKCMD%"
@if not defined NK set "NK=%~dp0..\..\nkcmd-cli-in-batchfile-for-sysadmin\main\nkcmd.cmd"
@if not exist "%NK%" (@echo build: nkcmd.cmd not found, set NKCMD>&2&@endlocal&@exit /b 1)
@set "VER="&@set "NAME="
@for /f "tokens=2 delims=| " %%V in ('@"%WinDir%\System32\findstr.exe" /b /c:"| version |" "%~dp0README.md"') do @set "VER=%%V"
@for /f "tokens=2 delims=| " %%V in ('@"%WinDir%\System32\findstr.exe" /b /c:"| name |" "%~dp0README.md"') do @set "NAME=%%V"
@if not defined VER (@echo build: no "| version |" row in README.md>&2&@endlocal&@exit /b 1)
@if not defined NAME (@echo build: no "| name |" row in README.md>&2&@endlocal&@exit /b 1)
@if not exist "%~dp0dist\" @mkdir "%~dp0dist"
@type NUL >"%~dp0dist\%NAME%.nkpkg"
@for %%S in ("%~dp0src\%NAME%.*.bat") do @for /f "tokens=2 delims=." %%E in ("%%~nS") do @(
  @call "%NK%" pm pack "%%~fS" %NAME% %VER% %%E >>"%~dp0dist\%NAME%.nkpkg" || (@echo build: pack failed for %%~nxS>&2&@endlocal&@exit /b 1)
  @echo dist\%NAME%.nkpkg %NAME%@%VER%+%%E
)
@endlocal&@exit /b 0
