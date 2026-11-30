$ServerDisk = 'C:\VM\Diskar\ModerdiskW2022.vhd'
$KlientDisk = 'C:\VM\Windows10.iso'
$ServerVHD = 'C:\VM\VMData'
$VMNR=1
$VMCount = Read-Host "Hur många VM ska skapas?"



for ($VMNR=1; $VMNR -le $VMCount; $VMNR++) {
  $VMName=[string]"MaxPPVM$VMNR"

Write-Host "Creating VM: $VMName"

$VMPath = Join-Path -Path $ServerVHD -ChildPath $VMName
$ChildVHD = Join-Path $VMPath 'OSDisk.vhd'

New-Item -ItemType Directory -Path $VMPath -Force | Out-Null


   
    New-VHD `
        -Path $ChildVHD `
        -ParentPath $ServerDisk `
        -Differencing | Out-Null


#ServerVM
    New-VM `
        -Name $VMName `
        -MemoryStartupBytes 4GB `
        -VHDPath $ChildVHD `
        -Path $VMPath `
        -Generation 1 `
        -SwitchName 'Private Network' 
        Set-VMProcessor -VMName $VMName -Count 2

   
    # Add-VMdvdDrive -VMName $VMName -Path $ServerDisk 
    # $DVD = Get-VMDvdDrive -VMName $VMName
    # Set-VMFirmware -VMName $VMName -EnableSecureBoot Off -FirstBootDevice $DVD

Write-Host "$VMName created successfully."
}
Start-VM -Name 'MaxPPVM1' 


# Get-Command -Module hyper-v | Out-GridView