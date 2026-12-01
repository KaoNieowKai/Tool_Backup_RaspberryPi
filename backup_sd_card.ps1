param(
    [string]$OutputDir = $PSScriptRoot,
    [string]$FileName = 'sd_backup.img',
    [int]$DiskNumber = -1,
    [int64]$StartMB = 0,
    [int]$ReportEveryMB = 16
)

$ErrorActionPreference = 'Stop'

# 1. Verify Administrator privileges (required to read raw \\.\PHYSICALDRIVE)
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host 'ERROR: Please run PowerShell as Administrator.' -ForegroundColor Red
    exit 1
}

# 2. Locate target USB disk / SD card
$usbDisks = @(Get-Disk | Where-Object { $_.BusType -eq 'USB' -and $_.Size -gt 1GB })
if ($usbDisks.Count -eq 0) {
    Write-Host 'ERROR: No USB SD card or drive detected. Please plug in the card reader and retry.' -ForegroundColor Red
    Get-Disk | Select-Object Number, FriendlyName, BusType, IsOffline, OperationalStatus, Size | Format-Table -AutoSize
    exit 1
}

if ($DiskNumber -ge 0) {
    $disk = $usbDisks | Where-Object { $_.Number -eq $DiskNumber } | Select-Object -First 1
    if (-not $disk) {
        Write-Host "ERROR: USB disk #$DiskNumber not found. Available USB disks:" -ForegroundColor Red
        $usbDisks | Select-Object Number, FriendlyName, @{N='SizeGB';E={[math]::Round($_.Size / 1GB, 2)}} | Format-Table -AutoSize
        exit 1
    }
} elseif ($usbDisks.Count -gt 1) {
    Write-Host 'Multiple USB disks detected. Re-run with -DiskNumber <Number> to pick one:' -ForegroundColor Yellow
    $usbDisks | Select-Object Number, FriendlyName, @{N='SizeGB';E={[math]::Round($_.Size / 1GB, 2)}} | Format-Table -AutoSize
    exit 1
} else {
    $disk = $usbDisks[0]
}

$diskIndex = [int]$disk.Number
$devicePath = "\\.\PHYSICALDRIVE$diskIndex"
$totalBytes = [int64]$disk.Size

Write-Host "Found USB Drive: $devicePath ($($disk.FriendlyName), $([math]::Round($totalBytes / 1GB, 2)) GB, $totalBytes bytes)" -ForegroundColor Cyan

if ($disk.IsOffline) {
    Write-Host 'Bringing disk online...' -ForegroundColor Yellow
    Set-Disk -Number $diskIndex -IsOffline $false
}

# 3. Prepare output directory & check free space on target drive
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = (Get-Location).Path
}
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$resolvedDir = (Resolve-Path $OutputDir).Path
$outFile = Join-Path $resolvedDir $FileName
$statusFile = Join-Path $resolvedDir 'backup_progress.txt'

$driveLetter = [System.IO.Path]::GetPathRoot($resolvedDir).Substring(0, 1)
$targetDrive = Get-PSDrive -Name $driveLetter
if ($StartMB -eq 0 -and $targetDrive.Free -lt ($totalBytes + 512MB)) {
    Write-Host "ERROR: Not enough free space on ${driveLetter}:\ (Need ~$([math]::Round($totalBytes / 1GB, 2)) GB, Free $([math]::Round($targetDrive.Free / 1GB, 2)) GB)" -ForegroundColor Red
    exit 1
}

$startOffset = [int64]$StartMB * 1MB
if ($startOffset -ge $totalBytes) {
    Write-Host "ERROR: StartMB ($StartMB) is beyond disk size." -ForegroundColor Red
    exit 1
}

Write-Host "Saving raw backup image to: $outFile (Start offset: $StartMB MB)" -ForegroundColor Green
Write-Host 'Tip: Do NOT click inside the PowerShell window (QuickEdit pauses output). Press Esc/Enter if paused.' -ForegroundColor Yellow

$chunkSize = 4194304 # 4 MB (sector-aligned)
$reportStepBytes = [int64]$ReportEveryMB * 1MB
$buffer = New-Object byte[] $chunkSize
$sectorBuf = New-Object byte[] 512
$badSectors = 0
$copied = $startOffset
$lastReport = $startOffset
$sw = [System.Diagnostics.Stopwatch]::StartNew()

$inStream = [System.IO.File]::Open($devicePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
$outMode = if ($StartMB -gt 0 -and (Test-Path $outFile)) { [System.IO.FileMode]::OpenOrCreate } else { [System.IO.FileMode]::Create }
$outStream = [System.IO.File]::Open($outFile, $outMode, [System.IO.FileAccess]::Write, [System.IO.FileShare]::Read)

try {
    if ($startOffset -gt 0) {
        $inStream.Position = $startOffset
        $outStream.Position = $startOffset
    }

    while ($copied -lt $totalBytes) {
        $remaining = $totalBytes - $copied
        $toRead = if ($remaining -lt $chunkSize) { [int]$remaining } else { $chunkSize }
        try {
            $read = 0
            while ($read -lt $toRead) {
                $n = $inStream.Read($buffer, $read, $toRead - $read)
                if ($n -eq 0) { break }
                $read += $n
            }
            if ($read -eq 0) { break }
            $outStream.Write($buffer, 0, $read)
            $copied += $read
        } catch {
            Write-Host ("  [!] Read error around {0} MB - scanning sector-by-sector..." -f [math]::Round($copied / 1MB, 1)) -ForegroundColor Yellow
            $endOffset = $copied + $toRead
            while ($copied -lt $endOffset) {
                $remEnd = $endOffset - $copied
                $sRead = if ($remEnd -lt 512) { [int]$remEnd } else { 512 }
                try {
                    $inStream.Position = $copied
                    $n = $inStream.Read($sectorBuf, 0, $sRead)
                    if ($n -eq 0) { break }
                    $outStream.Write($sectorBuf, 0, $n)
                    $copied += $n
                } catch {
                    $badSectors++
                    [Array]::Clear($sectorBuf, 0, $sRead)
                    $outStream.Write($sectorBuf, 0, $sRead)
                    $copied += $sRead
                }
            }
            $inStream.Position = $copied
        }

        $pct = [math]::Round(($copied * 100.0) / $totalBytes, 1)
        $mbDone = [math]::Round($copied / 1MB, 0)
        $mbTotal = [math]::Round($totalBytes / 1MB, 0)
        $sessionBytes = $copied - $startOffset
        $speed = if ($sw.Elapsed.TotalSeconds -gt 0) { [math]::Round(($sessionBytes / 1MB) / $sw.Elapsed.TotalSeconds, 1) } else { 0 }

        Write-Progress -Activity 'Backing up USB Drive / SD Card' -Status "$mbDone / $mbTotal MB ($pct%) | $speed MB/s | Bad sectors: $badSectors" -PercentComplete ([Math]::Min(100, $pct))

        if (($copied - $lastReport) -ge $reportStepBytes -or $copied -eq $totalBytes) {
            $lastReport = $copied
            $outStream.Flush()
            $line = "Progress: {0}% ({1} / {2} MB) @ {3} MB/s | Bad sectors: {4}" -f $pct, $mbDone, $mbTotal, $speed, $badSectors
            Write-Host $line
            Set-Content -Path $statusFile -Value ("$(Get-Date -Format 'HH:mm:ss') $line")
        }
    }
} finally {
    Write-Progress -Activity 'Backing up USB Drive / SD Card' -Completed
    $outStream.Flush()
    $outStream.Dispose()
    $inStream.Dispose()
}

$sw.Stop()
Write-Host ''
Write-Host ("DONE in {0}s! Saved to {1} (Bad sectors: {2})" -f [math]::Round($sw.Elapsed.TotalSeconds, 1), $outFile, $badSectors) -ForegroundColor Green
Set-Content -Path $statusFile -Value ("$(Get-Date -Format 'HH:mm:ss') DONE ($totalBytes bytes, Bad sectors: $badSectors)")
