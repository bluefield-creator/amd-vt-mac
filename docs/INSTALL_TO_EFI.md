# Install to the OpenCore EFI

The kext is added with no boot-args, so it boots inert and is armed after login by the LaunchDaemon
(`scripts/autoarm/install.sh`). Build it first with `make kext tools`, and keep a working EFI
without the kext to fall back on.

## 1. Mount the EFI and back up the config

```bash
diskutil list                      # the EFI partition of the boot disk, e.g. disk0s1
sudo diskutil mount disk0s1
PLIST=/Volumes/EFI/EFI/OC/config.plist
cp -p "$PLIST" "$PLIST.pre-amdhv"
```

## 2. Copy the kext

```bash
rm -rf /Volumes/EFI/EFI/OC/Kexts/AMDHV.kext
ditto build/AMDHV.kext /Volumes/EFI/EFI/OC/Kexts/AMDHV.kext
```

## 3. Add the Kernel → Add entry

Skip this when `Print :Kernel:Add` already lists `AMDHV.kext`.

```bash
N=$(/usr/libexec/PlistBuddy -c 'Print :Kernel:Add' "$PLIST" | grep -c BundlePath || true)
/usr/libexec/PlistBuddy \
  -c "Add :Kernel:Add:$N dict" \
  -c "Add :Kernel:Add:$N:Arch string x86_64" \
  -c "Add :Kernel:Add:$N:BundlePath string AMDHV.kext" \
  -c "Add :Kernel:Add:$N:Comment string amd-vt-mac" \
  -c "Add :Kernel:Add:$N:Enabled bool true" \
  -c "Add :Kernel:Add:$N:ExecutablePath string Contents/MacOS/AMDHV" \
  -c "Add :Kernel:Add:$N:MaxKernel string" \
  -c "Add :Kernel:Add:$N:MinKernel string" \
  -c "Add :Kernel:Add:$N:PlistPath string Contents/Info.plist" \
  "$PLIST"
```

`BundlePath` is relative to `EFI/OC/Kexts/`; `ExecutablePath` and `PlistPath` are relative to the
bundle. Leave `MinKernel` and `MaxKernel` empty.

## 4. Validate

Run `ocvalidate` from the OpenCorePkg release that matches your OpenCore version
(`nvram 4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102:opencore-version`):

```bash
ocvalidate "$PLIST"
```

## 5. Reboot and arm

```bash
kextstat | grep -i amdhv              # loaded
sysctl kern.hv_support                # 0: inert
sudo ./scripts/autoarm/install.sh     # arms now and at every boot
sudo build/amd-info selftest          # SVM active on every CPU
```

## Rollback

```bash
sudo ./scripts/autoarm/install.sh --uninstall
cp -p "$PLIST.pre-amdhv" "$PLIST"
rm -rf /Volumes/EFI/EFI/OC/Kexts/AMDHV.kext
```

Then reboot. Remove any RyzenHV or AMDHV entry as well: only one hypervisor kext can register.
