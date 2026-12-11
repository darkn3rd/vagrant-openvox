@echo off
setlocal
if defined OPENVOX_CALLER_PATH set "PATH=%OPENVOX_CALLER_PATH%"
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
where "$PATH:mise" >nul 2>&1
if not errorlevel 1 call :check_shims
echo %heading%=== Development tools ===%reset%
call :check_version vagrant "Run mise run deps to install Vagrant with Chocolatey."
call :check_version make "Run choco install make -y, or install GNU Make through MSYS2."
call :check_version shellcheck "If mise installed it, check mise doctor and enable shell activation or shims; otherwise install ShellCheck with Chocolatey and ensure it is on PATH."
call :check_version gh "If mise installed it, check mise doctor and enable shell activation or shims; otherwise install GitHub CLI with Chocolatey and ensure it is on PATH."
where "$PATH:sh" >nul 2>&1
if errorlevel 1 call :fail "sh is not on PATH (installer dry-run tests)" "Install Git for Windows and make its usr\bin directory available on PATH."
set "vagrantEmbedded=%VAGRANT_EMBEDDED%"
if not defined vagrantEmbedded if defined ProgramW6432 set "vagrantEmbedded=%ProgramW6432%\Vagrant\embedded"
if not defined vagrantEmbedded set "vagrantEmbedded=%ProgramFiles%\Vagrant\embedded"
if not exist "%vagrantEmbedded%\mingw64\bin\ruby.exe" call :fail "Vagrant's embedded Ruby was not found for the unit tests" "Set VAGRANT_EMBEDDED to the embedded directory of your Vagrant installation."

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
set "executable="
for /f "delims=" %%P in ('where "$PATH:%~1" 2^>nul') do if not "%%~xP"=="" if not defined executable set "executable=%%P"
if not defined executable (
    echo   %red%[FAIL]%reset% %~1 is not on PATH
    echo          %~2
    set /a errors+=1
    exit /b 0
)
echo   %green%[OK]%reset% %~1 is on PATH (%executable%)
cmd.exe /d /c ""%executable%" --version" >nul 2>&1
if errorlevel 1 call :warn "%~1 --version failed at %executable%" "Run %~1 --version in your shell to see the error. For a mise shim, check mise which %~1."
exit /b 0

:check_shims
echo %heading%=== mise shims ===%reset%
set "shimDir=%LOCALAPPDATA%\mise\shims"
if defined MISE_DATA_DIR set "shimDir=%MISE_DATA_DIR%\shims"
if defined MISE_SHIMS_DIR set "shimDir=%MISE_SHIMS_DIR%"
powershell.exe -NoProfile -Command "$dir = [IO.Path]::GetFullPath($env:shimDir).TrimEnd([char]92); foreach ($entry in $env:Path.Split(';')) { if ($entry.Trim([char]34).Replace('/', [char]92).TrimEnd([char]92) -eq $dir) { exit 0 } }; exit 1"
if errorlevel 1 (
    call :warn "mise shims directory is not on PATH" "Add %shimDir% to your user PATH and reopen the shell."
) else (
    echo   %green%[OK]%reset% mise shims are on PATH
)
echo(
exit /b 0

:warn
echo   %orange%[WARN]%reset% %~1
echo          %~2
set /a warnings+=1
exit /b 0

:fail
echo   %red%[FAIL]%reset% %~1
echo          %~2
set /a errors+=1
exit /b 0
