@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "csc=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%csc%" set "csc=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
"%csc%" /nologo /noconfig /target:winexe /platform:anycpu /optimize+ /win32manifest:exo.manifest /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:System.Web.Extensions.dll "/out:EXO Launcher.exe" ExoLauncher.cs
set "result=%errorlevel%"
popd
exit /b %result%
