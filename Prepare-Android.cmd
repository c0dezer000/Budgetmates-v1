@echo off
setlocal
cd /d "%~dp0apps\mobile"
where flutter >nul 2>&1 || goto missing
if exist android goto check
if exist "%~dp0.flutter-stage\budgetmates" goto exists
call flutter create --no-pub --platforms=android --org local.budgetmates --project-name budgetmates "%~dp0.flutter-stage\budgetmates" || goto failed
xcopy "%~dp0.flutter-stage\budgetmates\android" "android\" /E /I /H /Y >nul || goto failed
:check
call flutter pub get || goto failed
call flutter analyze || goto failed
call flutter test || goto failed
call flutter devices
echo From apps\mobile run flutter run -d DEVICE_ID with your Android device.
pause
exit /b 0
:missing
echo Flutter was not found on PATH. Install Flutter and Android tooling first.
goto failed
:exists
echo Review .flutter-stage and move it aside before retrying.
:failed
echo Preparation incomplete. See the output above.
pause
exit /b 1
