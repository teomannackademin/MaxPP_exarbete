$KlientDisk = Join-Path $PSScriptRoot "Windows10.iso"
$ServerVHD = Join-Path $PSScriptRoot "VMData"
$ServerDisk = Join-Path $PSScriptRoot 'Diskar\Server2022-Base.vhd'
$CreateVHDScript = Join-Path $PSScriptRoot 'CreateVHD.ps1'

& $CreateVHDScript

if (-not (Test-Path -LiteralPath $ServerDisk)) {
    throw "Parent VHD was not created: $ServerDisk"
}

$VMCount = 1


# $VMCount = Read-Host "Hur många VM ska skapas?"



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
        -Path $ServerVHD `
        -Generation 1 `
        -SwitchName 'Default Switch'
    Set-VMProcessor -VMName $VMName -Count 2

    # Add-VMdvdDrive -VMName $VMName -Path $ServerDisk
    # $DVD = Get-VMDvdDrive -VMName $VMName
    # Set-VMFirmware -VMName $VMName -EnableSecureBoot Off -FirstBootDevice $DVD

    Write-Host "$VMName created successfully."
}
Start-VM -Name 'MaxPPVM1'


# Get-Command -Module hyper-v | Out-GridView

$DCVM = "MaxPPVM1"

# Start the Domain Controller VM
Start-VM -Name $DCVM

# Wait until VM is running
do {
    Start-Sleep -Seconds 2
    $VMState = (Get-VM -Name $DCVM).State
} until ($VMState -eq "Running")

Write-Host "Domain Controller VM is running!"

# Run DC installation script
$DCScript = Join-Path $PSScriptRoot "Roles\DC.ps1"

& $DCScript `
    -VMName $DCVM `
    -DomainName "maxpp.local" `
    -NetBIOSName "MAXPP" `
    -PCName "DCMaxPP"
