# ChromexATOS

The Chrome guest image for **A&T OS**. This is a separate download, not part of the OS.

A&T OS runs Chrome inside its own hypervisor, in a small Linux guest called the "app box". Linux lives only in this guest image, never in the A&T kernel or the OS image.

- `guest/chrome-vm/build.sh` builds `chrome-vm.img`, `vmlinuz` and `initrd.img`.
- The `chrome-vm` workflow publishes them, with `SHA256SUMS` and `LICENSES.txt`, as the **chrome-vm-latest** release.
- The Chrome window in A&T OS downloads that release over https and checks every file against `SHA256SUMS`.

Chromium is under the BSD licence; the other components' licences are in `LICENSES.txt` in the release.
