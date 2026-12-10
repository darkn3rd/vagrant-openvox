@echo off
setlocal
set "errors=0"
set "warnings=0"
set "green="
set "red="
set "orange="
set "heading="
set "reset="
if not defined NO_COLOR call :enable_color

echo OpenVox host doctor (Windows %PROCESSOR_ARCHITECTURE%)
echo(
echo %heading%=== Development tools ===%reset%
call :check_version vagrant "Run mise run deps to install Vagrant with Chocolatey."
call :check_version make "Run choco install make -y, or install GNU Make through MSYS2."
call :check_version shellcheck "Run mise install to install ShellCheck."
where gh >nul 2>&1
if errorlevel 1 call :warn "gh is missing (used for GitHub releases)" "Run mise install to install GitHub CLI."
where sh >nul 2>&1
if errorlevel 1 if not exist "%ProgramW6432%\Git\usr\bin\sh.exe" if not exist "%ProgramFiles%\Git\usr\bin\sh.exe" call :warn "sh is unavailable (installer dry-run tests)" "Install Git for Windows or pass the shell path to test\installer\run.ps1 with -Shell."
set "vagrantEmbedded=%VAGRANT_EMBEDDED%"
if not defined vagrantEmbedded if defined ProgramW6432 set "vagrantEmbedded=%ProgramW6432%\Vagrant\embedded"
if not defined vagrantEmbedded set "vagrantEmbedded=%ProgramFiles%\Vagrant\embedded"
if not exist "%vagrantEmbedded%\mingw64\bin\ruby.exe" call :warn "Vagrant's embedded Ruby was not found for the unit tests" "Set VAGRANT_EMBEDDED to the embedded directory of your Vagrant installation."

echo(
echo %heading%=== Integration provider ===%reset%
if not defined PROVIDER set "PROVIDER=virtualbox"
if /i "%PROVIDER%"=="virtualbox" (
    call :check_version VBoxManage "Run choco install virtualbox -y and make sure VBoxManage is on PATH."
) else (
    call :warn "A provider other than VirtualBox is selected" "This doctor only checks VirtualBox."
)

echo(
echo %errors% error(s), %warnings% warning(s)
if %errors% neq 0 exit /b 1
exit /b 0

:enable_color
if /i "%TERM%"=="dumb" exit /b 0
powershell.exe -NoProfile -Command "if ([Console]::IsOutputRedirected) { exit 1 }"
if errorlevel 1 exit /b 0
rem Capture the ANSI escape character from cmd's prompt formatter.
for /f "delims=#" %%E in ('"prompt #$E# & for %%B in (1) do rem"') do (
    set "green=%%E[32m"
    set "red=%%E[31m"
    set "orange=%%E[38;5;214m"
    set "heading=%%E[1;36m"
    set "reset=%%E[0m"
)
exit /b 0

:check_version
cmd.exe /d /c "%~1 --version" >nul 2>&1
if errorlevel 1 (
    echo   %red%[FAIL]%reset% %~1 is missing or could not report its version
    echo          %~2
    set /a errors+=1
) else (
    echo   %green%[OK]%reset% %~1
)
exit /b 0

:warn
echo   %orange%[WARN]%reset% %~1
echo          %~2
set /a warnings+=1
exit /b 0
