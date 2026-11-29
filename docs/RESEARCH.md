# Research: AMD-V on an OpenCore Hackintosh

State of the art as of 2026-11-29, and why amd-vt-mac is a fork of AMDHV.

## The problem

Every mainstream VM client on Intel macOS (Docker Desktop, Podman, colima, minikube/vfkit, QEMU
`-accel hvf`, UTM, VirtualBox 7, Parallels, VMware Fusion) runs on Apple's `Hypervisor.framework`,
either directly or through `Virtualization.framework`, which sits on top of it.

- The x86 `Hypervisor.framework` API is VMX-shaped: clients read and write VMCS fields by encoding
  (`hv_vmx_vcpu_read_vmcs`), read VMX capability MSRs and receive VMX exit reasons.
- The framework is a thin userland library. The work is done in the kernel by `AppleHV.kext`, which
  registers trap tables with xnu's `hv_support` layer and implements them with VT-x.
- On AMD, `AppleHV.kext` loads but finds no VMX, so `kern.hv_support` stays `0` and every client
  refuses to start.

SVM itself is fully available on Zen. Probed on the reference host (Ryzen 7 5700X3D, Zen 3):

```
CPUID 8000_0001 ECX[2] SVM          = 1
CPUID 8000_000A  rev 1, 32768 ASIDs
  NPT, NRIP save, VMCB clean bits, DecodeAssists, AVIC  = present
kern.hv_support                     = 0
```

## Approaches

| approach | client compatibility | cost |
|---|---|---|
| Userland shim (dyld interpose of `Hypervisor.framework`) | only clients that load the dylib; hardened runtime and SIP get in the way | low |
| Kext that registers with xnu `hv_support` in place of AppleHV | every unmodified client | high: private trap ABI, plus VMCS-on-VMCB emulation |
| Standalone SVM hypervisor with its own API | none of the existing clients | high, and nothing uses it |
| Old clients with their own VMM (VirtualBox ≤ 6, Parallels ≤ 13.1, VMware ≤ 10) | outdated, insecure | none |

Only the second option delivers what the clients need. Its core is a translation layer that
emulates VMCS state, VMX exit reasons and VMX capability MSRs on top of a VMCB, nested page tables
and SVM exit codes.

## Existing work

| project | license | approach | state |
|---|---|---|---|
| [RyzenHV](https://github.com/OverlordDev/ryzen-hypervisor.framework) | MIT | kext core, plus a userland shim and a native AppleHV-replacement mode; patches Parallels in memory | 0.7.8; Docker Desktop, Parallels 26.5 (Windows 10), VirtualBox 7, QEMU. Tested mainly on Sequoia |
| [AMDHV](https://github.com/nofendian17/amdhv) | MIT | native-only rewrite of RyzenHV: registers in place of AppleHV, no shim, no client patches | 0.5.0 (2026-11-27); Docker Desktop (VZ), colima, Kiri, VirtualBox 7.2, Android emulator, QEMU. Validated on macOS 26.7.3 |
| [osx-svm-poc](https://github.com/nekkitl/osx-svm-poc) | GPL-2.0 | research SVM provider and validation tools | limited VMRUN→VMEXIT path; explicitly not a hypervisor |
| [SVMDriver](https://github.com/ilertnost/SVMDriver) | GPL-3.0 | experimental SVM kext | early; claims the framework cannot be redirected, which RyzenHV and AMDHV disprove |
| [Ryzentosh-CPU](https://github.com/ownback/Ryzentosh-CPU) | MIT | planned successor that starts from RyzenHV | documentation only |

Community compatibility guides (for example [ChefKiss](https://chefkissinc.github.io/guides/hackintosh/compatibility))
still list AppleHV-based VMs as broken on AMD. They predate these projects.

## Decision

amd-vt-mac is a fork of AMDHV, imported with its full history:

- It already implements the only approach that works with unmodified clients.
- It is native-only, so it is smaller to own than RyzenHV (no shim, no binary patching).
- It already handles CPUs that come online after the kext starts, which broke RyzenHV on Tahoe
  ([RyzenHV issue 1](https://github.com/OverlordDev/ryzen-hypervisor.framework/issues/1)).
- Upstream validated 0.5.0 on macOS 26.7.3, the reference host's build.
- MIT: the upstream copyright stays in `LICENSE`.

## Reference host

| | |
|---|---|
| CPU | AMD Ryzen 7 5700X3D (Zen 3, 8C/16T) |
| macOS | 26.7.3 (25G342) |
| Bootloader | OpenCore, Lilu, `revpatch=sbvmm` |
| SIP | enabled; the kext is injected unsigned by OpenCore (`Kernel → Add`) |
| Toolchain | Xcode 26.6, SDK 26.5 |
| Build | `make test` all passing; `make kext tools` links, all 398 imported kernel symbols resolve against this kernel |

## Client priorities

1. Containers: Docker (colima or Docker Desktop on VZ), Podman 5.x, Kubernetes (colima k3s, minikube
   with vfkit). See [PODMAN_KUBERNETES.md](PODMAN_KUBERNETES.md).
2. QEMU `-accel hvf` for VM work. Open issue: Linux guests need `tsc=reliable` ([QEMU.md](QEMU.md)).
3. Parallels Desktop and VMware Fusion, later. Parallels rejects `AuthenticAMD` in `prl_vm_app`
   before any `hv_*` call, so it needs a client-side patch, as RyzenHV does. Fusion does not get past
   the Windows boot logo on RyzenHV either.

## Sources

- AMD64 Architecture Programmer's Manual, Vol. 2, ch. 15 (SVM)
- Intel SDM, Vol. 3C, ch. 23–28 (VMX), for what is being emulated
- bhyve `sys/amd64/vmm/amd/` (BSD): may be ported with its copyright kept
- Linux KVM `arch/x86/kvm/svm/` (GPL): reference only, no code copied
- [Podman 6 drops Intel Macs](https://podman-desktop.io/blog/intel-mac-podman-6-transition)
- [minikube vfkit driver](https://minikube.sigs.k8s.io/docs/drivers/vfkit/)
