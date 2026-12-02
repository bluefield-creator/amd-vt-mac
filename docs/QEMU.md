# QEMU

QEMU's `-accel hvf` runs on the kext once `kern.hv_support` is 1. The MacPorts build carries the
`com.apple.security.hypervisor` entitlement, so it needs no signing.

## Linux

```bash
qemu-system-x86_64 -accel hvf -cpu host,+invtsc -smp 4 -m 8192 -machine q35 \
  -cdrom ubuntu-desktop-amd64.iso -boot d \
  -vga virtio -display cocoa -device qemu-xhci -device usb-tablet \
  -nic user,model=virtio-net-pci
```

The guest keeps `tsc` as its clocksource with the default kernel command line. `+invtsc` tells it the
TSC is invariant. To install to a disk, add a qcow2 drive
(`qemu-img create -f qcow2 linux.qcow2 64G`, then `-drive file=linux.qcow2,if=virtio`) and drop
`-boot d` afterwards.

Expected guest log lines that are not errors:

- `TSC doesn't count with P0 frequency!`: QEMU answers the HWCR MSR with 0. Cosmetic.

## Windows (not yet tested)

These come from upstream and apply to the same QEMU and HVF stack:

- OVMF shows "Press any key to boot from CD or DVD" for a few seconds. Missing it falls through to
  PXE; restart and press a key in time.
- HVF has no SMM, so `-machine q35,smm=on` is refused and Windows 11 fails its TPM and Secure Boot
  check. At the language screen press Shift+F10 and set the `LabConfig` bypasses:

  ```cmd
  reg add HKLM\SYSTEM\Setup\LabConfig /v BypassTPMCheck /t REG_DWORD /d 1
  reg add HKLM\SYSTEM\Setup\LabConfig /v BypassSecureBootCheck /t REG_DWORD /d 1
  reg add HKLM\SYSTEM\Setup\LabConfig /v BypassRAMCheck /t REG_DWORD /d 1
  ```

## Troubleshooting

| Symptom | Check |
| --- | --- |
| `HV_DENIED` or "not supported by this hypervisor" | `sysctl kern.hv_support` is 1, and the QEMU binary carries the hypervisor entitlement |
| Host panic | send the panic report and `sudo build/amd-info log` |
