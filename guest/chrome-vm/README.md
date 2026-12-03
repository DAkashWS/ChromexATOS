# Separate Chromium guest image

This directory documents the planned `chrome-vm.img` release artifact. The image runs inside
the [A&T VMM](../../docs/VMM.md) and is distributed separately from the A&T OS disk image.

`build.sh` (Ubuntu 24.04, as root; CI runs it in `.github/workflows/chrome-vm.yml`) makes:
`chrome-vm.img.gz` (ext4 root, label CHROMEVM), `vmlinuz` and `initrd.img` (Ubuntu's `linux-image-virtual`,
virtio drivers), `SHA256SUMS` and `LICENSES.txt`. The root holds Chromium (the official open-source snapshot
build), its runtime libraries, fonts and CA certificates; at boot a service starts `cage` (a one-window
Wayland compositor) showing Chromium full screen on virtio-gpu, and the guest gets its address by DHCP.
CI publishes them as the `chrome-vm-latest` release.

    sudo guest/chrome-vm/build.sh OUTDIR                 # the real image (needs Google's snapshot server)
    sudo SKIP_CHROMIUM=1 guest/chrome-vm/build.sh OUTDIR # a trial without Chromium

*Partial*: checked here only as a trial without Chromium, booted in QEMU (network up, the Chromium service
starts). The full build with Chromium runs only in CI. The A&T hypervisor cannot boot it yet: it needs
steps 3-4 (platform devices, virtio) of `docs/VMM.md`.

Chromium is BSD-licensed and includes third-party components under their own licenses. The
guest kernel is GPL-2.0-only with the Linux syscall exception where applicable. The guest release
must include the applicable license notices and meet the source distribution obligations for
the components it ships.
