<h1 align="center">amd-vt-mac</h1>

<p align="center">
  <strong>AMD-V hardware virtualization for macOS on OpenCore Hackintoshes.</strong>
</p>

<p align="center">
<img alt="License" src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" />
<img alt="macOS" src="https://img.shields.io/badge/macOS-26-18181B.svg?style=flat-square&logo=apple" />
<img alt="CPU" src="https://img.shields.io/badge/CPU-AMD%20Zen-ED1C24.svg?style=flat-square&logo=amd" />
<img alt="OpenCore" src="https://img.shields.io/badge/OpenCore-1.0.8-4B5563.svg?style=flat-square" />
</p>

---

On a Hackintosh with an AMD CPU, Apple's `AppleHV.kext` finds no Intel VT-x, so
`Hypervisor.framework` reports no support and every VM and container runtime refuses to start.

amd-vt-mac is a kernel extension that registers with macOS in place of AppleHV and implements the
same interface on AMD-V (SVM). The unmodified `Hypervisor.framework` and
`Virtualization.framework` run on it, so clients need no patches.

## A fork of AMDHV

amd-vt-mac is a fork of [AMDHV](https://github.com/nofendian17/amdhv) 0.5.0, kept with its full
history. It hardens the kext, fixes guest correctness bugs, and adds an inert install that is armed
after boot.

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Security</h3>
      <ul>
        <li>VM creation requires the <code>com.apple.security.hypervisor</code> entitlement, as on Apple's AppleHV. Any local process could create VMs before.</li>
        <li><code>hv_vm_protect</code> can no longer make memory that was only readable writable, which let a guest write into root-owned files.</li>
        <li>Fixed a use-after-free when a VM call raced the VM's destruction.</li>
        <li>Per-VM limits on wired guest memory, page tables and mappings.</li>
        <li>The kernel log is root-only and holds no kernel or physical addresses.</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Host safety</h3>
      <ul>
        <li><code>#DB</code>, <code>#AC</code> and <code>#MC</code> are always intercepted, so a guest can no longer hang a host core in an exception loop, and machine checks reach macOS.</li>
        <li>Unmapping and protecting large ranges skips what isn't mapped, instead of locking up the process.</li>
        <li>Fixed a deadlock on the in-kernel APIC path.</li>
        <li>An exhausted ASID pool fails vCPU creation instead of running guests with the host's ASID.</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Guest correctness</h3>
      <ul>
        <li>The guest TSC stays consistent across vCPUs and monotonic across sleep, so Linux keeps its <code>tsc</code> clocksource without <code>tsc=reliable</code>.</li>
        <li><code>SPEC_CTRL</code> and <code>PRED_CMD</code> are virtualized, so guest IBRS, STIBP, SSBD and IBPB take effect, with an IBPB between VMs.</li>
        <li>Nested page faults report the faulting address and qualification correctly.</li>
        <li>The guest CPL follows SS and mode changes.</li>
        <li>CR0 writes use the selective intercept, so <code>CLTS</code> no longer exits.</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Install and operation</h3>
      <ul>
        <li>The kext boots inert and is armed at runtime with <code>amd-info arm</code>, or at every boot by a LaunchDaemon that stays inert after a failed arm.</li>
        <li>Arming rescans for CPUs that came online after the kext started, which on macOS 26 is all but the boot CPU.</li>
        <li><code>install-to-efi.sh</code> writes the kext paths OpenCore expects.</li>
      </ul>
    </td>
  </tr>
</table>

## Compatibility

### Works

| Client | Notes |
| --- | --- |
| QEMU `-accel hvf` | Linux guests boot and run hardware-accelerated, with a stable TSC clocksource. Use `-cpu host,+invtsc`. |
| Podman 5 (`applehv`) | `podman machine` runs on Virtualization.framework through vfkit; containers run. Use the official 5.x `podman-installer-macos-amd64.pkg`. |
| Hypervisor.framework API | All 79 public x86 functions answer (`hvf-probe --matrix`). |

### Doesn't work

| Client | Reason |
| --- | --- |
| Parallels Desktop | Refuses `AuthenticAMD` in its own CPU check before it reaches the hypervisor. |
| VMware Fusion | Not supported. |
| Podman 6 | Dropped Intel Macs. The MacPorts port is 6.x. |

### Known issue

A host panic (`pmap_page_protect`) has been seen when a VM was started after the Mac had slept and
woken with the kext armed. It is under investigation; until it is fixed, reboot before starting VMs
after a sleep.

### Not yet tested

Docker Desktop, colima, Kiri, VirtualBox 7, the Android emulator, Kubernetes (kind, minikube,
colima k3s) and Windows guests. Per-client notes from upstream are in [docs/CLIENTS.md](docs/CLIENTS.md).

## Requirements

- An AMD Zen CPU with **SVM Mode** enabled in the firmware.
- OpenCore.
- Xcode or the Command Line Tools to build.

## Build

```bash
make test         # host unit tests
make kext tools   # build/AMDHV.kext, build/amd-info, build/hvf-smoke, build/hvf-probe
```

## Install

The kext boots inert and is armed once the system is up, so a fault while arming never stops the
Mac from booting.

1. Copy `build/AMDHV.kext` to `EFI/OC/Kexts/` and add its `Kernel → Add` entry: steps 1–3 and 5 of
   [docs/INSTALL_TO_EFI.md](docs/INSTALL_TO_EFI.md). Skip step 4; no boot-args are needed.
2. Reboot.
3. Install the boot-time arming daemon:
   ```bash
   sudo ./scripts/autoarm/install.sh
   ```
4. Check:
   ```bash
   sysctl kern.hv_support         # 1
   sudo build/amd-info selftest   # SVM active on every CPU
   build/hvf-smoke                # PASS
   ```

The daemon turns SVM on, registers the hypervisor traps and sets `kern.hv_support`. If an arm attempt
never finishes, the next boot stays inert; remove `/var/db/amd-vt-mac/arm-in-progress` to try again.
`sudo ./scripts/autoarm/install.sh --uninstall` removes it.

To arm at boot from the kernel instead, `./scripts/install-to-efi.sh /Volumes/EFI` adds the kext with
`amdhv_enable_svm=1 amdhv_hv=1`.

## Boot-args

| Boot-arg | Effect |
| --- | --- |
| `amdhv_enable_svm=1` | Turn SVM on at boot instead of with `amd-info arm`. |
| `amdhv_hv=1` | Register the hypervisor traps at boot. |
| `amdhv_hv_sysctl=0` | Leave `kern.hv_support` alone. |
| `amdhv_tpr_shadow=0` | Hide the TPR shadow from guests. |
| `amdhv_apic=1` | Enable the in-kernel APIC (experimental). |
| `amdhv_loglevel=N` | Kernel log level, also settable with `amd-info level N`. |
| `-amdhv_off` | The kext loads and does nothing. |

## Troubleshooting

```bash
sysctl kern.hv_support               # 0: not armed, see /var/log/amd-vt-mac-arm.log
sudo build/amd-info stats            # vmInvalidExits and assertFailures stay 0
sudo build/amd-info log -f           # live kernel log
```

Only one hypervisor kext can register: remove RyzenHV or AMDHV from the EFI first.

## Limits

- Only processes with the `com.apple.security.hypervisor` entitlement can create VMs.
- One VM per process, up to 64 vCPUs per VM and 64 host CPUs.
- Guest memory is wired while mapped, up to 75% of physical RAM per VM, in 4 KiB pages.
- No SMM, so Windows 11 needs its TPM and Secure Boot checks bypassed.

## Repository guide

| Path | Purpose |
| --- | --- |
| `kext/Source/core/` | Service, VM and vCPU lifecycle, Hypervisor.framework front end, user client |
| `kext/Source/svm/` | SVM enablement, VMCB, guest entry, ASIDs, MSR maps, TSC |
| `kext/Source/memory/` | Nested page tables, address spaces, guest memory pinning |
| `kext/Source/vmcs/` | VMCS emulation on top of the VMCB |
| `kext/Source/arch/` | x86 definitions, APIC models |
| `kext/Source/policy/` | Host-testable sleep, TLB, deadline and FPU policies |
| `include/` | Kext and tools ABI |
| `tools/` | `amd-info`, `hvf-smoke`, `hvf-probe` |
| `scripts/` | EFI install, boot-time arming, symbol check |
| `tests/` | Host unit tests |
| `docs/` | Install, client and API references |

## Credits

A fork of [AMDHV](https://github.com/nofendian17/amdhv) by Illia Haidai, itself a rewrite of
[RyzenHV](https://github.com/OverlordDev/ryzen-hypervisor.framework). MIT, see [LICENSE](LICENSE).

<div align="center">
  <sub>Made for AMD Hackintoshes with C++, SVM and a lot of VMEXITs.</sub>
</div>
