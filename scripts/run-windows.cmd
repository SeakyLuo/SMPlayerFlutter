@echo off
setlocal
rem Codex shells may only supply PATH and USERPROFILE.
for %%I in ("%__APPDIR__%..") do set "SystemRoot=%%~fI"
for %%I in ("%SystemRoot%") do set "SystemDrive=%%~dI"
set "WINDIR=%SystemRoot%"
set "COMSPEC=%SystemRoot%\System32\cmd.exe"
set "APPDATA=%USERPROFILE%\AppData\Roaming"
set "LOCALAPPDATA=%USERPROFILE%\AppData\Local"
set "TEMP=%LOCALAPPDATA%\Temp"
set "TMP=%TEMP%"
set "ProgramData=%SystemDrive%\ProgramData"
set "ALLUSERSPROFILE=%ProgramData%"
set "ProgramFiles=%SystemDrive%\Program Files"
set "ProgramFiles(x86)=%SystemDrive%\Program Files (x86)"
set "ProgramW6432=%ProgramFiles%"
for %%I in ("%USERPROFILE%") do set "HOMEDRIVE=%%~dI"
set "HOMEPATH=%USERPROFILE:~2%"
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules;%ProgramFiles%\WindowsPowerShell\Modules"
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\WindowsPowerShell\v1.0;%PATH%"
set "FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn"
rem Flutter decodes MSBuild and linker output as UTF-8.
"%SystemRoot%\System32\chcp.com" 65001 >nul
if errorlevel 1 exit /b 1
pushd "%~dp0.."
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0prepare-windows-debug.ps1"
if errorlevel 1 (
  popd
  exit /b 1
)
call flutter --no-version-check run -d windows --no-pub %*
set "build_result=%errorlevel%"
if not "%build_result%"=="0" if exist "build\windows\msbuild.log" echo UTF-8 MSBuild log: "%CD%\build\windows\msbuild.log"
popd
exit /b %build_result%
