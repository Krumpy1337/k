@echo off
rem k-build ^<sources...^> [target] -o ^<exe^>
rem Override the tools with KBUILD_AS and KBUILD_GCC.
rem UNVERIFIED: this script has never been run. The build machine has no Windows
rem and no wine; only its presence (with CRLF endings) in the MSI is checked.
setlocal EnableExtensions DisableDelayedExpansion

set "BIN=%~dp0"
for %%I in ("%BIN%..") do set "PREFIX=%%~fI"
set "K=%BIN%k.exe"
set "RT=%PREFIX%\lib\k_rt_win.o"

if not defined KBUILD_AS (
  set "KBUILD_AS=x86_64-w64-mingw32-as"
  where x86_64-w64-mingw32-as >nul 2>nul || set "KBUILD_AS=as"
)
if not defined KBUILD_GCC (
  set "KBUILD_GCC=x86_64-w64-mingw32-gcc"
  where x86_64-w64-mingw32-gcc >nul 2>nul || set "KBUILD_GCC=gcc"
)

set "OUT="
set "ARGS="
:parse
if "%~1"=="" goto parsed
if "%~1"=="-o" (
  if "%~2"=="" (
    echo k-build: -o needs a file name 1>&2
    exit /b 2
  )
  set "OUT=%~2"
  shift
  shift
  goto parse
)
set "ARGS=%ARGS% %1"
shift
goto parse
:parsed

if not defined OUT (
  echo k-build: usage: k-build ^<sources...^> [target] -o ^<exe^> 1>&2
  exit /b 2
)
if not defined ARGS (
  echo k-build: no source files given 1>&2
  exit /b 2
)
if not exist "%K%" (
  echo k-build: compiler not found at %K% 1>&2
  exit /b 2
)
if not exist "%RT%" (
  echo k-build: runtime not found at %RT% 1>&2
  exit /b 2
)
where "%KBUILD_AS%" >nul 2>nul || (
  echo k-build: assembler '%KBUILD_AS%' not found; install mingw-w64 and add its bin folder to PATH 1>&2
  exit /b 2
)
where "%KBUILD_GCC%" >nul 2>nul || (
  echo k-build: linker driver '%KBUILD_GCC%' not found; install mingw-w64 and add its bin folder to PATH 1>&2
  exit /b 2
)

set "TMPD=%TEMP%\k-build-%RANDOM%%RANDOM%"
mkdir "%TMPD%" || exit /b 2

"%K%" compile %ARGS% -o "%TMPD%\out.s"
if errorlevel 1 goto fail
"%KBUILD_AS%" --64 -o "%TMPD%\out.o" "%TMPD%\out.s"
if errorlevel 1 goto fail
"%KBUILD_GCC%" -nostdlib -Wl,--no-insert-timestamp -Wl,-e,k_rt_entry -o "%OUT%" "%TMPD%\out.o" "%RT%" -lkernel32
if errorlevel 1 goto fail

rd /s /q "%TMPD%"
exit /b 0

:fail
set "RC=%ERRORLEVEL%"
rd /s /q "%TMPD%"
exit /b %RC%
