$ServerDisk = Join-Path $PSScriptRoot "Diskar\ModerdiskW2022.vhd"
$KlientDisk = Join-Path $PSScriptRoot "Windows10.iso"
$ServerVHD = Join-Path $PSScriptRoot "VMData"
$VMNR = 1

$VMCount = Read-Host "Hur många VM ska skapas?"



for ($VMNR = 1; $VMNR -le $VMCount; $VMNR++) {
    $VMName = [string]"MaxPPVM$VMNR"

    Write-Host "Creating VM: $VMName"

    $VMPath = Join-Path -Path $ServerVHD -ChildPath $VMName
    $ChildVHD = Join-Path $VMPath 'OSDisk.vhd'

    #Creates VM folder
    New-Item -ItemType Directory -Path $VMPath -Force | Out-Null

    #Create new VHD
    New-VHD `
        -Path $ChildVHD `
        -ParentPath $ServerDisk `
        -Differencing | Out-Null

    #Create new ServerVM
    New-VM `
        -Name $VMName `
        -MemoryStartupBytes 4GB `
        -VHDPath $ChildVHD `
        -Path $VMPath `
        -Generation 1 `
        -SwitchName 'Private Network'
    Set-VMProcessor -VMName $VMName -Count 2

    # Add-VMdvdDrive -VMName $VMName -Path $ServerDisk
    # $DVD = Get-VMDvdDrive -VMName $VMName
    # Set-VMFirmware -VMName $VMName -EnableSecureBoot Off -FirstBootDevice $DVD

    Write-Host "$VMName created successfully."
}
Start-VM -Name 'MaxPPVM1'


# Get-Command -Module hyper-v | Out-GridView
