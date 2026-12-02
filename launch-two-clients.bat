@echo off
setlocal
REM ============================================================
REM  Chatties - mo 2 client song song (Debug build).
REM  Lan dau se tu chay windeployqt de copy Qt DLL + plugin
REM  (gom QtMultimedia) cạnh exe, sau do chi can chay lai.
REM  Neu Qt cai o cho khac, sua QTDIR ben duoi.
REM ============================================================

set "QTDIR=C:\Qt\6.11.1\msvc2022_64"
set "SRC=%~dp0Code\Chatties"
set "BINDIR=%~dp0Code\Chatties\build\Desktop_Qt_6_11_1_MSVC2022_64bit-Debug"
set "EXE=%BINDIR%\Chatties.exe"

if not exist "%EXE%" (
    echo [X] Khong tim thay: %EXE%
    echo     Hay build client truoc.
    pause & exit /b 1
)
if not exist "%QTDIR%\bin\windeployqt.exe" (
    echo [X] Khong tim thay windeployqt tai: %QTDIR%\bin
    echo     Sua bien QTDIR trong file nay cho dung noi cai Qt.
    pause & exit /b 1
)

REM --- Deploy lan dau (neu chua co DLL Qt canh exe) ---
if not exist "%BINDIR%\Qt6QuickControls2d.dll" (
    echo Dang deploy Qt DLL + plugin lan dau...
    "%QTDIR%\bin\windeployqt.exe" --debug --qmldir "%SRC%" "%EXE%"
    echo Deploy xong.
)

set "PATH=%QTDIR%\bin;%PATH%"
echo Mo client 1...
start "Chatties #1" "%EXE%"
timeout /t 1 >nul
echo Mo client 2...
start "Chatties #2" "%EXE%"
timeout /t 2 >nul
endlocal
