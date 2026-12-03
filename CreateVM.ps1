[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$VMName,

    [Parameter(Mandatory)]
    [ValidateSet('DC', 'FS', 'Client')]
    [string]$Role,

    [Parameter(Mandatory)]
    [ValidateRange(1, 4)]
    [int]$MemoryGB,

    [Parameter(Mandatory)]
    [ValidateRange(1, 4)]
    [int]$ProcessorCount,

    [Parameter(Mandatory)]
    [ValidateSet(1, 2)]
    [int]$Generation,

    [Parameter(Mandatory)]
    [string]$ParentVHD,

    [Parameter(Mandatory)]
    [string]$SwitchName,

    [Parameter(Mandatory)]
    [string]$VMRoot
)

$ErrorActionPreference = 'Stop'
Import-Module Hyper-V -ErrorAction Stop

if (-not (Test-Path -LiteralPath $ParentVHD)) {
    throw "Parent VHD was not found: $ParentVHD"
}

if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    throw "Virtual switch was not found: $SwitchName"
}

if (Get-VM -Name $VMName -ErrorAction SilentlyContinue) {
    throw "A VM named '$VMName' already exists."
}

# Keep the child disk's extension aligned with the parent VHD/VHDX.
$vmFolder = Join-Path $VMRoot $VMName
$diskExtension = [System.IO.Path]::GetExtension($ParentVHD)
$childVHD = Join-Path $vmFolder "$VMName$diskExtension"

    New-Item -ItemType Directory -Path $vmFolder -Force
    New-VHD `
        -Path $childVHD `
        -ParentPath $ParentVHD `
        -Differencing

    New-VM `
        -Name $VMName `
        -MemoryStartupBytes ($MemoryGB * 1GB) `
        -VHDPath $childVHD `
        -Path $vmFolder `
        -Generation $Generation `
        -SwitchName $SwitchName

    Set-VMProcessor -VMName $VMName -Count $ProcessorCount

    Write-Host "Created $Role VM '$VMName'."
