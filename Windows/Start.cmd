@echo off
setlocal
pushd "%~dp0" || (
  echo Cannot open the Mintu folder. Extract the ZIP first.
  pause
  exit /b 1
)
echo [1/3] Building Mintu with all five characters...
set "FX=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319"
if not exist "%FX%\csc.exe" set "FX=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319"
if not exist "%FX%\csc.exe" (
  echo Microsoft .NET Framework 4.8 compiler is required.
  goto failed
)
for %%I in (Mintu.cs skin0.png skin1.png skin2.png skin3.png skin4.png) do (
  if not exist "%%I" (
    echo Missing %%I. Extract the entire ZIP to a new folder without renaming files.
    goto failed
  )
)
"%FX%\csc.exe" /nologo /target:winexe /codepage:65001 /optimize+ /out:Mintu.exe ^
 /reference:"%FX%\WPF\WindowsBase.dll" /reference:"%FX%\WPF\PresentationCore.dll" ^
 /reference:"%FX%\WPF\PresentationFramework.dll" /reference:System.Xaml.dll ^
 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll ^
 /resource:skin0.png,skin0.png /resource:skin1.png,skin1.png /resource:skin2.png,skin2.png ^
 /resource:skin3.png,skin3.png /resource:skin4.png,skin4.png Mintu.cs > Mintu-build.log 2>&1
if errorlevel 1 (
  type Mintu-build.log
  echo Build failed. Close Mintu first. See Mintu-build.log in this folder.
  goto failed
)
echo [2/3] Checking all five embedded skins...
start "" /wait "%CD%\Mintu.exe" --check
if errorlevel 1 (
  echo Skin check failed. See "%LOCALAPPDATA%\Mintu\Mintu.log"
  echo Extract the full ZIP into a fresh folder to restore all skins.
  echo Press a key to try launching with the available skins.
  pause
)
echo [3/3] Starting Mintu. Alt+Shift+F selects Femme Soule.
set "MINTU_READY=%TEMP%\Mintu-%RANDOM%-%RANDOM%.ready"
start "" "%CD%\Mintu.exe" --start
if errorlevel 1 goto failed
for /L %%N in (1,1,15) do (
  if exist "%MINTU_READY%" goto ready
  timeout /t 1 /nobreak >nul
)
echo Mintu did not confirm startup. Check the error dialog or this log:
echo "%LOCALAPPDATA%\Mintu\Mintu.log"
goto failed

:ready
del "%MINTU_READY%" >nul 2>&1
popd
exit /b 0

:failed
pause
popd
exit /b 1
