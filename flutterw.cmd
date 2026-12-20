@echo off
setlocal
rem Prefer a configured SDK, then use the SDK installed for this project.
if defined FLUTTER_ROOT if exist "%FLUTTER_ROOT%\bin\flutter.bat" (
  call "%FLUTTER_ROOT%\bin\flutter.bat" %*
  goto :eof
)
if exist "%LOCALAPPDATA%\FamilyHerdSDK\flutter\bin\flutter.bat" (
  call "%LOCALAPPDATA%\FamilyHerdSDK\flutter\bin\flutter.bat" %*
  goto :eof
)
call flutter.bat %*
