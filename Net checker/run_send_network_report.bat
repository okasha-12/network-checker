@echo off
:: run_send_network_report.bat
:: Double-click THIS file instead of send_network_report.bat directly.
:: It sets the app password for this session, then calls the script.

set "EMAIL_APP_PASSWORD=wajlfbuefxmbxgto"

call "%~dp0send_network_report.bat"

pause