# MaxPP Ex arbete

This project automatically creates a small Windows domain lab using Hyper-V and PowerShell.

## Prerequisites

- A Windows computer with Hyper-V enabled.
- At least **24 GB of RAM**.
- Run PowerShell **as Administrator**.
- The project files must remain together in the same folder.
- Put these Windows ISO files in the `Diskar` folder:
  - `WinSrv2022.iso`
  - `Windows10.iso`
- Make sure there are no existing Hyper-V machines named `DCMaxPP`, `FSMaxPPFS`, or `ClientMaxPP...`.

## Setup

1. Open an Administrator PowerShell window.
2. Change directory to the project folder.
3. Run:

   ```powershell
   .\VMconf.ps1
   ```

4. Enter how many client machines to create: **1 to 6**. Press Enter for the default of **2**.
5. At the password prompt, press Enter to use the lab password, or enter `Linux4Ever`.
6. Leave the script running until it finishes. Initial Windows setup can take several minutes.

## Expected result

The script creates and configures:

- One domain controller and DNS server: `DCMaxPP`
- One file server: `FSMaxPPFS`
- The number of Windows 10 clients you selected
- The `maxpp.local` domain
- Users, security groups, organizational units, and a baseline Group Policy
- A shared folder at `\\FSMaxPPFS\MaxPP`

The virtual machines use the internal Hyper-V switch `MaxPP-Switch` and the lab network `192.168.1.0/24`.

## Important

This is a lab setup, not a production-ready configuration. The shared lab password is stored in the unattended setup files. Do not use it, or the lab network settings, in a customer environment.
