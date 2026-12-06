param (
    [string]$VMName       = 'ClientMaxPP1',
    [string]$DomainName   = 'maxpp.local',
    [string]$NetBIOSName  = 'MAXPP',
    [string]$PCName       = 'ClientMaxPP1',
    [string]$IPAddress    = '192.168.1.3',
    [string]$Gateway      = '192.168.1.1',
    [int]$PrefixLength    = 24,
    [string]$DNSIP        = '192.168.1.10'
)

# Stop script execution immediately when an error occurs.
$ErrorActionPreference = 'Stop'

function Wait-ForVM {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [int]$MaxAttempts = 20
    )

    Write-Host "Waiting for VM $VMName..."

    # Try the connection repeatedly before reporting a timeout.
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

# Detect when the VM disconnects because it is restarting.
function Wait-ForRestart {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [PSCredential]$CredentialAfter
    )

    # Use the original credential unless a separate post-restart credential is supplied.
    if ($null -eq $CredentialAfter) { $CredentialAfter = $Credential }

    $Disconnected = $false

    # Repeatedly probe the VM until the connection is interrupted.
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

    # Allow the restart to finish before waiting for the guest to become reachable again.
    Start-Sleep -Seconds 10
    Wait-ForVM -VMName $VMName -Credential $CredentialAfter
}

# Restart the guest operating system and wait for it to return.
function Restart-VMGuest {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [PSCredential]$CredentialAfter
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

    Wait-ForRestart -VMName $VMName -Credential $Credential -CredentialAfter $CredentialAfter
    Write-Host "VM restarted successfully!"
}

# Create separate credentials for the local administrator and the domain administrator.
$Password     = ConvertTo-SecureString 'Linux4Ever' -AsPlainText -Force

$Credential = New-Object System.Management.Automation.PSCredential('.\administrator', $Password)

$DomainCredential = New-Object System.Management.Automation.PSCredential("$NetBIOSName\Administrator", $Password)

# Confirm that PowerShell Direct is available before configuration starts.
Wait-ForVM -VMName $VMName -Credential $Credential

Write-Host "Configuring IP address..."

Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
        param ($IPAddress, $Gateway, $PrefixLength, $DNSIP)

        # Select the first active physical network adapter.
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

        # Assign the static IP configuration to the selected adapter.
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

# Rename the computer and then restart it so the name change takes effect.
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

# Joining domain and restarting the VM.
Write-Host "Joining domain $DomainName..."

Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
        param ($DomainName, $DomainCredential)
        Add-Computer `
            -DomainName $DomainName `
            -Credential $DomainCredential `
            -Force `
            -ErrorAction Stop
    } -ArgumentList $DomainName, $DomainCredential `
      -ErrorAction Stop

Restart-VMGuest -VMName $VMName -Credential $Credential -CredentialAfter $DomainCredential

Write-Host "CLIENT $VMName SETUP COMPLETED"

asdasdad sdasd 