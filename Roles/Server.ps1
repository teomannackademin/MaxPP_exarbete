param (
    [string]$VMName = 'FSMaxPPFS',
    [string]$DomainName = 'maxpp.local',
    [string]$NetBIOSName = 'MAXPP',
    [string]$PCName = 'FSMaxPPFS',
    [string]$IPAddress = '192.168.1.9',
    [string]$Gateway = '192.168.1.1',
    [int]$PrefixLength = 24,
    [string]$DNSIP = '192.168.1.10',
    [Parameter(Mandatory)]
    [System.Security.SecureString]$LabPassword
)

# Stop script execution immediately when an error occurs.
$ErrorActionPreference = 'Stop'

# Wait until PowerShell Direct can execute commands inside the VM.
function Wait-ForVM {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [int]$MaxAttempts = 60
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
        [PSCredential]$CredentialAfter = $Credential
    )

    # Wait until the connection is interrupted, indicating the restart has started.
    $Disconnected = $false
    for ($i = 1; $i -le 60 -and -not $Disconnected; $i++) {
        try {
            Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock { $true } -ErrorAction Stop | Out-Null
            Start-Sleep -Seconds 2
        }
        catch { $Disconnected = $true }
    }

    if (-not $Disconnected) { throw "VM $VMName did not disconnect during restart." }

    # Allow the restart to finish before waiting for the VM to become reachable again.
    Wait-ForVM -VMName $VMName -Credential $CredentialAfter
}

# Restart the guest operating system and wait for it to return.
function Restart-VMGuest {
    param (
        [string]$VMName,
        [PSCredential]$Credential,
        [PSCredential]$CredentialAfter = $Credential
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
$Password = $LabPassword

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

# Wait until the file server can reach the DC's LDAP service.
$DomainControllerReady = Invoke-Command -VMName $VMName `
    -Credential $Credential `
    -ScriptBlock {
    param ($DomainName, $DNSIP)

    # Retry DNS discovery and the LDAP connection
    for ($Attempt = 1; $Attempt -le 30; $Attempt++) {
        $LocatorRecord = Resolve-DnsName "_ldap._tcp.dc._msdcs.$DomainName" `
            -Type SRV -Server $DNSIP -ErrorAction SilentlyContinue |
        Select-Object -First 1
        if ($LocatorRecord -and (Test-NetConnection $DNSIP `
                    -Port $LocatorRecord.Port -InformationLevel Quiet)) { return $true }
        Start-Sleep -Seconds 10
    }

    return $false
} -ArgumentList $DomainName, $DNSIP `
    -ErrorAction Stop

# Stop before attempting the domain join if the DC did not become reachable.
if (-not $DomainControllerReady) {
    throw 'Domain controller unavailable.'
}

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

# Install the Windows features required for File Server.
Write-Host "Installing Windows Server roles..."

Invoke-Command -VMName $VMName `
    -Credential $DomainCredential `
    -ScriptBlock {
    $Roles = @(
        'FS-FileServer',
        'FS-Resource-Manager',
        'FS-Data-Deduplication'
    )

    # Install each role and include its management tools.
    foreach ($Role in $Roles) {
        Write-Host "Installing $Role..."
        Install-WindowsFeature -Name $Role -IncludeManagementTools -ErrorAction Stop | Out-Null
    }

    Write-Host "All Windows Server roles installed!"
} -ErrorAction Stop

Write-Host "FILE SERVER $VMName SETUP COMPLETED"
