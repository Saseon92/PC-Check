@echo off
rem PC check (read-only). Double-click this file to run.
cd /d "%~dp0"
if exist "%~dp0pc-check.ps1" goto run
echo.
echo  [PC Check] pc-check.ps1 was not found next to this file.
echo  Please extract the whole ZIP file first, then run PC-Check-Start.bat in the extracted PC-Check folder.
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show([regex]::Unescape('\uc555\ucd95\uc744 \uba3c\uc800 \ud480\uc5b4 \uc8fc\uc138\uc694.\n\nPC-Check-Start.bat \ud30c\uc77c\ub9cc \ub530\ub85c \uc2e4\ud589\ub418\uc5b4, \uac19\uc774 \uc788\uc5b4\uc57c \ud558\ub294 pc-check.ps1 \ud30c\uc77c\uc744 \ucc3e\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4.\n\n\ubc1b\uc740 ZIP \ud30c\uc77c\uc744 \ub9c8\uc6b0\uc2a4 \uc624\ub978\ucabd \ubc84\ud2bc\uc73c\ub85c \ub20c\ub7ec [\uc555\ucd95 \ud480\uae30] \ub610\ub294 [\ubaa8\ub450 \uc555\ucd95 \ud480\uae30]\ub97c \uace0\ub978 \ub4a4, \ud480\ub9b0 PC-Check \ud3f4\ub354 \uc548\uc758 PC-Check-Start.bat\uc744 \uc2e4\ud589\ud558\uc138\uc694.'), 'PC Check', 'OK', 'Warning')"
pause
exit /b 1
:run
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pc-check.ps1"
if not "%errorlevel%"=="0" pause
