@echo off
setlocal enabledelayedexpansion

:: ============================================================
:: send_network_report.bat
:: Runs ipconfig /all, pulls out MAC address, IPv4 address, and
:: subnet mask for each network adapter, saves it to a text file,
:: and emails that file as an attachment.
::
:: SETUP:
::   1. Set EMAIL_ACCOUNT, RECIPIENT, and SUBJECT below.
::   2. Set EMAIL_APP_PASSWORD as an environment variable before
::      running (use the run_send_network_report.bat wrapper,
::      same pattern as the other scripts).
::   3. Requires curl.exe and certutil.exe - both built into
::      Windows 10/11 by default.
:: ============================================================

set "SMTP_SERVER=smtp.gmail.com"
set "SMTP_PORT=465"
set "EMAIL_ACCOUNT=okashaumar90@gmail.com"
set "RECIPIENT=122119ab@gmail.com"
set "SUBJECT=Network Configuration Report"

set "RAW_FILE=%TEMP%\ipconfig_raw.txt"
set "REPORT_FILE=%~dp0network_report.txt"
set "B64_FILE=%TEMP%\network_report_b64.txt"
set "B64_CLEAN=%TEMP%\network_report_b64_clean.txt"
set "MSG_FILE=%TEMP%\network_report_message.txt"
set "BOUNDARY=NETREPORT_BOUNDARY_7f3a9c"

if "%EMAIL_APP_PASSWORD%"=="" (
    echo ERROR: Set the EMAIL_APP_PASSWORD environment variable first.
    goto :end
)

where curl >nul 2>nul
if errorlevel 1 (
    echo ERROR: curl.exe not found. Install curl or update Windows.
    goto :end
)

where certutil >nul 2>nul
if errorlevel 1 (
    echo ERROR: certutil.exe not found. This should be built into Windows.
    goto :end
)

:: --- Step 1: Collect network info ---
echo Collecting network information...
ipconfig /all > "%RAW_FILE%"

(
    echo Network Configuration Report
    echo Computer: %COMPUTERNAME%
    echo Generated: %DATE% %TIME%
    echo ============================================================
    echo.
    findstr /C:"adapter" /C:"Physical Address" /C:"IPv4 Address" /C:"Subnet Mask" "%RAW_FILE%"
) > "%REPORT_FILE%"

if not exist "%REPORT_FILE%" (
    echo ERROR: Could not build the report file.
    goto :end
)

echo Report saved to: %REPORT_FILE%
echo ------------------------------------------------------------
type "%REPORT_FILE%"
echo ------------------------------------------------------------

:: --- Step 2: Base64-encode the report for attaching to the email ---
certutil -encode "%REPORT_FILE%" "%B64_FILE%" >nul
if errorlevel 1 (
    echo ERROR: Failed to encode the report for attachment.
    goto :end
)

:: certutil wraps output with -----BEGIN CERTIFICATE----- / -----END CERTIFICATE-----
:: lines - strip those, we only want the raw base64 body.
findstr /V "CERTIFICATE" "%B64_FILE%" > "%B64_CLEAN%"

:: --- Step 3: Build the MIME email with the report attached ---
(
    echo From: %EMAIL_ACCOUNT%
    echo To: %RECIPIENT%
    echo Subject: %SUBJECT%
    echo MIME-Version: 1.0
    echo Content-Type: multipart/mixed; boundary="%BOUNDARY%"
    echo.
    echo --%BOUNDARY%
    echo Content-Type: text/plain; charset="UTF-8"
    echo.
    echo Attached is the network configuration report for %COMPUTERNAME%.
    echo.
    echo --%BOUNDARY%
    echo Content-Type: text/plain; name="network_report.txt"
    echo Content-Disposition: attachment; filename="network_report.txt"
    echo Content-Transfer-Encoding: base64
    echo.
    type "%B64_CLEAN%"
    echo.
    echo --%BOUNDARY%--
) > "%MSG_FILE%"

:: --- Step 4: Send it ---
echo.
set /p CONFIRM=Send this report to %RECIPIENT%? Type YES to send: 
if /I not "!CONFIRM!"=="YES" (
    echo Cancelled. No email was sent.
    goto :end
)

curl -sS --url "smtps://%SMTP_SERVER%:%SMTP_PORT%" ^
     --ssl-reqd ^
     --mail-from "%EMAIL_ACCOUNT%" ^
     --mail-rcpt "%RECIPIENT%" ^
     --upload-file "%MSG_FILE%" ^
     --user "%EMAIL_ACCOUNT%:%EMAIL_APP_PASSWORD%"

if errorlevel 1 (
    echo.
    echo Something went wrong sending the email. Check the error output above.
) else (
    echo.
    echo Done - report sent to %RECIPIENT%.
    echo Report saved permanently at: %REPORT_FILE%
)

:: Clean up temp intermediates - the report itself in REPORT_FILE stays put.
if exist "%RAW_FILE%" del "%RAW_FILE%"
if exist "%B64_FILE%" del "%B64_FILE%"
if exist "%B64_CLEAN%" del "%B64_CLEAN%"
if exist "%MSG_FILE%" del "%MSG_FILE%"

:end
pause
endlocal