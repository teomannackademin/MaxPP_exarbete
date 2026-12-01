param (
    [string]$VMName = 'MaxPPVM1',
    [string]$DomainName = 'maxpp.local',
    [string]$NetBIOSName = 'MAXPP',
    [string]$PCName = 'DCMaxPP'
)
function Wait-ForVM {
    param (
        [string]$VMName,
        [PSCredential]$Credential
    )

    Write-Host "Waiting for VM $VMName..."

    for ($i = 1; $i -le 30; $i++) {
        try {
            Invoke-Command -VMName $VMName `
                -Credential $Credential `
                -ScriptBlock { $true } `
                -ErrorAction Stop | Out-Null

            Write-Host "VM is ready!"
            return
        }
        catch {
            Write-Host "VM is not ready yet... ($i/30)"
            Start-Sleep -Seconds 10
        }
    }

    throw "VM $VMName did not become available after 5 minutes."
}

$UserName = 'administrator'
$Password = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force

$Credential = New-Object System.Management.Automation.PSCredential($UserName, $Password)

$DSRMPassword = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force

Invoke-Command -VMName $VMName `
        -Credential $Credential `
        -ScriptBlock {
            param($PCName)

            Rename-Computer -NewName $PCName -Force -Restart

        } -ArgumentList $PCName

    Start-Sleep -Seconds 15

    Wait-ForVM -VMName $VMName -Credential $Credential


Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock {

    param (
        $DomainName,
        $NetBIOSName,
        $DSRMPassword
    )

    $Roles = @(
        "AD-Domain-Services",
        "DNS",
        "DHCP",
        "GPMC",
        "RSAT-AD-Tools",
        "RSAT-DNS-Server"
    )

    foreach ($Role in $Roles) {
        Install-WindowsFeature `
            -Name $Role `
            -IncludeManagementTools `
            -ErrorAction Stop
    }

    Import-Module ADDSDeployment

    Install-ADDSForest `
        -DomainName $DomainName `
        -DomainNetbiosName $NetBIOSName `
        -InstallDNS `
        -SafeModeAdministratorPassword $DSRMPassword `
        -Force `
        -ErrorAction Stop

} -ArgumentList $DomainName, $NetBIOSName, $DSRMPassword
