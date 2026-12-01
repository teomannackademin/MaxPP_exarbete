# Define the locations of the base VHD, Windows Server ISO, and unattended answer file.
$ServerDisk = Join-Path $PSScriptRoot 'Diskar\Server2022-Base.vhd'
$ServerIso = Join-Path $PSScriptRoot 'Diskar\WinSrv2022.iso'
$UnattendPath = Join-Path $PSScriptRoot 'Unattend.xml'

# Only create the base VHD when the prepared disk image does not already exist.
if (-not (Test-Path -LiteralPath $ServerDisk)) {
    # Verify that both required source files are available before starting disk creation.
    if (-not (Test-Path -LiteralPath $ServerIso)) {
        throw "ISO not found: $ServerIso"
    }
    if (-not (Test-Path -LiteralPath $UnattendPath)) {
        throw "Answer file not found: $UnattendPath"
    }

    # Mount the ISO and locate the Windows image file within the installation media.
    Mount-DiskImage -ImagePath $ServerIso | Out-Null
    $IsoDriveLetter = (Get-DiskImage -ImagePath $ServerIso | Get-Volume).DriveLetter
    $IsoRoot = $IsoDriveLetter + ':\'
    $InstallWim = Join-Path $IsoRoot 'sources\install.wim'

    # Inspect the available Windows editions and select image index 2 for installation.
    $Images = Get-WindowsImage -ImagePath $InstallWim
    $ImageIndex = 2
    $SelectedImage = $Images | Where-Object { $_.ImageIndex -eq $ImageIndex }

    # Stop with a clear error if the selected Windows edition is missing.
    if (-not $SelectedImage) {
        throw "Image index $ImageIndex was not found in '$InstallWim'."
    }

    Write-Host "Using image index $ImageIndex`: $($SelectedImage.ImageName)"

    # Create and mount a new 40 GB dynamically expanding VHD.
    New-VHD -Path $ServerDisk -SizeBytes 40GB -Dynamic | Out-Null
    $Disk = Mount-VHD -Path $ServerDisk -PassThru | Get-Disk

    # Initialize the mounted VHD with the legacy BIOS-compatible MBR partition style.
    Initialize-Disk -Number $Disk.Number -PartitionStyle MBR | Out-Null

    # Create and format the active 500 MB system partition.
    $SystemPartition = New-Partition `
        -DiskNumber $Disk.Number `
        -Size 500MB `
        -IsActive `
        -AssignDriveLetter

    Format-Volume -Partition $SystemPartition -FileSystem NTFS `
        -NewFileSystemLabel 'System' -Confirm:$false -Force | Out-Null

    # Create and format the remaining disk space as the Windows partition.
    $WindowsPartition = New-Partition `
        -DiskNumber $Disk.Number `
        -UseMaximumSize `
        -AssignDriveLetter

    Format-Volume -Partition $WindowsPartition -FileSystem NTFS `
        -NewFileSystemLabel 'Windows' -Confirm:$false -Force | Out-Null

    # Build drive-root paths for the system and Windows partitions.
    $SystemRoot = $SystemPartition.DriveLetter + ':\'
    $WindowsRoot = $WindowsPartition.DriveLetter + ':\'

    # Apply the selected Windows image to the Windows partition.
    & dism.exe /Apply-Image "/ImageFile:$InstallWim" `
        "/Index:$ImageIndex" "/ApplyDir:$WindowsRoot" /CheckIntegrity
    if ($LASTEXITCODE -ne 0) {
        throw "DISM failed with exit code $LASTEXITCODE."
    }

    # Create BIOS boot files so the new VHD can start Windows.
    & bcdboot.exe (Join-Path $WindowsRoot 'Windows') /s $SystemRoot /f BIOS
    if ($LASTEXITCODE -ne 0) {
        throw "BCDBoot failed with exit code $LASTEXITCODE."
    }

    # Copy the unattended answer file into the Windows Panther setup directory.
    $PantherPath = Join-Path $WindowsRoot 'Windows\Panther'
    New-Item -ItemType Directory -Path $PantherPath -Force | Out-Null
    Copy-Item -LiteralPath $UnattendPath `
        -Destination (Join-Path $PantherPath 'unattend.xml')

    # Dismount the completed VHD and installation ISO.
    Dismount-VHD -Path $ServerDisk
    Dismount-DiskImage -ImagePath $ServerIso
}
