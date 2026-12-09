param (
    [string]$VMName = 'DCMaxPP',
    [string]$NetBIOSName = 'MAXPP',
    [string]$OUName = 'Stockholm',
    [string[]]$SubOUs = @('Computers', 'Users', 'Groups'),
    [string[]]$Groups = @('Consultant', 'Economist', 'Sales', 'IT'),
    [string[]]$Computers = @('FSMaxPPFS') + (1..6 | ForEach-Object { "ClientMaxPP$_" }),
    [Parameter(Mandatory)]
    [System.Security.SecureString]$LabPassword
)

# Stop script execution immediately when an error occurs.
$ErrorActionPreference = 'Stop'

# Create credentials for the local administrator account before and after promotion.
$Password = $LabPassword
$DomainCredential = New-Object PSCredential("$NetBIOSName\Administrator", $Password)

Write-Host "Creating OU structure $OUName on $VMName..."

Invoke-Command -VMName $VMName `
    -Credential $DomainCredential `
    -ScriptBlock {
    param ($OUName, $SubOUs, $Groups, $Computers)

    Import-Module ActiveDirectory -ErrorAction Stop
    # PowerShell Direct can be ready before AD Web Services finishes starting.
    $ADWS = Get-Service -Name ADWS -ErrorAction Stop
    $ADWS.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [TimeSpan]::FromMinutes(5))
    $DomainDN = (Get-ADDomain -Server $env:COMPUTERNAME -ErrorAction Stop).DistinguishedName
    $RootDN = "OU=$OUName,$DomainDN"
    $BuiltinAdministrators = "CN=Administrators,CN=Builtin,$DomainDN"

    # Create the root OU and sub-OUs.
    New-ADOrganizationalUnit -Name $OUName -Path $DomainDN
    Write-Host "Created OU $OUName"
    foreach ($Sub in $SubOUs) {
        New-ADOrganizationalUnit -Name $Sub -Path $RootDN
    }

    # Create the groups.
    foreach ($Group in $Groups) {
        New-ADGroup -Name $Group -GroupScope Global -GroupCategory Security -Path "OU=Groups,$RootDN"
    }

    # Move the computers and skip if not existing.
    foreach ($PC in $Computers) {
        $Computer = Get-ADComputer -Filter "Name -eq '$PC'"
        if ($Computer) {
            Move-ADObject -Identity $Computer.DistinguishedName -TargetPath "OU=Computers,$RootDN"
        }
    }


    $ITGroup = "CN=IT,OU=Groups,$RootDN"
    Add-ADGroupMember -Identity $BuiltinAdministrators -Members $ITGroup -ErrorAction Stop

} -ArgumentList $OUName, $SubOUs, $Groups, $Computers `
    -ErrorAction Stop

Write-Host "OU SETUP COMPLETED"
