#!/usr/bin/env bash
# Installs angelOS from the ISO onto an empty virtual disk and boots the result — all without a window
# (DP-1 never sees it). The tree's angelos-install-disk is pushed into the live first, so a change to it
# needs no new ISO. Then the disk alone is booted, the test user logs in (QMP keys) and the first desktop is
# photographed through a guest agent the test puts on the disk (test-only; screendump can't see virgl).
#
#   iso/test-install.sh ~/Work/AngelOS/export/iso/angelos-*.iso
#   ENCRYPT=1 TPM2=1 iso/test-install.sh <iso>  (swtpm; disposable test passphrase)
#   ENCRYPT=1 TPM2=1 QEMU_TEST=0 HEADLESS=1 iso/test-install.sh <iso>  (full angelOS install)
#   ACCEL=tcg,thread=multi NICE=0 OUT_DIR=/tmp/angel-test iso/test-install.sh <iso>
#   (progress.txt, install.log, esp.txt, luks-header.txt, login-*.png, boot-journal.txt, user-journal.txt)
set -Eeuo pipefail

ISO="${1:?usage: iso/test-install.sh <iso>}"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
D="${OUT_DIR:-$HOME/Work/AngelOS/vm/runs/install-$(date +%m%d-%H%M)}"
ENCRYPT="${ENCRYPT:-0}" TPM2="${TPM2:-0}"
QEMU_TEST="${QEMU_TEST:-1}" QEMU_MEM="${QEMU_MEM:-4096}" QEMU_SMP="${QEMU_SMP:-4}"
INSTALL_TIMEOUT="${INSTALL_TIMEOUT:-3600}"
DISK_PASSPHRASE="${DISK_PASSPHRASE:-angelos-test-passphrase}"
HEADLESS="${HEADLESS:-0}"
[[ $ENCRYPT == 0 || $ENCRYPT == 1 ]] || { echo "ENCRYPT must be 0 or 1" >&2; exit 2; }
[[ $TPM2 == 0 || $TPM2 == 1 ]] || { echo "TPM2 must be 0 or 1" >&2; exit 2; }
[[ $QEMU_TEST == 0 || $QEMU_TEST == 1 ]] || { echo "QEMU_TEST must be 0 or 1" >&2; exit 2; }
[[ $INSTALL_TIMEOUT =~ ^[1-9][0-9]*$ ]] || { echo "INSTALL_TIMEOUT must be a positive number of seconds" >&2; exit 2; }
[[ $ENCRYPT == 1 || $TPM2 == 0 ]] || { echo "TPM2=1 requires ENCRYPT=1" >&2; exit 2; }
if [[ $ENCRYPT == 1 && ${#DISK_PASSPHRASE} -lt 12 ]]; then
  echo "DISK_PASSPHRASE must be at least 12 characters" >&2; exit 2
fi
if [[ -e /dev/kvm ]]; then DEFAULT_ACCEL=kvm; DEFAULT_CPU=host
else DEFAULT_ACCEL=tcg,thread=multi; DEFAULT_CPU=max
fi
ACCEL="${ACCEL:-$DEFAULT_ACCEL}" QEMU_CPU="${QEMU_CPU:-$DEFAULT_CPU}" NICE="${NICE:-15}"
DISPLAY_ARGS=(-device virtio-vga-gl,xres=1920,yres=1080 -display egl-headless)
[[ $HEADLESS == 1 ]] && DISPLAY_ARGS=(-display none)
mkdir -p "$D"
cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$D/vars.fd"
qemu-img create -q -f qcow2 "$D/disk.qcow2" 40G
TPM_ARGS=()
if [[ $TPM2 == 1 ]]; then
  command -v swtpm >/dev/null || { echo "TPM2 test requires swtpm" >&2; exit 2; }
  mkdir -p -m 700 "$D/tpm-state"
  TPM_ARGS=(-chardev "socket,id=chrtpm,path=$D/swtpm.sock" -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0)
fi
g() { timeout 60 python3 -I "$HERE/qga.py" "$D/qga.sock" "$1"; }
stop_vm() { [[ -s "$D/qemu.pid" ]] && kill "$(cat "$D/qemu.pid")" 2>/dev/null || true; }
stop_tpm() { [[ -s "$D/swtpm.pid" ]] && kill "$(cat "$D/swtpm.pid")" 2>/dev/null || true; }
stop() { stop_vm; stop_tpm; }
start_tpm() {
  [[ $TPM2 == 1 ]] || return 0
  if [[ -S "$D/swtpm.sock" && -s "$D/swtpm.pid" ]] && kill -0 "$(cat "$D/swtpm.pid")" 2>/dev/null; then
    return 0
  fi
  rm -f "$D/swtpm.sock" "$D/swtpm-ctrl.sock"
  swtpm socket --tpm2 --tpmstate dir="$D/tpm-state" \
    --server type=unixio,path="$D/swtpm.sock" \
    --ctrl type=unixio,path="$D/swtpm-ctrl.sock" \
    --log file="$D/swtpm.log",level=1 \
    --pid file="$D/swtpm.pid" --daemon
  for ((i = 0; i < 50; i++)); do [[ -S "$D/swtpm.sock" ]] && break; sleep 0.1; done
  [[ -S "$D/swtpm.sock" ]] || { echo "swtpm did not start; see $D/swtpm.log" >&2; exit 1; }
}
# the disk goes also when the test fails (KEEP_DISK=1 keeps it to look into)
trap 'stop; [[ ${KEEP_DISK:-0} == 1 ]] || rm -f "$D/disk.qcow2"' EXIT
vm() { # common QEMU, then the boot-specific arguments
  nice -n "$NICE" qemu-system-x86_64 -accel "$ACCEL" -cpu "$QEMU_CPU" -smp "$QEMU_SMP" -m "$QEMU_MEM" -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
    -drive if=pflash,format=raw,file="$D/vars.fd" \
    -drive file="$D/disk.qcow2",if=virtio,format=qcow2 \
    -audiodev none,id=snd -nic user,model=virtio-net-pci "${TPM_ARGS[@]}" \
    -qmp "unix:$D/qmp.sock,server,nowait" -daemonize -pidfile "$D/qemu.pid" "$@"
}

# 1. the live, with the guest agent
start_tpm
vm -cdrom "$ISO" -boot d "${DISPLAY_ARGS[@]}" \
  -device virtio-serial -chardev "socket,path=$D/qga.sock,server=on,wait=off,id=qga0" \
  -device virtserialport,chardev=qga0,name=org.qemu.guest_agent.0
for ((i = 0; i < 60; i++)); do g true 2>/dev/null && break; sleep 5; done
g true || { echo "✕ the live's guest agent never answered"; exit 1; }
S="$HERE/profile/airootfs/usr/local/bin/angelos-install-disk"
if [[ "$(g 'test -x /usr/local/bin/angelos-install-disk && sha256sum </usr/local/bin/angelos-install-disk' 2>/dev/null)" == "$(sha256sum <"$S")" ]]; then
  echo "the image's own angelos-install-disk"
else
  echo "angelos-install-disk from the tree (the image has another or none)"
  g "echo $(base64 -w0 "$S") | base64 -d >/usr/local/bin/angelos-install-disk && chmod 755 /usr/local/bin/angelos-install-disk"
fi
g "angelos-install-disk list" >"$D/list.json"
if [[ $ENCRYPT == 1 ]]; then
  install_input="$(printf '%s\n%s\n' angel-test "$DISK_PASSPHRASE" | base64 -w0)"
else
  install_input="$(printf '%s\n' angel-test | base64 -w0)"
fi
g "printf '%s' '$install_input' | base64 -d >/tmp/install-input"
g "setsid sh -c 'INSTALL_DISK=/dev/vda INSTALL_CONFIRM=/dev/vda INSTALL_USER=tester \
   INSTALL_TZ=Europe/Moscow INSTALL_LOCALE=ru_RU.UTF-8 INSTALL_ENCRYPT=$ENCRYPT INSTALL_TPM2=$TPM2 INSTALL_QEMU_TEST=$QEMU_TEST \
   angelos-install-disk </tmp/install-input >/tmp/progress 2>/tmp/err; echo \$? >/tmp/rc' \
   </dev/null >/dev/null 2>&1 &"
start=$SECONDS last=""
while ((SECONDS - start < INSTALL_TIMEOUT)); do
  sleep 20
  p="$(g 'tail -n 1 /tmp/progress' 2>/dev/null || true)"
  [[ $p != "$last" ]] && { echo "$((SECONDS - start)) s: $p"; last=$p; }
  rc="$(g 'cat /tmp/rc 2>/dev/null' 2>/dev/null || true)"
  [[ -n $rc ]] && break
done
g "cat /tmp/progress" >"$D/progress.txt" || true
g "cat /var/log/angelos-install.log" >"$D/install.log" || true
g "cat /tmp/err" >"$D/err.txt" || true
g "mkdir -p /tmp/esp && mount -o ro /dev/vda1 /tmp/esp && find /tmp/esp; umount /tmp/esp" >"$D/esp.txt" 2>&1 || true
if [[ $ENCRYPT == 1 ]]; then
  g "cryptsetup luksDump /dev/vda2" >"$D/luks-header.txt" 2>&1 || true
  disk_key="$(printf '%s' "$DISK_PASSPHRASE" | base64 -w0)"
  g "printf '%s' '$disk_key' | base64 -d | cryptsetup open --test-passphrase --key-file=- /dev/vda2" >"$D/unlock.txt" 2>&1
  if g "cryptsetup status angelos-cryptroot" >/dev/null 2>&1; then
    ROOT_DEV=/dev/mapper/angelos-cryptroot
  else
    g "printf '%s' '$disk_key' | base64 -d | cryptsetup open --key-file=- /dev/vda2 angelos-test-root" >>"$D/unlock.txt" 2>&1
    ROOT_DEV=/dev/mapper/angelos-test-root
  fi
else
  ROOT_DEV=/dev/vda2
fi
# test-only: the guest agent onto the installed system, so its desktop can be photographed (virgl)
[[ $rc == 0 ]] && g "mount -o subvol=@ $ROOT_DEV /mnt && mount -o subvol=@pkg $ROOT_DEV /mnt/var/cache/pacman/pkg &&
  arch-chroot /mnt pacman -S --noconfirm --needed qemu-guest-agent && arch-chroot /mnt systemctl enable qemu-guest-agent;
  sync; umount -R /mnt" >"$D/agent.txt" 2>&1 || echo "✕ no guest agent on the disk, see agent.txt"
if [[ $ENCRYPT == 1 ]] && g "cryptsetup status angelos-test-root" >/dev/null 2>&1; then
  g "cryptsetup close angelos-test-root" >>"$D/agent.txt" 2>&1 || true
fi
g "sync; systemctl poweroff" >/dev/null 2>&1 || true
for ((i = 0; i < 120; i++)); do kill -0 "$(cat "$D/qemu.pid")" 2>/dev/null || break; sleep 1; done; stop_vm
[[ $rc == 0 ]] || { echo "✕ install failed (rc=${rc:-timeout}), see $D/err.txt and install.log"; cat "$D/err.txt"; exit 1; }
echo "install: $((SECONDS - start)) s"

# 2. the disk alone
start_tpm
vm "${DISPLAY_ARGS[@]}" \
  -device virtio-serial -chardev "socket,path=$D/qga.sock,server=on,wait=off,id=qga0" \
  -device virtserialport,chardev=qga0,name=org.qemu.guest_agent.0
if [[ $HEADLESS == 1 ]]; then
  for ((i = 0; i < 180; i++)); do g true 2>/dev/null && break; sleep 5; done
  g true || { echo "✕ installed system did not reach the guest agent; encrypted boot or TPM unlock failed"; exit 1; }
  if [[ $ENCRYPT == 1 ]]; then
    g "cryptsetup status angelos-cryptroot && cryptsetup luksDump /dev/vda2" >"$D/boot-crypto.txt"
  fi
  g "journalctl -b --no-pager -o short-monotonic" >"$D/boot-journal.txt" 2>/dev/null || true
  g "systemctl poweroff" >/dev/null 2>&1 || true
  sleep 5; stop
  echo "$D"
  exit 0
fi
# qmp <keys…> (QEMU key names: a b … minus ret) — the keyboard works with virgl, screendump does not
qmp() {
  python3 -I - "$D/qmp.sock" "$@" <<'PY'
import json, socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); f = s.makefile("rw")
f.readline()
def call(cmd, **args):
    f.write(json.dumps({"execute": cmd, "arguments": args}) + "\n"); f.flush()
    while "return" not in (r := json.loads(f.readline())):
        if "error" in r: sys.exit(r["error"]["desc"])
call("qmp_capabilities")
for k in sys.argv[2:]:
    call("send-key", keys=[{"type": "qcode", "data": k}]); time.sleep(0.15)
PY
}
# the login screen (sddm on X: its display), then the test user's password and the first login's desktop
for ((i = 0; i < 180; i++)); do g true 2>/dev/null && break; sleep 5; done
g true || { echo "✕ installed system did not reach the guest agent; check boot journal and TPM unlock"; exit 1; }
for ((i = 0; i < 40; i++)); do g "pgrep -x sddm-greeter-qt6 || pgrep -f sddm-greeter" >/dev/null 2>&1 && break; sleep 5; done
sleep 10
g "pgrep -a sddm; pgrep -a Xorg" >"$D/greeter.txt" 2>&1 || echo "✕ no login screen"
qmp a n g e l minus t e s t ret
AS_TESTER='runuser -u tester -- env XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1'
for t in 30 60 90 120 150; do
  sleep 30
  g "$AS_TESTER grim -" >"$D/login-$(printf %03d "$t").png" 2>/dev/null && echo "login $t s: picture" ||
    { rm -f "$D/login-$(printf %03d "$t").png"; echo "login $t s: no picture"; }
done
g "journalctl -b --no-pager -o short-monotonic" >"$D/boot-journal.txt" 2>/dev/null || true
g "runuser -u tester -- journalctl --user -b --no-pager" >"$D/user-journal.txt" 2>/dev/null || true
g "free -m; systemctl --failed --no-pager; pgrep -a quickshell; pgrep -a niri" >"$D/state.txt" 2>/dev/null || true
g "systemctl poweroff" >/dev/null 2>&1 || true
sleep 5
stop
echo "$D"
