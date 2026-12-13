# Accept the DC, OU name, and lab password used for remote setup.
param (
    [string]$VMName = 'DCMaxPP',
    [string]$NetBIOSName = 'MAXPP',
    [string]$OUName = 'Stockholm',
    [Parameter(Mandatory)]
    [System.Security.SecureString]$LabPassword
)

# Stop on errors and prepare the credential and policy name on the host.
$ErrorActionPreference = 'Stop'
$DomainCredential = New-Object PSCredential("$NetBIOSName\Administrator", $LabPassword)
$GPOName = 'MaxPP-BaselineGPO'

# Configure Active Directory and Group Policy on the domain controller over PowerShell Direct.
Invoke-Command -VMName $VMName `
    -Credential $DomainCredential `
    -ScriptBlock {
    param ($OUName, $GPOName)

    # Install the Group Policy tools and load the modules needed for directory and policy changes.
    $ErrorActionPreference = 'Stop'
    Install-WindowsFeature GPMC -IncludeManagementTools | Out-Null
    Import-Module ActiveDirectory -ErrorAction Stop
    Import-Module GroupPolicy -ErrorAction Stop

    # Build the OU paths that will receive the computer and user policy settings.
    $DomainDN = (Get-ADDomain -ErrorAction Stop).DistinguishedName
    $ComputersOU = "OU=Computers,OU=$OUName,$DomainDN"
    $UsersOU = "OU=Users,OU=$OUName,$DomainDN"

    # Create the policy object for these settings.
    New-GPO -Name $GPOName -ErrorAction Stop | Out-Null

    # Lock inactive computer sessions after five minutes.
    Set-GPRegistryValue -Name $GPOName `
        -Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System' `
        -ValueName 'InactivityTimeoutSecs' -Type DWord -Value 300

    # Show known file extensions in File Explorer for users in the target Users OU.
    Set-GPPrefRegistryValue -Name $GPOName -Context User `
        -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
        -ValueName 'HideFileExt' -Value 0 -Type DWord -Action Update

    # Link the GPO to the computer and user OUs.
    foreach ($TargetOU in @($ComputersOU, $UsersOU)) {
        New-GPLink -Name $GPOName -Target $TargetOU -LinkEnabled Yes | Out-Null
    }

    # Report that the GPO settings and OU links have been configured.
    Write-Host "GPO $GPOName configured and linked."
} -ArgumentList $OUName, $GPOName `
    -ErrorAction Stop
