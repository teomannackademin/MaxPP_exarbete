# Define the paths for the Windows 10 client VHD, ISO, and answer file.
$Win10Disk = Join-Path $PSScriptRoot 'Diskar\Win10-Client-Base.vhd'
$Win10Iso = Join-Path $PSScriptRoot 'Diskar\Windows10.iso'
$Win10Unattend = Join-Path $PSScriptRoot 'Unattend-Win10.xml'

# Create a new parent VHD only when the base VHD does not already exist.
if (-not (Test-Path -LiteralPath $Win10Disk)) {
    # Verify that the required Windows ISO and answer file are available.
    if (-not (Test-Path -LiteralPath $Win10Iso)) {
        throw "ISO not found: $Win10Iso"
    }
    if (-not (Test-Path -LiteralPath $Win10Unattend)) {
        throw "Answer file not found: $Win10Unattend"
    }

    # Mount the Windows ISO and determine its drive root.
    Mount-DiskImage -ImagePath $Win10Iso | Out-Null
    $Win10IsoDrive = (Get-DiskImage -ImagePath $Win10Iso | Get-Volume).DriveLetter
    $Win10IsoRoot = $Win10IsoDrive + ':\'

    # Locate the Windows installation image inside the ISO.
    $Win10ImageFile = @(
        (Join-Path $Win10IsoRoot 'sources\install.wim')
        (Join-Path $Win10IsoRoot 'sources\install.esd')
    ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

    if (-not $Win10ImageFile) {
        throw 'Could not find install.wim or install.esd in the Windows 10 ISO.'
    }

    $Win10ImageIndex = 6
    # # Read the available Windows editions from the installation image.
    # $Win10Images = Get-WindowsImage -ImagePath $Win10ImageFile
    # $Win10Image = $Win10Images |
    # Where-Object { $_.EditionId -eq 'Professional' } |
    # Select-Object -First 1

    # if (-not $Win10Image) {
    #     $Win10Image = $Win10Images |
    #     Where-Object { $_.EditionId -eq 'Enterprise' } |
    #     Select-Object -First 1
    # }

    # if (-not $Win10Image) {
    #     $Win10Images |
    #     Select-Object ImageIndex, ImageName, EditionId |
    #     Format-Table -AutoSize
    #     throw 'This ISO does not contain Windows 10 Pro or Enterprise.'
    # }

    # Select the installation image index and report which edition is used.
    # $Win10ImageIndex = $Win10Image.ImageIndex
    # Write-Host "Using $($Win10Image.ImageName), image index $Win10ImageIndex."

    # Create and initialize a 40 GB dynamically sized MBR virtual disk.
    New-VHD -Path $Win10Disk -SizeBytes 40GB -Dynamic | Out-Null
    $Win10VhdDisk = Mount-VHD -Path $Win10Disk -PassThru | Get-Disk
    Initialize-Disk -Number $Win10VhdDisk.Number -PartitionStyle MBR | Out-Null

    # Create and format the active system partition.
    $Win10SystemPartition = New-Partition `
        -DiskNumber $Win10VhdDisk.Number `
        -Size 500MB `
        -IsActive `
        -AssignDriveLetter

    Format-Volume -Partition $Win10SystemPartition -FileSystem NTFS `
        -NewFileSystemLabel 'System' -Confirm:$false -Force | Out-Null

    # Create and format the Windows partition using the remaining disk space.
    $Win10WindowsPartition = New-Partition `
        -DiskNumber $Win10VhdDisk.Number `
        -UseMaximumSize `
        -AssignDriveLetter

    Format-Volume -Partition $Win10WindowsPartition -FileSystem NTFS `
        -NewFileSystemLabel 'Windows' -Confirm:$false -Force | Out-Null

    $Win10SystemRoot = $Win10SystemPartition.DriveLetter + ':\'
    $Win10WindowsRoot = $Win10WindowsPartition.DriveLetter + ':\'

    # Apply the selected Windows edition to the Windows partition.
    & dism.exe /Apply-Image "/ImageFile:$Win10ImageFile" `
        "/Index:$Win10ImageIndex" "/ApplyDir:$Win10WindowsRoot" /CheckIntegrity
    if ($LASTEXITCODE -ne 0) {
        throw "DISM failed with exit code $LASTEXITCODE."
    }

    # Install BIOS boot files so the VHD can start Windows.
    & bcdboot.exe (Join-Path $Win10WindowsRoot 'Windows') `
        /s $Win10SystemRoot /f BIOS
    if ($LASTEXITCODE -ne 0) {
        throw "BCDBoot failed with exit code $LASTEXITCODE."
    }

    # Copy the unattended setup answer file into the Windows Panther folder.
    $Win10Panther = Join-Path $Win10WindowsRoot 'Windows\Panther'
    New-Item -ItemType Directory -Path $Win10Panther -Force | Out-Null
    Copy-Item -LiteralPath $Win10Unattend `
        -Destination (Join-Path $Win10Panther 'unattend.xml')

    # Dismount the completed VHD and the Windows ISO.
    Dismount-VHD -Path $Win10Disk
    Dismount-DiskImage -ImagePath $Win10Iso
}
