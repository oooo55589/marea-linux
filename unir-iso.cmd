@echo off
rem Une las partes de la ISO que haya en esta carpeta y comprueba su SHA256.
setlocal enabledelayedexpansion
chcp 65001 >nul
cd /d "%~dp0"
for %%f in (marea-*.iso.sha256) do set "suma=%%f"
if not defined suma echo Falta el archivo .iso.sha256 en esta carpeta.& pause & exit /b 1
set "iso=%suma:.sha256=%"
if not exist "%iso%.0.parte" echo Faltan los archivos .parte en esta carpeta.& pause & exit /b 1
set "partes="
for /f "delims=" %%f in ('dir /b /on "%iso%.*.parte"') do if defined partes (set "partes=!partes!+"%%f"") else set "partes="%%f""
echo Uniendo las partes. Tarda unos minutos.
copy /b /y !partes! "%iso%" >nul || (echo No se han podido unir. Mira si queda sitio en el disco.& pause & exit /b 1)
set /p linea=<"%suma%"
set "esperada=!linea:~0,64!"
for /f "skip=1 delims=" %%h in ('certutil -hashfile "%iso%" SHA256') do if not defined real set "real=%%h"
set "real=!real: =!"
if /i "!real!"=="!esperada!" (echo Lista y correcta: %iso%) else (echo La ISO NO esta bien. Borrala y vuelve a descargar las partes.& pause & exit /b 1)
pause
