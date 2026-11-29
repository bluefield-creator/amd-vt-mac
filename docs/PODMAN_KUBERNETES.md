# Podman and Kubernetes

Container and Kubernetes runtimes that reach the kext through `Virtualization.framework` (VZ), the
same path [COLIMA.md](COLIMA.md) and [DOCKER_DESKTOP.md](DOCKER_DESKTOP.md) cover.

> **Not yet validated on hardware.** These are the client setups to test. Record each result in
> [COMPATIBILITY_CHECKLIST.md](COMPATIBILITY_CHECKLIST.md).

Before any client, after every boot:

```bash
sysctl kern.hv_support          # 1
sudo build/amd-info selftest    # SVM active on every CPU
```

## Podman

Podman 6 dropped Intel Macs. Use **Podman 5.x**: it gets fixes until June 2027, and Podman Desktop
for Intel bundles it. On Intel macOS its machine provider is `applehv` (vfkit on VZ).

```bash
podman machine init --cpus 4 --memory 8192
podman machine start
podman machine info | grep -i provider   # applehv
podman run --rm quay.io/podman/hello
```

To pin the provider: `[machine] provider = "applehv"` in `~/.config/containers/containers.conf`.

## Kubernetes

### colima (k3s)

```bash
colima start --vm-type vz --kubernetes --cpu 4 --memory 8
kubectl get nodes
```

### minikube (vfkit)

minikube ≥ 1.36 and macOS ≥ 14. vfkit is minikube's preferred driver on Intel Macs.

```bash
minikube start --driver=vfkit --cpus 4 --memory 8g
kubectl get nodes
```

Multi-node clusters need `--network=vmnet-shared`; the default NAT network does not connect nodes.

### kind

kind runs nodes as containers, so it works on top of any engine above (`KIND_EXPERIMENTAL_PROVIDER=podman`
for Podman).

## When it fails

| symptom | check |
|---|---|
| client says virtualization is unsupported | `kern.hv_support` is 0: the kext is not loaded or `amdhv_hv=1` is missing |
| VM starts, then the host panics | `sudo build/amd-info log`, plus the panic report |
| VM boots, guest clock stalls | `sudo build/amd-info stats`; compare with the `tsc=reliable` note in [QEMU.md](QEMU.md) |
