@echo off
title PharmaCare - Drug Inventory System
echo ============================================
echo  PharmaCare Drug Inventory System
echo  Searching for R installation...
echo ============================================

:: Search common R install locations
set RSCRIPT=
for /d %%v in ("C:\Program Files\R\R-*") do set RSCRIPT="%%v\bin\Rscript.exe"
if exist %RSCRIPT% goto :run

for /d %%v in ("C:\Program Files (x86)\R\R-*") do set RSCRIPT="%%v\bin\Rscript.exe"
if exist %RSCRIPT% goto :run

:: Check RStudio's bundled R
for /d %%v in ("C:\Program Files\RStudio\R\R-*") do set RSCRIPT="%%v\bin\Rscript.exe"
if exist %RSCRIPT% goto :run

for /d %%v in ("C:\Program Files\Posit\RStudio\R\R-*") do set RSCRIPT="%%v\bin\Rscript.exe"
if exist %RSCRIPT% goto :run

:: Try registry
for /f "tokens=2*" %%a in ('reg query "HKLM\SOFTWARE\R-core\R" /v "InstallPath" 2^>nul') do set RBASE=%%b
if defined RBASE (
  set RSCRIPT="%RBASE%\bin\Rscript.exe"
  if exist %RSCRIPT% goto :run
)

for /f "tokens=2*" %%a in ('reg query "HKCU\SOFTWARE\R-core\R" /v "InstallPath" 2^>nul') do set RBASE=%%b
if defined RBASE (
  set RSCRIPT="%RBASE%\bin\Rscript.exe"
  if exist %RSCRIPT% goto :run
)

echo.
echo ERROR: R installation not found automatically.
echo.
echo Please run manually in RStudio Console:
echo   setwd("path/to/drug-inventory-system")
echo   source("app.R")
echo.
pause
exit /b 1

:run
echo Found R at: %RSCRIPT%
echo Starting PharmaCare app...
echo The app will open in your browser automatically.
echo Press Ctrl+C in this window to stop the app.
echo.
cd /d "%~dp0"
%RSCRIPT% -e "setwd(normalizePath('.')); shiny::runApp('.', launch.browser=TRUE)"
pause
