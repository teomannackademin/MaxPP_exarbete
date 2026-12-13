param (
    [string]$VMName = 'FSMaxPPFS',
    [string]$NetBIOSName = 'MAXPP',
    [string]$RootPath = 'C:\MaxPP',
    [string]$ShareName = 'MaxPP',
    [string[]]$Groups = @('Consultant', 'Economist', 'Sales'),
    [string]$ITGroup = 'IT',
    [string]$SharedFolder = 'Shared',
    [Parameter(Mandatory)]
    [System.Security.SecureString]$LabPassword
)

$ErrorActionPreference = 'Stop'

$Password = $LabPassword
$DomainCredential = New-Object PSCredential("$NetBIOSName\Administrator", $Password)

Write-Host "Creating file structure on $VMName..."

Invoke-Command -VMName $VMName `
    -Credential $DomainCredential `
    -ScriptBlock {
        param ($NetBIOSName, $RootPath, $ShareName, $Groups, $ITGroup, $SharedFolder)

        $AllGroups = $Groups + $ITGroup
        $IT = "$NetBIOSName\$ITGroup"

        # create the root folder and subfolders for each group and the shared folder.
        New-Item -ItemType Directory -Path $RootPath -Force | Out-Null
        foreach ($Folder in ($AllGroups + $SharedFolder)) {
            New-Item -ItemType Directory -Path (Join-Path $RootPath $Folder) -Force | Out-Null
        }

        # Set NTFS permissions for the root folder and subfolders.
        icacls $RootPath /inheritance:r `
            /grant 'SYSTEM:(OI)(CI)F' `
            /grant 'BUILTIN\Administrators:(OI)(CI)F' `
            /grant "${IT}:(OI)(CI)F" `
            /grant 'BUILTIN\Users:(RX)' | Out-Null

        # Set NTFS permissions for each group folder.
        foreach ($Group in $Groups) {
            $Path = Join-Path $RootPath $Group
            icacls $Path /inheritance:r `
                /grant 'SYSTEM:(OI)(CI)F' `
                /grant 'BUILTIN\Administrators:(OI)(CI)F' `
                /grant "${IT}:(OI)(CI)F" `
                /grant "$NetBIOSName\${Group}:(OI)(CI)M" | Out-Null
        }

        # Set NTFS permissions for the IT group folder.
        icacls (Join-Path $RootPath $ITGroup) /inheritance:r `
            /grant 'SYSTEM:(OI)(CI)F' `
            /grant 'BUILTIN\Administrators:(OI)(CI)F' `
            /grant "${IT}:(OI)(CI)F" | Out-Null

        # Set NTFS permissions for the shared folder.
        foreach ($Group in $Groups) {
        $SharedPath = Join-Path $RootPath $SharedFolder
        icacls $SharedPath /inheritance:r `
            /grant 'SYSTEM:(OI)(CI)F' `
            /grant 'BUILTIN\Administrators:(OI)(CI)F' `
            /grant "${IT}:(OI)(CI)F" `
            /grant "$NetBIOSName\${Group}:(OI)(CI)M" | Out-Null
        }
        # Create the SMB share for the root folder with access for Administrators and Domain Users.
        New-SmbShare -Name $ShareName -Path $RootPath `
            -FullAccess 'BUILTIN\Administrators' `
            -ChangeAccess "$NetBIOSName\Domain Users" `
            -FolderEnumerationMode AccessBased | Out-Null

    } -ArgumentList $NetBIOSName, $RootPath, $ShareName, $Groups, $ITGroup, $SharedFolder `
      -ErrorAction Stop

Write-Host "FILE STRUCTURE COMPLETED"