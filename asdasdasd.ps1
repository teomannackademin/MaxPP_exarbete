$ErrorActionPreference = 'Stop'
Import-Module Hyper-V -ErrorAction Stop

$SwitchName = 'MaxPP-Switch'
$VMRoot = Join-Path $PSScriptRoot 'VMData'

$ServerParentVHD = Join-Path $PSScriptRoot 'Diskar\Server2022-Base.vhd'

# !!!!CHANGE THIS TO CLIENT VHD LATER!!!
# Using the server base VHD here means these guests will run Server 2022.
$ClientParentVHD = $ServerParentVHD
# !!!!CHANGE THIS TO CLIENT VHD LATER!!!

$CreateVMScript = Join-Path $PSScriptRoot 'CreateVM.ps1'

# Keep the internal switch setup from your current script.
if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    New-VMSwitch `
        -Name $SwitchName `
        -SwitchType Internal | Out-Null
}

# Values for virtual hardware
$RoleProfiles = @{
    DC         = @{
        MemoryGB       = 4
        ProcessorCount = 2
        Generation     = 1
        ParentVHD      = $ServerParentVHD
    }

    FileServer = @{
        MemoryGB       = 4
        ProcessorCount = 2
        Generation     = 1
        ParentVHD      = $ServerParentVHD
    }

    Client     = @{
        MemoryGB       = 2
        ProcessorCount = 2
        Generation     = 1
        ParentVHD      = $ClientParentVHD
    }
}

# VMName is the Hyper-V name. GuestName is the computer name
# passed to the existing DC setup script.
$ClientCount = 2
# Read-Host for user input on amount of clients to be created
$ClientPrefix = 'ClientMaxPP'

if ($ClientCount -lt 2 -or $ClientCount -gt 6) {
    throw 'Choose between 2 and 6 clients.'
}

$MaxPPMachines = @(
    @{
        VMName    = 'DCMaxPP'
        Role      = 'DC'
    }
    @{
        VMName    = 'FSMaxPPFS'
        Role      = 'FS'
    }
)

$clientNumber = "$i"
$clientName = $ClientPrefix + $ClientCount
$MaxPPMachines += @{
    VMName    = $clientName
    Role      = 'Client'
    GuestName = $clientName
}

# Create every VM using the profile for its role.
foreach ($machine in $MaxPPMachines) {
    $profile = $RoleProfiles[$machine.Role]

    & $CreateVMScript `
        -VMName $machine.VMName `
        -Role $machine.Role `
        -MemoryGB $profile.MemoryGB `
        -ProcessorCount $profile.ProcessorCount `
        -Generation $profile.Generation `
        -ParentVHD $profile.ParentVHD `
        -SwitchName $SwitchName `
        -VMRoot $VMRoot
}

# Start and configure the DC first
$dc = $MaxPPMachines | Where-Object Role -eq 'DC'

Start-VM -Name $dc.VMName

do {
    Start-Sleep -Seconds 2
    $vmState = (Get-VM -Name $dc.VMName).State
} until ($vmState -eq 'Running')

$DCScript = Join-Path $PSScriptRoot 'Roles\DC.ps1'

& $DCScript `
    -VMName $dc.VMName `
    -DomainName 'maxpp.local' `
    -NetBIOSName 'MAXPP' `
    -PCName $dc.GuestName

# Start the remaining VMs after the DC setup step.
$MaxPPMachines |
Where-Object Role -ne 'DC' |
ForEach-Object {
    Start-VM -Name $_.VMName
}
