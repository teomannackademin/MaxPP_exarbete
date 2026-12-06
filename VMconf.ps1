$ErrorActionPreference = 'Stop'
Import-Module Hyper-V -ErrorAction Stop

$SwitchName = 'MaxPP-Switch'
$VMRoot = Join-Path $PSScriptRoot 'VMData'

$CreateServerParentVHD = Join-Path $PSScriptRoot 'CreateVHD.ps1'
$ServerParentVHD = Join-Path $PSScriptRoot 'Diskar\Server2022-Base.vhd'
& $CreateServerParentVHD

$ClientParentVHD = Join-Path $PSScriptRoot 'Diskar\Win10-Client-Base.vhd'
$CreateWin10VHD = Join-Path $PSScriptRoot 'CreateWin10VHD.ps1'
& $CreateWin10VHD

$CreateVMScript = Join-Path $PSScriptRoot 'CreateVM.ps1'

# Keep the internal switch setup from your current script.
if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    New-VMSwitch `
        -Name $SwitchName `
        -SwitchType Internal | Out-Null
}

# Values for virtual hardware
$RoleProfiles = @{
    DC     = @{
        MemoryGB       = 4
        ProcessorCount = 2
        Generation     = 1
        ParentVHD      = $ServerParentVHD
    }

    FS     = @{
        MemoryGB       = 4
        ProcessorCount = 2
        Generation     = 1
        ParentVHD      = $ServerParentVHD
    }

    Client = @{
        MemoryGB       = 2
        ProcessorCount = 2
        Generation     = 1
        ParentVHD      = $ClientParentVHD
    }
}

# VMName is the Hyper-V name. GuestName is the computer name
# passed to the existing DC setup script.
$ClientCount = [int](Read-Host 'How many clients do you wish to setup? Choose between 1-6 (Default is 2)')
if (!$ClientCount) { $ClientCount = 2 }
if ($ClientCount -lt 1 -or $ClientCount -gt 6) { throw 'Choose between 1 and 6 clients.' }

# Read-Host for user input on amount of clients to be created
$ClientPrefix = 'ClientMaxPP'



$MaxPPMachines = @(
    @{
        VMName    = 'DCMaxPP'
        Role      = 'DC'
        GuestName = 'DCMaxPP'
    }
    @{
        VMName    = 'FSMaxPPFS'
        Role      = 'FS'
        GuestName = 'FSMaxPPFS'
    }
)

for ($i = 1; $i -le $ClientCount; $i++) {
    $clientName = $ClientPrefix + $i
    $MaxPPMachines += @{
        VMName    = $clientName
        Role      = 'Client'
        GuestName = $clientName
    }
}
<<<<<<< HEAD

for ($i = 1; $i -le $ClientCount; $i++) {
    $clientName = $ClientPrefix + $i
    $MaxPPMachines += @{
        VMName    = $clientName
        Role      = 'Client'
        GuestName = $clientName
        IPAddress = "192.168.1.$($i + 2)" 

    }
 }
=======
>>>>>>> 5b360fbc9c0aca944ea9ba2d00edc4592e73126b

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

$dc = $MaxPPMachines | Where-Object Role -eq 'DC'
$fs = $MaxPPMachines | Where-Object Role -eq 'FS'
$cl = $MaxPPMachines | Where-Object Role -eq 'Client'

# Start all the VMs (sysprep/OOBE take time)
foreach ($machine in $MaxPPMachines) {
    Start-VM -Name $machine.VMName
}

# wait for the DC and FS to be running before configuring them
foreach ($vm in @($dc, $fs)) {
    do {
        Start-Sleep -Seconds 2
        $vmState = (Get-VM -Name $vm.VMName).State
    } until ($vmState -eq 'Running')
}

# Configure the domain controller first, then the file server.
$DCScript = Join-Path $PSScriptRoot 'Roles\DC.ps1'

& $DCScript `
    -VMName $dc.VMName `
    -DomainName 'maxpp.local' `
    -NetBIOSName 'MAXPP' `
    -PCName $dc.GuestName

$FSScript = Join-Path $PSScriptRoot 'Roles\Server.ps1'

& $FSScript `
    -VMName $fs.VMName `
    -DomainName 'maxpp.local' `
    -NetBIOSName 'MAXPP' `
    -PCName $fs.GuestName
<<<<<<< HEAD

$ClientScript = Join-Path $PSScriptRoot 'Roles\Klient.ps1'

& $ClientScript `
    -VMName $cl.VMName `
    -DomainName 'maxpp.local' `
    -NetBIOSName 'MAXPP' `
    -PCName $cl.GuestName
=======
<<<<<<< HEAD

$ClientScript = Join-Path $PSScriptRoot 'Roles\Client.ps1'

foreach ($client in ($MaxPPMachines | Where-Object Role -eq 'Client')) {
    & $ClientScript `
        -VMName $client.VMName `
        -DomainName 'maxpp.local' `
        -NetBIOSName 'MAXPP' `
        -PCName $client.GuestName `
        -IPAddress $client.IPAddress
}
=======
>>>>>>> 5b360fbc9c0aca944ea9ba2d00edc4592e73126b
>>>>>>> 2e440061b60cea2083fc0d22a9261328f8c78b40
