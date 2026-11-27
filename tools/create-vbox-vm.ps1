# Creates (or re-creates the settings of) the "Lunacy" VirtualBox VM in G:\VMs\Lunacy and boots the ISO.
#   create-vbox-vm.ps1 [-Iso G:\VMs\Lunacy\lunacy.iso] [-NoStart]
# VMSVGA with 3D OFF: with 3D on (vmwgfx/svga) the screen stays black; with 3D off, hardware
# rendering crashes surfaceflinger. So boot with GRUB "e" and append to the linux line:
#   nomodeset HWACCEL=0 SLEEP_STATE=none
# (software rendering; VirtualBox isn't in init.sh's no-sleep board list, so Android suspends).
# adb: NAT forwards host 5555 -> guest 5555,
# so `adb connect 127.0.0.1:5555` works once the guest runs adbd over TCP.
param([string]$Iso = 'G:\VMs\Lunacy\lunacy.iso', [switch]$NoStart)
$ErrorActionPreference = 'Stop'
$vb = 'G:\VirtualBox\VBoxManage.exe'
$name = 'Lunacy'; $dir = 'G:\VMs'
$vdi = Join-Path $dir "$name\$name.vdi"

if (-not ((& $vb list vms) -match "^`"$name`"")) {
    & $vb createvm --name $name --ostype Linux_64 --basefolder $dir --register
}
& $vb modifyvm $name --memory 4096 --cpus 4 --firmware efi --chipset ich9 `
    --graphicscontroller vmsvga --vram 128 --accelerate-3d off `
    --mouse ps2 --usbxhci on --audio-driver default --audio-controller hda --audio-out on `
    --nic1 nat --nictype1 82540EM --boot1 dvd --boot2 disk --boot3 none --boot4 none
if (-not ((& $vb showvminfo $name --machinereadable) -match '^Forwarding\(\d+\)="adb,')) {
    & $vb modifyvm $name --natpf1 'adb,tcp,127.0.0.1,5555,,5555'
}

if (-not ((& $vb showvminfo $name --machinereadable) -match '^storagecontrollername0="SATA"')) {
    & $vb storagectl $name --name SATA --add sata --controller IntelAhci --portcount 2
}
if (-not (Test-Path $vdi)) { & $vb createmedium disk --filename $vdi --size 32768 --format VDI }
& $vb storageattach $name --storagectl SATA --port 0 --device 0 --type hdd --medium $vdi
& $vb storageattach $name --storagectl SATA --port 1 --device 0 --type dvddrive --medium $Iso

if (-not $NoStart) { & $vb startvm $name --type gui }
