param (
    [string]$VMName = 'DCMaxPP',
    [string]$NetBIOSName = 'MAXPP',
    [string]$OUName = 'Stockholm',
    [string]$UserOU = 'Users',
    [string]$CsvPath = (Join-Path $PSScriptRoot ..\'employees.csv'),
    [string]$Delimiter = ',',
    [Parameter(Mandatory)]
    [System.Security.SecureString]$LabPassword
)

# Stop script execution immediately when an error occurs.
$ErrorActionPreference = 'Stop'

# Log in credentials administrator account.
$Password = $LabPassword
$DomainCredential = New-Object PSCredential("$NetBIOSName\Administrator", $Password)

# Import the user data from the CSV file.
$Users = Import-Csv -Path $CsvPath -Delimiter $Delimiter -Encoding UTF8


# Create the users in the specified OU and add them to the appropriate groups.
Invoke-Command -VMName $VMName `
    -Credential $DomainCredential `
    -ScriptBlock {
    param ($Users, $OUName, $UserOU, [System.Security.SecureString]$UserPassword)

    Import-Module ActiveDirectory -ErrorAction Stop
    $Domain = Get-ADDomain
    $UserPath = "OU=$UserOU,OU=$OUName,$($Domain.DistinguishedName)"
    foreach ($U in $Users) {
        $Sam = ($U.first_name.Substring(0, 1) + '.' + $U.last_name).ToLower()

        New-ADUser `
            -Name "$($U.first_name) $($U.last_name)" `
            -GivenName $U.first_name `
            -Surname $U.last_name `
            -SamAccountName $Sam `
            -UserPrincipalName "$Sam@$($Domain.DNSRoot)" `
            -MobilePhone $U.phone `
            -StreetAddress $U.address `
            -PostalCode $U.postal_code `
            -City $U.city `
            -Description $U.description `
            -Path $UserPath `
            -AccountPassword $UserPassword `
            -Enabled $true
        Add-ADGroupMember -Identity $U.description -Members $Sam
        Add-ADGroupMember -Identity $U.description -Members $Sam

    }
} -ArgumentList $Users, $OUName, $UserOU, $Password `
    -ErrorAction Stop

Write-Host "USERS CREATED"
