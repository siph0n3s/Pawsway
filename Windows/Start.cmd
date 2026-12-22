@echo off
setlocal
pushd "%~dp0" || (
  echo Cannot open the Pawsway folder. Extract the ZIP first.
  pause
  exit /b 1
)
echo [1/3] Building Pawsway with all five characters...
set "FX=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319"
if not exist "%FX%\csc.exe" set "FX=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319"
if not exist "%FX%\csc.exe" (
  echo Microsoft .NET Framework 4.8 compiler is required.
  goto failed
)
setlocal EnableDelayedExpansion
set "assets="
for %%S in (Mint Peach Lilac Frost FemmeSoule) do (
  set "actions=Idle Run Sleep Sit Dance Drink Grabbed Carry Dangle"
  if "%%S"=="FemmeSoule" set "actions=!actions! ExtraA ExtraB Climb Jump Fall Land Stretch Wave SitDown Rise Startle Sulk Listen"
  for %%A in (!actions!) do (
    if not exist "Skins\%%S\%%A.png" (
      echo Missing Skins\%%S\%%A.png. Extract the entire ZIP first.
      goto failed
    )
    set "assets=!assets! /resource:Skins\%%S\%%A.png,%%S.%%A.png"
  )
)
"%FX%\csc.exe" /nologo /target:winexe /codepage:65001 /optimize+ /out:Pawsway.exe ^
 /reference:"%FX%\WPF\WindowsBase.dll" /reference:"%FX%\WPF\PresentationCore.dll" ^
 /reference:"%FX%\WPF\PresentationFramework.dll" /reference:System.Xaml.dll ^
 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll ^
 /resource:EventArt.png,EventArt.png /resource:Reactions.bin,Reactions.bin !assets! /win32manifest:Pawsway.manifest Appearance.cs SystemEvents.cs Desktop.cs Behavior.cs Pawsway.cs > Pawsway-build.log 2>&1
if errorlevel 1 (
  type Pawsway-build.log
  echo Build failed. Close Pawsway first. See Pawsway-build.log in this folder.
  goto failed
)
endlocal
echo [2/3] Checking all five embedded skins...
start "" /wait "%CD%\Pawsway.exe" --check
if errorlevel 1 (
  echo Skin check failed. See "%LOCALAPPDATA%\Pawsway\Pawsway.log"
  echo Extract the full ZIP into a fresh folder to restore all skins.
  echo Press a key to try launching with the available skins.
  pause
)
echo [3/3] Starting Pawsway. Alt+Shift+F selects Femme Soule.
set "PAWSWAY_READY=%TEMP%\Pawsway-%RANDOM%-%RANDOM%.ready"
start "" "%CD%\Pawsway.exe" --start
if errorlevel 1 goto failed
for /L %%N in (1,1,15) do (
  if exist "%PAWSWAY_READY%" goto ready
  timeout /t 1 /nobreak >nul
)
echo Pawsway did not confirm startup. Check the error dialog or this log:
echo "%LOCALAPPDATA%\Pawsway\Pawsway.log"
goto failed

:ready
del "%PAWSWAY_READY%" >nul 2>&1
popd
exit /b 0

:failed
pause
popd
exit /b 1
