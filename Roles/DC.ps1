param (
    [string]$VMName       = 'MaxPPVM1',
    [string]$DomainName   = 'maxpp.local',
    [string]$NetBIOSName  = 'MAXPP',
    [string]$PCName       = 'DCMaxPP',
    [string]$IPAddress    = '192.168.1.10',
    [string]$Gateway      = '192.168.1.1',
    [int]$PrefixLength    = 24,
    [string]$DNSIP        = '192.168.1.10'
)

$ErrorActionPreference = 'Stop'

function Wait-ForVM {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [int]$MaxAttempts = 20
    )

    Write-Host "Waiting for VM $VMName..."

    for ($i = 1; $i -le $MaxAttempts; $i++) {
        try {
            Invoke-Command -VMName $VMName `
                -Credential $Credential `
                -ScriptBlock { $true } `
                -ErrorAction Stop | Out-Null

            Write-Host "VM is ready!"
            return
        }
        catch {
            Start-Sleep -Seconds 10
        }
    }

    throw "VM $VMName did not become available in time."
}

function Wait-ForRestart {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [PSCredential]$CredentialAfter
    )

    if ($null -eq $CredentialAfter) { $CredentialAfter = $Credential }

    $Disconnected = $false

    for ($i = 1; $i -le 60; $i++) {
        try {
            Invoke-Command -VMName $VMName `
                -Credential $Credential `
                -ScriptBlock { $true } `
                -ErrorAction Stop | Out-Null
        }
        catch {
            $Disconnected = $true
            break
        }
        Start-Sleep -Seconds 5
    }

    if (-not $Disconnected) {
        throw "VM $VMName did not disconnect during restart."
    }

    Start-Sleep -Seconds 10
    Wait-ForVM -VMName $VMName -Credential $CredentialAfter
}

function Restart-VMGuest {
    param (
        [string]$VMName,
        [PSCredential]$Credential
    )

    Write-Host "Restarting VM $VMName..."

    Invoke-Command -VMName $VMName `
        -Credential $Credential `
        -ScriptBlock {
            & "$env:SystemRoot\System32\shutdown.exe" /r /t 5 /f
            if ($LASTEXITCODE -ne 0) {
                throw "shutdown.exe failed with exit code $LASTEXITCODE."
            }
        } -ErrorAction Stop

    Wait-ForRestart -VMName $VMName -Credential $Credential
    Write-Host "VM restarted successfully!"
}

function Wait-ForADWS {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [int]$MaxAttempts = 60
    )

    Write-Host "Waiting for Active Directory Web Services..."

    for ($i = 1; $i -le $MaxAttempts; $i++) {
        try {
            $Ready = Invoke-Command -VMName $VMName `
                -Credential $Credential `
                -ScriptBlock {
                    $Service = Get-Service -Name ADWS -ErrorAction Stop

                    if ($Service.Status -ne 'Running') {
                        Start-Service -Name ADWS -ErrorAction Stop
                        $Service.WaitForStatus('Running', [TimeSpan]::FromSeconds(30))
                    }

                    Import-Module ActiveDirectory -ErrorAction Stop
                    $null = Get-ADDomain -Server localhost -ErrorAction Stop
                    $true
                } -ErrorAction Stop

            if ($Ready -contains $true) {
                Write-Host "ADWS is running and responding!"
                return
            }
        }
        catch {
            Write-Host "  ADWS not ready yet... attempt $i/$MaxAttempts - $($_.Exception.Message)"
        }

        Start-Sleep -Seconds 10
    }

    throw "Active Directory Web Services did not become available."
}

$Password     = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force
$DSRMPassword = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force

$Credential = New-Object System.Management.Automation.PSCredential('administrator', $Password)

$DomainCredential = New-Object System.Management.Automation.PSCredential("$NetBIOSName\Administrator", $Password)

Wait-ForVM -VMName $VMName -Credential $Credential

Write-Host "Configuring IP address..."

Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
        param ($IPAddress, $Gateway, $PrefixLength, $DNSIP)

        $Interface = $null
        foreach ($Adapter in (Get-NetAdapter -Physical)) {
            if ($Adapter.Status -eq 'Up') {
                $Interface = $Adapter
                break
            }
        }

        if ($null -eq $Interface) {
            throw "No active network adapter found!"
        }

        $Index = $Interface.ifIndex

        New-NetIPAddress `
            -InterfaceIndex $Index `
            -IPAddress $IPAddress `
            -PrefixLength $PrefixLength `
            -DefaultGateway $Gateway `
            -ErrorAction Stop | Out-Null

        Set-DnsClientServerAddress `
            -InterfaceIndex $Index `
            -ServerAddresses $DNSIP `
            -ErrorAction Stop

        Write-Host "IP configured successfully!"
    } -ArgumentList $IPAddress, $Gateway, $PrefixLength, $DNSIP `
      -ErrorAction Stop

Write-Host "Renaming computer to $PCName..."

Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
        param ($PCName)
        Rename-Computer -NewName $PCName -Force -ErrorAction Stop
    } -ArgumentList $PCName `
      -ErrorAction Stop

Write-Host "Computer renamed successfully!"

Restart-VMGuest -VMName $VMName -Credential $Credential

Write-Host "Installing Windows Server roles..."

Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
        $Roles = @(
            'AD-Domain-Services',
            'DNS',
            'GPMC',
            'RSAT-AD-Tools',
            'RSAT-DNS-Server'
        )

        foreach ($Role in $Roles) {
            Write-Host "Installing $Role..."
            Install-WindowsFeature -Name $Role -IncludeManagementTools -ErrorAction Stop | Out-Null
        }

        Write-Host "All Windows Server roles installed!"
    } -ErrorAction Stop

Write-Host "Installing Active Directory Forest..."


    Invoke-Command -VMName $VMName `
        -Credential $Credential `
        -ScriptBlock {
            param ($DomainName, $NetBIOSName, $DSRMPassword)

            Import-Module ADDSDeployment -ErrorAction Stop

            Install-ADDSForest `
                -DomainName $DomainName `
                -DomainNetbiosName $NetBIOSName `
                -InstallDns `
                -SafeModeAdministratorPassword $DSRMPassword `
                -Force `
                -ErrorAction Stop
        } -ArgumentList $DomainName, $NetBIOSName, $DSRMPassword `
          -ErrorAction Stop
Start-Sleep -Seconds 30

Wait-ForVM -VMName $VMName -Credential $DomainCredential -MaxAttempts 120

Write-Host "Checking Domain Controller services..."

Invoke-Command -VMName $VMName `
    -Credential $DomainCredential `
    -ScriptBlock {
        $Role = (Get-CimInstance Win32_ComputerSystem).DomainRole
        if ($Role -lt 4) {
            throw "Server is not a domain controller (DomainRole = $Role)."
        }

        foreach ($ServiceName in @('NTDS', 'DNS', 'Netlogon')) {
            $Service = Get-Service -Name $ServiceName -ErrorAction Stop

            if ($Service.Status -ne 'Running') {
                Start-Service -Name $ServiceName -ErrorAction Stop
            }

            Write-Host "$ServiceName is running!"
        }
    } -ErrorAction Stop

Wait-ForADWS -VMName $VMName -Credential $DomainCredential

Write-Host "Verifying Active Directory..."

Write-Host "DOMAIN CONTROLLER $DomainName SETUP COMPLETED"
