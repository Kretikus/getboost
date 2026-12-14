@echo off
rem Builds Boost binaries with the MSVC v143 toolset (vc143) in the layout
rem expected by the builder project: <boost>\lib64-msvc-14.3 / lib32-msvc-14.3.
rem
rem Usage: build_vc143.bat [64] [32]          (default: 64)
rem
rem Optional environment variables:
rem   BOOST_ROOT_DIR  folder containing the extracted Boost sources as "boost"
rem                   (default: ..\..\..\boostorg relative to this script, which
rem                   matches Config.BoostDir in the builder project).
rem   ZLIB_SOURCE     zlib source folder; builds boost_zlib for iostreams.
rem                   If unset, zlib support is disabled.
rem   VS_INSTALL_DIR  Visual Studio installation that contains the v143 toolset
rem                   (default: detected with vswhere).
rem   JOBS            parallel build jobs (default: NUMBER_OF_PROCESSORS).

setlocal

set "SCRIPT_DIR=%~dp0"
if not defined BOOST_ROOT_DIR set "BOOST_ROOT_DIR=%SCRIPT_DIR%..\..\..\boostorg"
for %%I in ("%BOOST_ROOT_DIR%") do set "BOOST_ROOT_DIR=%%~fI"
set "SRC=%BOOST_ROOT_DIR%\boost"
set "ARCHS=%*"
if "%ARCHS%"=="" set "ARCHS=64"
if not defined JOBS set "JOBS=%NUMBER_OF_PROCESSORS%"

rem Boost's bootstrap calls scripts from the current directory by bare name.
set NoDefaultCurrentDirectoryInExePath=

if not exist "%SRC%\bootstrap.bat" (
  echo Boost sources not found in "%SRC%".
  exit /b 1
)

rem ---- locate a Visual Studio installation with the v143 toolset ----
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not defined VS_INSTALL_DIR for /f "usebackq delims=" %%I in (`"%VSWHERE%" -all -prerelease -products * -property installationPath`) do (
  if not defined VS_INSTALL_DIR if exist "%%I\VC\Auxiliary\Build\Microsoft.VCToolsVersion.v143.default.txt" set "VS_INSTALL_DIR=%%I"
)
rem Visual Studio 2022 ships v143 as its default toolset.
if not defined VS_INSTALL_DIR for /f "usebackq delims=" %%I in (`"%VSWHERE%" -all -prerelease -products * -version [17.0^,18.0^) -property installationPath`) do (
  if not defined VS_INSTALL_DIR set "VS_INSTALL_DIR=%%I"
)
if not defined VS_INSTALL_DIR (
  echo No Visual Studio installation with the v143 toolset was found.
  exit /b 1
)

set "VC_BUILD=%VS_INSTALL_DIR%\VC\Auxiliary\Build"
set "VERSION_FILE=%VC_BUILD%\Microsoft.VCToolsVersion.v143.default.txt"
if not exist "%VERSION_FILE%" set "VERSION_FILE=%VC_BUILD%\Microsoft.VCToolsVersion.default.txt"
set /p VC_TOOLS_VERSION=<"%VERSION_FILE%"
for /f "tokens=1,2 delims=." %%A in ("%VC_TOOLS_VERSION%") do set "VCVARS_VER=%%A.%%B"
echo Using MSVC %VC_TOOLS_VERSION% from "%VS_INSTALL_DIR%"

rem ---- generate the b2 user config ----
rem vcvars143.bat reads VS_INSTALL_DIR and VCVARS_VER from the environment.
set "CL_PATH=%VS_INSTALL_DIR%\VC\Tools\MSVC\%VC_TOOLS_VERSION%\bin\Hostx64\x64\cl.exe"
set "CL_PATH=%CL_PATH:\=/%"
set "SETUP=%SCRIPT_DIR%vcvars143.bat"
set "SETUP=%SETUP:\=/%"
set "USER_CONFIG=%BOOST_ROOT_DIR%\user-config-vc143.jam"
> "%USER_CONFIG%" echo using msvc : 14.3 : "%CL_PATH%" : ^<setup^>"%SETUP%" ;

rem ---- b2 options ----
set "COMMON=-j%JOBS% --user-config="%USER_CONFIG%" toolset=msvc-14.3 architecture=x86 threading=multi variant=debug,release --without-python --without-mpi --without-graph_parallel -sNO_BZIP2=1"
if defined ZLIB_SOURCE (
  set "COMMON=%COMMON% -sZLIB_SOURCE="%ZLIB_SOURCE%""
) else (
  set "COMMON=%COMMON% -sNO_ZLIB=1"
)

cd /d "%SRC%" || exit /b 1
if not exist b2.exe call bootstrap.bat || exit /b 1
b2 headers || exit /b 1

for %%A in (%ARCHS%) do (
  b2 %COMMON% address-model=%%A link=static runtime-link=static,shared --build-dir="%BOOST_ROOT_DIR%\build%%A" --stagedir="%BOOST_ROOT_DIR%\stage%%A" stage || exit /b 1
  b2 %COMMON% address-model=%%A link=shared runtime-link=shared --build-dir="%BOOST_ROOT_DIR%\build%%A" --stagedir="%BOOST_ROOT_DIR%\stage%%A" stage || exit /b 1
  if exist "%SRC%\lib%%A-msvc-14.3" rmdir /s /q "%SRC%\lib%%A-msvc-14.3"
  move "%BOOST_ROOT_DIR%\stage%%A\lib" "%SRC%\lib%%A-msvc-14.3" || exit /b 1
  rmdir /s /q "%BOOST_ROOT_DIR%\build%%A"
  rmdir /s /q "%BOOST_ROOT_DIR%\stage%%A"
)

echo Done. Libraries are in "%SRC%\lib*-msvc-14.3".
