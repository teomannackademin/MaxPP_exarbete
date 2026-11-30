[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param()

#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
$ServerVHD = 'C:\VM\VMData'

if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue)) {
    throw 'Hyper-V PowerShell commands are unavailable. Run this on the Hyper-V host.'
}

$RootPath = [System.IO.Path]::GetFullPath($ServerVHD).TrimEnd('\')
$VMNames = @(
    Get-VM |
        Where-Object { $_.Name -match '^MaxPPVM\d+$' } |
        Select-Object -ExpandProperty Name
    Get-ChildItem -LiteralPath $RootPath -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^MaxPPVM\d+$' } |
        Select-Object -ExpandProperty Name
) | Sort-Object -Unique

if (-not $VMNames) {
    Write-Host "No MaxPPVM<number> VMs or folders found under '$RootPath'."
    return
}

foreach ($VMName in $VMNames) {
    $VMFolder = Join-Path $RootPath $VMName
    $VM = Get-VM -Name $VMName -ErrorAction SilentlyContinue

    if ($VM) {
        $DiskPaths = Get-VMHardDiskDrive -VM $VM |
            Where-Object { $_.Path } |
            Select-Object -ExpandProperty Path
        foreach ($DiskPath in $DiskPaths) {
            $FullDiskPath = [System.IO.Path]::GetFullPath($DiskPath)
            if (-not $FullDiskPath.StartsWith(
                    "$VMFolder\",
                    [System.StringComparison]::OrdinalIgnoreCase
                )) {
                throw "Leaving '$VMName' untouched: it has a disk outside '$VMFolder'."
            }
        }
    }

    if (-not $VM -and -not (Test-Path -LiteralPath $VMFolder)) {
        Write-Host "Nothing to remove for $VMName."
        continue
    }

    if ($PSCmdlet.ShouldProcess($VMName, "Remove Hyper-V VM and its folder '$VMFolder'")) {
        if ($VM) {
            if ($VM.State -ne 'Off') {
                Stop-VM -VM $VM -Confirm:$false
            }
            Remove-VM -VM $VM -Force -Confirm:$false
        }

        if (Test-Path -LiteralPath $VMFolder) {
            Remove-Item -LiteralPath $VMFolder -Recurse -Force
        }
    }
}
