#!/bin/bash
# Build chrome-vm.img: the guest disk for A&T OS's Chrome app box. Runs on Ubuntu 24.04 as root (CI).
# This is NOT part of A&T OS: it is a separate guest image, downloaded on first use and checked by SHA-256.
#
#   sudo guest/chrome-vm/build.sh [OUTDIR]
#
# Inside: Ubuntu's minimal KVM kernel (virtio drivers), its initramfs, and a root with Chromium (an
# official open-source snapshot build, BSD licence), its runtime libraries, fonts and CA certificates.
# At boot it logs nobody in: a tiny service starts cage (a one-window Wayland compositor) showing Chromium
# full screen on virtio-gpu. Output: chrome-vm.img.gz, vmlinuz, initrd.img, SHA256SUMS, LICENSES.txt.
set -euo pipefail
OUT=${1:-$PWD/guest-out}
MIRROR=${MIRROR:-http://archive.ubuntu.com/ubuntu}
WORK=$(mktemp -d /var/tmp/chrome-vm.XXXXXX)
R=$WORK/root
mkdir -p "$OUT"
cleanup() { for m in proc sys dev; do umount "$R/$m" 2>/dev/null || true; done; }
trap cleanup EXIT

apt-get install -y -q debootstrap e2fsprogs unzip curl >/dev/null

echo "== base"
debootstrap --variant=minbase --include=systemd,systemd-sysv,udev,dbus,ca-certificates noble "$R" "$MIRROR" >"$WORK/bootstrap.log"
printf 'deb %s noble main universe\ndeb %s noble-updates main universe\n' "$MIRROR" "$MIRROR" > "$R/etc/apt/sources.list"
cp /etc/resolv.conf "$R/etc/resolv.conf"
mount -t proc proc "$R/proc"; mount --bind /dev "$R/dev"; mount --bind /sys "$R/sys"

echo "== guest kernel, compositor, Chromium's libraries, fonts"
cat > "$R/tmp/pk.sh" <<'X'
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q --no-install-recommends linux-image-virtual initramfs-tools \
  cage seatd libdrm2 libgbm1 libegl1 libgles2 mesa-libgallium libgl1-mesa-dri libwayland-client0 libwayland-egl1 libxkbcommon0 \
  libnss3 libnspr4 libatk1.0-0t64 libatk-bridge2.0-0t64 libcups2t64 libgtk-3-0t64 libasound2t64 libxcomposite1 \
  libxdamage1 libxrandr2 libxshmfence1 libpango-1.0-0 libcairo2 libdbus-1-3 libexpat1 libudev1 \
  fonts-noto-core fonts-noto-color-emoji fonts-inter ca-certificates \
  systemd-resolved iproute2
apt-get clean
X
chroot "$R" /bin/bash /tmp/pk.sh >"$WORK/packages.log" 2>&1 || { tail -30 "$WORK/packages.log"; exit 1; }

echo "== Chromium (official snapshot build)"
if [ -n "${SKIP_CHROMIUM:-}" ]; then # local trial builds where Google's servers are not reachable
  REV=none; mkdir -p "$R/opt/chrome-linux"; printf '#!/bin/sh\nexec sleep infinity\n' > "$R/opt/chrome-linux/chrome"
  chmod +x "$R/opt/chrome-linux/chrome"
else
REV=$(curl -fsSL https://commondatastorage.googleapis.com/chromium-browser-snapshots/Linux_x64/LAST_CHANGE)
curl -fsSL -o "$WORK/chrome-linux.zip" \
  "https://commondatastorage.googleapis.com/chromium-browser-snapshots/Linux_x64/$REV/chrome-linux.zip"
mkdir -p "$R/opt"
unzip -q "$WORK/chrome-linux.zip" -d "$R/opt"
fi
echo "$REV" > "$R/opt/chrome-linux/REVISION"

echo "== start Chromium full screen at boot"
cat > "$R/etc/systemd/system/chrome.service" <<'X'
[Unit]
Description=Chromium for the A&T OS app box
After=systemd-user-sessions.service network-online.target seatd.service
Wants=network-online.target seatd.service
[Service]
User=chrome
PAMName=login
TTYPath=/dev/tty1
Environment=XDG_RUNTIME_DIR=/run/chrome
# A&T's app box gives the guest a plain framebuffer (simpledrm), no GPU: draw with the CPU
Environment=WLR_RENDERER=pixman WLR_NO_HARDWARE_CURSORS=1
RuntimeDirectory=chrome
ExecStart=/usr/bin/cage -s -- /opt/chrome-linux/chrome --ozone-platform=wayland --no-first-run \
  --start-fullscreen --user-data-dir=/home/chrome/profile --password-store=basic
Restart=always
[Install]
WantedBy=multi-user.target
X
cat > "$R/tmp/cfg.sh" <<'X'
set -e
useradd -m -G video,render,input,_seatd chrome 2>/dev/null || useradd -m -G video,input chrome
systemctl enable chrome seatd systemd-networkd systemd-resolved >/dev/null 2>&1 || true
printf '[Match]\nName=en*\n[Network]\nDHCP=yes\n' > /etc/systemd/network/10-dhcp.network
echo chrome-vm > /etc/hostname
echo 'LABEL=CHROMEVM / ext4 defaults,noatime 0 1' > /etc/fstab
systemctl set-default multi-user.target >/dev/null
X
chroot "$R" /bin/bash /tmp/cfg.sh
cp "$R"/boot/vmlinuz-* "$OUT/vmlinuz"
cp "$R"/boot/initrd.img-* "$OUT/initrd.img"
cleanup

echo "== licences"
{
  echo "chrome-vm.img: a guest image for A&T OS's app box. Not part of A&T OS."
  echo
  echo "Chromium snapshot r$REV - BSD 3-clause licence, with third-party components under their own licences"
  echo "(see /opt/chrome-linux/ inside the image; source: https://chromium.googlesource.com/chromium/src)."
  echo "Linux kernel (linux-image-virtual) - GPL-2.0-only; Ubuntu packages - each under its own licence"
  echo "(/usr/share/doc/*/copyright inside the image; source: Ubuntu's archive, apt-get source)."
} > "$OUT/LICENSES.txt"

echo "== the disk"
rm -f "$OUT/chrome-vm.img" "$OUT/chrome-vm.img.gz"
mkfs.ext4 -q -L CHROMEVM -d "$R" "$OUT/chrome-vm.img" 3G
gzip -9 "$OUT/chrome-vm.img"
chmod a+r "$OUT"/* # the kernel file comes out root-only; the release upload runs as a normal user
(cd "$OUT" && sha256sum chrome-vm.img.gz vmlinuz initrd.img > SHA256SUMS)
cat "$OUT/SHA256SUMS"
ls -la "$OUT"
