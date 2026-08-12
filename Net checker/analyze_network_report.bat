@echo off
setlocal enabledelayedexpansion

:: ============================================================
:: analyze_network.bat
:: Reads network_report.txt (produced by send_network_report.bat)
:: and writes a network status analysis to report.txt.
:: ============================================================

set "REPORT_PATH=%~dp0network_report.txt"
set "OUT_PATH=%~dp0report.txt"
set "PS_SCRIPT=%TEMP%\analyze_network.ps1"

if not exist "%REPORT_PATH%" (
    echo ERROR: network_report.txt not found next to this script.
    echo Run send_network_report.bat first to generate it.
    goto :end
)

where powershell >nul 2>nul
if errorlevel 1 (
    echo ERROR: powershell.exe not found.
    goto :end
)

:: Write the analysis script to a temp .ps1 file
if exist "%PS_SCRIPT%" del "%PS_SCRIPT%"
echo function CidrFromMask($mask){>>"%PS_SCRIPT%"
echo if(-not $mask){return $null}>>"%PS_SCRIPT%"
echo $parts=$mask -split '\.'>>"%PS_SCRIPT%"
echo if($parts.Count -ne 4){return $null}>>"%PS_SCRIPT%"
echo $bits=0>>"%PS_SCRIPT%"
echo foreach($p in $parts){>>"%PS_SCRIPT%"
echo $v=[int]$p>>"%PS_SCRIPT%"
echo while($v -gt 0){$bits+=($v -band 1);$v=$v -shr 1}>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo return $bits>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo function ClassifyIP($ip){>>"%PS_SCRIPT%"
echo if(-not $ip){return @{Status='No IP assigned';Healthy=$false}}>>"%PS_SCRIPT%"
echo if($ip -match '^^169\.254\.'){return @{Status='APIPA / self-assigned - no DHCP response, likely disconnected';Healthy=$false}}>>"%PS_SCRIPT%"
echo if($ip -match '^^127\.'){return @{Status='Loopback address';Healthy=$true}}>>"%PS_SCRIPT%"
echo if($ip -match '^^10\.'){return @{Status='Private LAN address (10.0.0.0/8 range)';Healthy=$true}}>>"%PS_SCRIPT%"
echo if($ip -match '^^172\.(1[6-9]^|2[0-9]^|3[0-1])\.'){return @{Status='Private LAN address (172.16.0.0/12 range)';Healthy=$true}}>>"%PS_SCRIPT%"
echo if($ip -match '^^192\.168\.'){return @{Status='Private LAN address (192.168.0.0/16 range)';Healthy=$true}}>>"%PS_SCRIPT%"
echo return @{Status='Public IP address';Healthy=$true}>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo $ReportPath=$env:REPORT_PATH>>"%PS_SCRIPT%"
echo $OutPath=$env:OUT_PATH>>"%PS_SCRIPT%"
echo if(-not (Test-Path $ReportPath)){>>"%PS_SCRIPT%"
echo "Could not find $ReportPath - run send_network_report.bat first." ^| Out-File -FilePath $OutPath -Encoding UTF8>>"%PS_SCRIPT%"
echo exit>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo $lines=Get-Content -Path $ReportPath>>"%PS_SCRIPT%"
echo $adapters=@()>>"%PS_SCRIPT%"
echo $current=$null>>"%PS_SCRIPT%"
echo foreach($line in $lines){>>"%PS_SCRIPT%"
echo if($line -match '^^\S.*[Aa]dapter'){>>"%PS_SCRIPT%"
echo if($current){$adapters+=$current}>>"%PS_SCRIPT%"
echo $name=$line.TrimEnd(':').Trim()>>"%PS_SCRIPT%"
echo $current=[PSCustomObject]@{Name=$name;MAC=$null;IP=$null;Mask=$null}>>"%PS_SCRIPT%"
echo }elseif($current){>>"%PS_SCRIPT%"
echo if($line -match 'Physical Address[.\s]*:\s*(.+)'){$current.MAC=$matches[1].Trim()}>>"%PS_SCRIPT%"
echo elseif($line -match 'IPv4 Address[.\s]*:\s*([\d\.]+)'){$current.IP=$matches[1].Trim()}>>"%PS_SCRIPT%"
echo elseif($line -match 'Subnet Mask[.\s]*:\s*([\d\.]+)'){$current.Mask=$matches[1].Trim()}>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo if($current){$adapters+=$current}>>"%PS_SCRIPT%"
echo $totalAdapters=$adapters.Count>>"%PS_SCRIPT%"
echo $activeCount=0>>"%PS_SCRIPT%"
echo $apipaCount=0>>"%PS_SCRIPT%"
echo $noIpCount=0>>"%PS_SCRIPT%"
echo $out=New-Object System.Text.StringBuilder>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('Network Status Report')>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("Computer: $env:COMPUTERNAME")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("Generated: $(Get-Date)")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("Source file: $ReportPath")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('============================================================')>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('')>>"%PS_SCRIPT%"
echo $details=New-Object System.Text.StringBuilder>>"%PS_SCRIPT%"
echo foreach($a in $adapters){>>"%PS_SCRIPT%"
echo $cls=ClassifyIP $a.IP>>"%PS_SCRIPT%"
echo if($cls.Status -eq 'No IP assigned'){$noIpCount++}>>"%PS_SCRIPT%"
echo elseif($cls.Status -like 'APIPA*'){$apipaCount++}>>"%PS_SCRIPT%"
echo else{$activeCount++}>>"%PS_SCRIPT%"
echo $cidr=CidrFromMask $a.Mask>>"%PS_SCRIPT%"
echo [void]$details.AppendLine('------------------------------------------------------------')>>"%PS_SCRIPT%"
echo [void]$details.AppendLine("Adapter: $($a.Name)")>>"%PS_SCRIPT%"
echo [void]$details.AppendLine("  MAC Address:  $(if($a.MAC){$a.MAC}else{'(not found)'})")>>"%PS_SCRIPT%"
echo [void]$details.AppendLine("  IPv4 Address: $(if($a.IP){$a.IP}else{'(none)'})")>>"%PS_SCRIPT%"
echo if($a.Mask){>>"%PS_SCRIPT%"
echo [void]$details.AppendLine("  Subnet Mask:  $($a.Mask) (/$cidr)")>>"%PS_SCRIPT%"
echo }else{>>"%PS_SCRIPT%"
echo [void]$details.AppendLine('  Subnet Mask:  (none)')>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo [void]$details.AppendLine("  Status: $($cls.Status)")>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('Summary')>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("  Adapters found:          $totalAdapters")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("  Active (working) IP:     $activeCount")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("  APIPA / no DHCP:         $apipaCount")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine("  No IP assigned:          $noIpCount")>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('')>>"%PS_SCRIPT%"
echo if($activeCount -gt 0){>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('Overall status: NETWORK OK - at least one adapter has a valid IP address.')>>"%PS_SCRIPT%"
echo }elseif($apipaCount -gt 0){>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('Overall status: NETWORK ISSUE - adapter(s) got an APIPA address, meaning no response from DHCP. Check cable/Wi-Fi connection and router.')>>"%PS_SCRIPT%"
echo }else{>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('Overall status: NO CONNECTION - no adapters have an assigned IP address.')>>"%PS_SCRIPT%"
echo }>>"%PS_SCRIPT%"
echo [void]$out.AppendLine('')>>"%PS_SCRIPT%"
echo [void]$out.Append($details.ToString())>>"%PS_SCRIPT%"
echo $out.ToString() ^| Out-File -FilePath $OutPath -Encoding UTF8>>"%PS_SCRIPT%"
echo Write-Output "Report written to $OutPath">>"%PS_SCRIPT%"

:: Run the analysis
echo Analyzing network_report.txt...
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%"

if exist "%OUT_PATH%" (
    echo.
    echo ------------------------------------------------------------
    type "%OUT_PATH%"
    echo ------------------------------------------------------------
) else (
    echo ERROR: report.txt was not created. Something went wrong.
)

:: Clean up the temp script
if exist "%PS_SCRIPT%" del "%PS_SCRIPT%"

:end
pause
endlocal