# MaxPP Environment Technical and Handover Documentation

## 1. Environment Overview

The MaxPP environment is a Hyper-V lab built by PowerShell automation. It contains one Active Directory domain controller, one file server, and one to six Windows 10 client computers.

The domain is **MAXPP**, with the DNS domain name **maxpp.local**.

The environment is internal-only and has no external network access from the virtual switch.

| System                    | Hyper-V name                 | Guest name           | IP address                   | Role                                |
| ------------------------- | ---------------------------- | -------------------- | ---------------------------- | ----------------------------------- |
| Domain controller and DNS | DCMaxPP                      | DCMaxPP              | 192.168.1.10                 | Active Directory, DNS, Group Policy |
| File server               | FSMaxPPFS                    | FSMaxPPFS            | 192.168.1.9                  | File services and SMB share         |
| Clients                   | ClientMaxPP1 to ClientMaxPP6 | Same as Hyper-V name | 192.168.1.21 to 192.168.1.26 | Domain members                      |

The configured client count is selected when `VMconf.ps1` runs. Unused names and addresses do not exist.

## 2. Host Prerequisites

- Windows host with the Hyper-V role and Hyper-V PowerShell module.
- Execution with administrator privileges.
- At least 24 GB of RAM.
- Base disk images and installation media under `Diskar`:
  - `WinSrv2022.iso`
  - `Windows10.iso`
  - `Server2022-Base.vhd`
  - `Win10-Client-Base-ProN.vhd`
- PowerShell Direct is used for guest configuration.

The files `Server2022-Base.vhd` and `Win10-Client-Base-ProN.vhd` are created once by the deployment scripts. Existing base disks are reused.

## 3. Virtualization Configuration

### 3.1 Virtual Switch

- Switch name: `MaxPP-Switch`
- Type: Internal
- DHCP is not provided by the switch configuration.

### 3.2 Virtual Machine Hardware

| Role              | Memory | Virtual processors | Generation | Disk format      |
| ----------------- | -----: | -----------------: | ---------: | ---------------- |
| Domain controller |   4 GB |                  2 |          1 | Differencing VHD |
| File server       |   4 GB |                  2 |          1 | Differencing VHD |
| Client            |   2 GB |                  2 |          1 | Differencing VHD |

VM configuration files and child disks are stored under `VMData\<VMName>`.

### 3.3 Base Disk Configuration

- Server 2022 base disk: dynamically expanding 40 GB VHD
- Windows 10 base disk: dynamically expanding 40 GB VHD
- Partition style: MBR
- System partition: 500 MB, NTFS, active
- Windows partition: remaining capacity, NTFS
- Boot mode: BIOS
- Server installation source: Windows Server 2022 ISO, install image index 2
- Client installation source: Windows 10 Pro N edition

The server base disk uses `Unattend.xml`. The client base disk uses `Unattend-win10.xml`.

## 4. Operating System and Unattended Configuration

### 4.1 Windows Server

- System locale: `sv-SE`
- UI language: `en-US`
- Input locale: `041D:0000041D`
- User locale: `sv-SE`
- Built-in Administrator password: `Linux4Ever`
- Answer file: `Unattend.xml`

### 4.2 Windows 10 Clients

- System locale: `sv-SE`
- UI language: `en-GB`
- Input locale: `sv-SE`
- User locale: `sv-SE`
- Time zone: `W. Europe Standard Time`
- Online account, wireless setup, and update-related OOBE screens are hidden as configured.
- Local administrator account:
  - Name: `MaxPPAdmin`
  - Group: Administrators
  - Password: `Linux4Ever`
- Answer file: `Unattend-win10.xml`

The lab password is required to be `Linux4Ever` when `VMconf.ps1` is started. It is used for the domain administrator credentials and for the local accounts, and is removed from the PowerShell variable after secure-string conversion.

## 5. Network Configuration

All systems use a 24-bit network mask (`255.255.255.0`) and gateway `192.168.1.1`.

| System       | IP address   | DNS          |
| ------------ | ------------ | ------------ |
| DCMaxPP      | 192.168.1.10 | 192.168.1.10 |
| FSMaxPPFS    | 192.168.1.9  | 192.168.1.10 |
| ClientMaxPP1 | 192.168.1.21 | 192.168.1.10 |
| ClientMaxPP2 | 192.168.1.22 | 192.168.1.10 |
| ClientMaxPP3 | 192.168.1.23 | 192.168.1.10 |
| ClientMaxPP4 | 192.168.1.24 | 192.168.1.10 |
| ClientMaxPP5 | 192.168.1.25 | 192.168.1.10 |
| ClientMaxPP6 | 192.168.1.26 | 192.168.1.10 |

The static network configuration is assigned to the first physical network adapter whose status is `Up`.

## 6. Active Directory Configuration

### 6.1 Domain

- Domain DNS name: `maxpp.local`
- NetBIOS name: `MAXPP`
- Forest: New forest
- DNS: Installed and enabled on the domain controller
- DSRM password: `Linux4Ever`

### 6.2 Domain Controller Roles

The following Windows Server features are installed on DCMaxPP:

- Active Directory Domain Services
- DNS Server
- Group Policy Management
- Remote Server Administration Tools for Active Directory
- Remote Server Administration Tools for DNS

### 6.3 Organizational Units

The root OU is **Stockholm**.

Structure:

```text
OU=Stockholm,<domain DN>
|-- OU=Computers
|-- OU=Users
`-- OU=Groups
```

The following computers are moved to `OU=Computers,OU=Stockholm,<domain DN>` when present:

- FSMaxPPFS
- ClientMaxPP1 through ClientMaxPP6

### 6.4 Security Groups

The following global security groups are created in `OU=Groups,OU=Stockholm,<domain DN>`:

- Consultant
- Economist
- Sales
- IT

The IT security group is a member of the built-in Administrators group.

## 7. User Configuration

User accounts are created from `employees.csv` in `OU=Users,OU=Stockholm,<domain DN>`.

- Current CSV content: 52 users
- Department distribution:
  - Consultant: 25
  - Economist: 5
  - IT: 9
  - Sales: 13
- Account state: Enabled
- Account password: `Linux4Ever`
- UPN format: `<samaccountname>@maxpp.local`
- SAM account format: `<first initial>.<last name>`, converted to lowercase
- Department membership: The value from the CSV `description` column is used as the security group name.

The following CSV fields are populated on the AD user objects:

- Given name
- Surname
- Display name
- SAM account name
- UPN
- Mobile phone
- Street address
- Postal code
- City
- Description

## 8. File Server Configuration

### 8.1 Server Configuration

- Server name: FSMaxPPFS
- Domain membership: `maxpp.local`
- IP address: 192.168.1.9
- DNS server: 192.168.1.10

The following Windows features are installed:

- File Server
- File Server Resource Manager
- Data Deduplication

### 8.2 Folder Structure

The root folder is `C:\MaxPP`.

```text
C:\MaxPP
|-- Consultant
|-- Economist
|-- Sales
|-- IT
`-- Shared
```

### 8.3 SMB Share

- Share name: `MaxPP`
- UNC path: `\\FSMaxPPFS\MaxPP`
- Folder enumeration mode: Access-based enumeration
- Share permission for `BUILTIN\Administrators`: Full control
- Share permission for `MAXPP\Domain Users`: Change

### 8.4 NTFS Permissions

Inheritance is removed from the root and departmental folders.

| Path                  | SYSTEM       | BUILTIN\Administrators | MAXPP\IT     | Other configured access                             |
| --------------------- | ------------ | ---------------------- | ------------ | --------------------------------------------------- |
| `C:\MaxPP`            | Full control | Full control           | Full control | `BUILTIN\Users`: Read and execute                   |
| `C:\MaxPP\Consultant` | Full control | Full control           | Full control | `MAXPP\Consultant`: Modify                          |
| `C:\MaxPP\Economist`  | Full control | Full control           | Full control | `MAXPP\Economist`: Modify                           |
| `C:\MaxPP\Sales`      | Full control | Full control           | Full control | `MAXPP\Sales`: Modify                               |
| `C:\MaxPP\IT`         | Full control | Full control           | Full control | None                                                |
| `C:\MaxPP\Shared`     | Full control | Full control           | Full control | `MAXPP\Sales`: Modify in the final configured state |

NTFS permissions use object inheritance and container inheritance.

**Implementation note:** `Filestructure.ps1` applies the `C:\MaxPP\Shared` NTFS configuration once for each department and removes inheritance for each run. The final explicit department grant therefore corresponds to the last department in the script's department list, `Sales`. The SMB share grants `MAXPP\Domain Users` Change access.

## 9. Group Policy Configuration

GPO name: **MaxPP-BaselineGPO**

The GPO is linked with the link enabled to:

- `OU=Computers,OU=Stockholm,<domain DN>`
- `OU=Users,OU=Stockholm,<domain DN>`

Configured settings:

| Scope    | Registry location                                                  | Value name              | Type  | Value |
| -------- | ------------------------------------------------------------------ | ----------------------- | ----- | ----- |
| Computer | `HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System`   | `InactivityTimeoutSecs` | DWORD | `300` |
| User     | `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced` | `HideFileExt`           | DWORD | `0`   |

The computer inactivity setting corresponds to a five-minute lock timeout. `HideFileExt` set to `0` makes known file extensions visible in File Explorer.

After GPO creation, a forced computer policy update is requested on the file server and all configured clients.

## 10. Deployment Scripts

| Script                    | Main configuration responsibility                                                                                                             |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `VMconf.ps1`              | Host validation, password collection, base disk creation, internal switch creation, VM creation, start order, and role configuration sequence |
| `CreateVHD.ps1`           | Windows Server 2022 parent VHD creation                                                                                                       |
| `CreateClientVHD.ps1`     | Windows 10 Pro N parent VHD creation                                                                                                          |
| `CreateVM.ps1`            | Child differencing disk and Hyper-V VM creation                                                                                               |
| `Roles/DC.ps1`            | Domain controller network configuration, name, roles, and Active Directory forest                                                             |
| `Roles/Server.ps1`        | File server network configuration, name, domain join, and server roles                                                                        |
| `Roles/Client.ps1`        | Client network configuration, name, and domain join                                                                                           |
| `Roles/OU.ps1`            | OU and security group structure, computer moves, and IT Administrators membership                                                             |
| `Roles/Users.ps1`         | CSV-based AD user creation and departmental group membership                                                                                  |
| `Roles/Filestructure.ps1` | Folder structure, NTFS permissions, and SMB share                                                                                             |
| `Roles/GPO.ps1`           | Baseline GPO creation and OU links                                                                                                            |

PowerShell Direct is used for all guest configuration. VM readiness and restart completion are checked through repeated command execution.

## 11. Deployment Sequence

The environment is created in the following implemented order:

1. Lab password validation and base disk creation.
2. Internal virtual switch creation.
3. DC, file server, and requested client VM creation.
4. Domain controller configuration and forest promotion.
5. File server configuration and domain join.
6. File structure creation.
7. Client configuration and domain joins.
8. OU and security group configuration.
9. AD user creation.
10. File structure reapplication.
11. GPO creation and linking.
12. Forced computer policy refresh on the file server and clients.

## 12. Credentials and Password Handling

The lab password is `Linux4Ever` for the implemented unattended and AD configuration.

It is applied to:

- Windows Server built-in Administrator account.
- Windows 10 local `MaxPPAdmin` account.
- DSRM password.
- AD `MAXPP\Administrator` account.
- Created AD user accounts.

The password is stored in plaintext in `Unattend.xml` and `Unattend-win10.xml`. It is provided as a SecureString to PowerShell Direct after the password prompt but is ultimately derived from the fixed lab password. It is not suitable for a production environment.
