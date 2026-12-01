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

    for ($i = 1; $i -le 60; $i++) {
        try {
            Invoke-Command -VMName $VMName `
                -Credential $Credential `
                -ScriptBlock { $true } `
                -ErrorAction Stop | Out-Null

            Write-Host "VM is ready!"
            return
        }
        catch {
            Start-Sleep -Seconds 20
        }
    }

    throw "VM $VMName did not become available after 20 minutes."
}

function Restart-VMGuest {
    param (
        [string]$VMName,
        [PSCredential]$Credential
    )

    Invoke-Command -VMName $VMName `
        -Credential $Credential `
        -ScriptBlock {
            & "$env:SystemRoot\System32\shutdown.exe" /r /t 10 /f
            if ($LASTEXITCODE -ne 0) {
                throw "shutdown.exe failed with exit code $LASTEXITCODE."
            }
        } `
        -ErrorAction Stop

    for ($i = 1; $i -le 60; $i++) {
        try {
            Invoke-Command -VMName $VMName `
                -Credential $Credential `
                -ScriptBlock { $true } `
                -ErrorAction Stop | Out-Null
        }
        catch {
            Wait-ForVM -VMName $VMName -Credential $Credential
            return
        }

        Start-Sleep -Seconds 5
    }

    throw "VM $VMName did not begin restarting after the restart request."
}

$UserName = 'administrator'
$Password = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force

$Credential = New-Object System.Management.Automation.PSCredential($UserName, $Password)

$DSRMPassword = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force

Wait-ForVM -VMName $VMName -Credential $Credential

Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
        param($PCName)

        Rename-Computer -NewName $PCName -Force

    } -ArgumentList $PCName `
    -ErrorAction Stop

Write-Host "Computer renamed successfully!"

Restart-VMGuest -VMName $VMName -Credential $Credential


Write-Host "Installing Active Directory..."

$ForestInstallError = $null
try {
    Invoke-Command -VMName $VMName `
        -Credential $Credential `
        -ScriptBlock {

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
            -NoRebootOnCompletion `
            -Force `
            -ErrorAction Stop

    } -ArgumentList $DomainName, $NetBIOSName, $DSRMPassword `
      -ErrorAction Stop
}
catch {
    if ($_.FullyQualifiedErrorId -notlike '*PSSessionStateBroken*') {
        throw
    }

    $ForestInstallError = $_
    Write-Warning "PowerShell Direct disconnected during forest installation; checking whether the forest was created."
}

if ($null -ne $ForestInstallError) {
    Wait-ForVM -VMName $VMName -Credential $Credential

    try {
        $ForestReady = Invoke-Command -VMName $VMName `
            -Credential $Credential `
            -ScriptBlock {
                param($DomainName)

                Import-Module ActiveDirectory -ErrorAction Stop
                $Domain = Get-ADDomain -Identity $DomainName -ErrorAction Stop
                $Domain.DNSRoot -eq $DomainName
            } `
            -ArgumentList $DomainName `
            -ErrorAction Stop
    }
    catch {
        throw "The forest installation disconnected and could not be verified. Verification failed: $($_.Exception.Message)"
    }

    if (-not $ForestReady) {
        throw $ForestInstallError
    }
}

Write-Host "Active Directory installed successfully!"

Write-Host "Restarting Domain Controller..."

Restart-VMGuest -VMName $VMName -Credential $Credential

Write-Host "Domain Controller is back online!"
