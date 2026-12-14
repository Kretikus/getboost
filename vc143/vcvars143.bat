@echo off
rem Setup script used by b2 (see build_vc143.bat): loads the MSVC v143 toolset
rem even when a newer Visual Studio with a newer default toolset is installed.
rem b2 passes the target architecture (x86 / amd64) as the argument.
call "%VS_INSTALL_DIR%\VC\Auxiliary\Build\vcvarsall.bat" %* -vcvars_ver=%VCVARS_VER%
