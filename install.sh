#!/bin/bash
# bc250-7c installer. Usage: sudo ./install.sh [--check] [--test-seconds N] [--allow-core0]
#   --check         preflight only, change nothing
#   --allow-core0   opt in on boards with core 0 fused off (it becomes the boot core: see README)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
CHECK=0; SECS=600; C0=
while [ $# -gt 0 ]; do
  case $1 in --check) CHECK=1;; --allow-core0) C0=--allow-core0;; --test-seconds) shift; SECS=${1:?};; *) echo "unknown arg $1"; exit 2;; esac; shift
done
UP_UNLOCK_URL=https://raw.githubusercontent.com/rw-r-r-0644/bc250-core-unlock/569785a36bd19008f8d83eb91c0b3ee80596c430/bc250-unlock-cores.py
UP_UNLOCK_SHA=b52bdcc14012c9dd222ebc71b4df11c3e976824a129f01f026bcc38c5482ccc5
UP_ONLINE_URL=https://raw.githubusercontent.com/evilpotato/bc250-partial-core-unlock/7fdb11991a50da3aef1350a53df2bde576f60858/sbin/bc250-cpu-online
UP_ONLINE_SHA=df8ec6d28d85384feb07037abdb5d69bb49439a7fe4fe40d5ec567199a191222
LIB=/usr/local/lib/bc250-7c
H="python3 -I $HERE/bin/bc250-7c"
[ -f /etc/bc250-7c.allow-core0 ] && C0=--allow-core0     # re-install of an opted-in board

if [ -t 1 ]; then C=$'\033[36m'; Y=$'\033[33m'; D=$'\033[2m'; R=$'\033[0m'; else C=; Y=; D=; R=; fi
HELP="${D}Need help?
     @l33tguy   https://x.com/l33tguy
     Discord    https://rarewojak.com/discord${R}"

# fused-off cores of THIS board (cleared bits of the factory mask); default 3 7 until detected
EXTRAS="3 7"
if [ "$(id -u)" = 0 ] && command -v python3 >/dev/null; then
  d=$(python3 -I "$HERE/bin/bc250-7c" extras --allow-core0 2>/dev/null); [ -n "$d" ] && EXTRAS=$d   # banner only
fi
row() { local o="" i; for i in "$@"; do case " $EXTRAS " in *" $i "*) o+="[ $i?  ]";; *) o+="[core$i]";; esac; done; printf '%s' "$o"; }
banner() {
cat <<ART
${C}
   ____   ____ ____  ____   ___        _____ ____
  | __ ) / ___|___ \| ___| / _ \      |___  / ___|
  |  _ \| |     __) |___ \| | | |_____   / / |
  | |_) | |___ / __/ ___) | |_| |_____| / /| |___
  |____/ \____|_____|____/ \___/       /_/  \____|
${R}${Y}     .:: more CPU cores. tested. automatic. ::.${R}
${D}   +--------------------------------------------+
   |  $(row 0 1 2 3)  CCX0        |
   |  $(row 4 5 6 7)  CCX1        |
   +--------------------------------------------+${R}
   ${HELP}
ART
}
banner

if [ -t 1 ]; then Gn=$'\033[32m'; Rd=$'\033[31m'; Yl=$'\033[33m'; Bd=$'\033[1m'; else Gn=; Rd=; Yl=; Bd=; fi
ok()   { echo "  ${Gn}[ OK ]${R} $*"; }
info() { echo "  ${D}[ .. ]${R} $*"; }
warn() { echo "  ${Yl}[WARN]${R} $*" >&2; }
die()  { echo "  ${Rd}[FAIL]${R} $*" >&2; echo >&2; echo "$HELP" >&2; exit 1; }
STEP=0; TOTAL=5
step() { STEP=$((STEP+1)); echo; echo "${Bd}[$STEP/$TOTAL] $*${R}"; }
fetch() { # url sha dest
  curl -fsSL "$1" -o "$3.tmp" || die "download failed: $1"
  [ "$(sha256sum "$3.tmp" | cut -d' ' -f1)" = "$2" ] || { rm -f "$3.tmp"; die "checksum mismatch for $1 (file changed upstream; refusing to install it)"; }
  mv "$3.tmp" "$3"
}

(( CHECK )) || [ "$(id -u)" = 0 ] || die "Please run with sudo:  sudo ./install.sh"

# ---------------------------------------------------------------- 1. preflight
step "Checking your board"
[ "$(id -u)" = 0 ] || warn "not root: skipping the core-mask check"
grep -qm1 'AMD BC-250' /proc/cpuinfo && ok "AMD BC-250 detected" || die "This is not an AMD BC-250."
command -v systemctl >/dev/null && ok "systemd found" || die "systemd is required."
command -v python3 >/dev/null && ok "python3 found" || die "python3 is required."
command -v curl >/dev/null && ok "curl found" || die "curl is required."
STATE=$($H statedir 2>/dev/null); STATE=${STATE:-/var/lib/bc250-7c}
if SN=$($H stressbin 2>/dev/null); then ok "stress-ng found (used to test the CPU cores)"
else die "stress-ng is required for the core test. To get it: ${SN:-install the stress-ng package}. Then run this again."; fi
if [ -L /usr/local ] || [ -d /usr/local ]; then
  touch /usr/local/.bc250-7c-w 2>/dev/null && rm -f /usr/local/.bc250-7c-w || { [ "$(id -u)" = 0 ] && die "/usr/local is read-only here, so the tool can't be installed."; }
fi
for u in cyan-skillfish-governor-smu.service bc250-smu-oc.service; do
  systemctl is-active --quiet "$u" && info "$u is running: fine, the unlock runs before it at boot and never at the same time."
done
BL=none
if BLNAME=$($H bootopt name 2>/dev/null); then BL=auto; ok "Bootloader: $BLNAME (set up automatically)"
else info "Bootloader not recognized (Limine, GRUB, rpm-ostree): you will need to add 'maxcpus=1' to the kernel options yourself."; fi
MASK=unknown
if [ "$(id -u)" = 0 ]; then
  out=$($H detect $C0 2>&1) || die "$(echo "$out" | sed 's/\x1b\[[0-9;]*m//g; s/^ *\[[^]]*\] *//')"
  echo "$out"
  EX=$($H extras $C0 2>/dev/null); [ -n "$EX" ] && EXTRAS=$EX
  MASK=$($H status 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | sed -n 's/^ *Core mask now *\(0x[0-9A-F]*\).*/\1/p')
fi
(( CHECK )) && { echo; ok "Preflight passed. Nothing was changed (--check)."; exit 0; }

# ---------------------------------------------------------------- consent
echo
echo "  ${Bd}Read this first${R}"
cat <<TXT
  This switches on the CPU cores that were disabled at the factory
  (on your board: CPU core(s) $EXTRAS). Many of them are defective.

    * Each core is tested first, and only cores that pass are kept.
    * A bad core can freeze the machine. The fix is always the same:
      power off at the PSU for 60 s, boot, and run the test again.
    * The change is NOT permanent: a cold boot always returns to stock.
    * Back up anything important before you continue.
TXT
[ "$EXTRAS" = "3 7" ] || echo "  Note: your fused-off CPU cores ($EXTRAS) differ from the common 3 and 7; the upstream unlock script's own 0x77 check is bypassed (-f) once you agree."
echo
read -r -p '  Type "I understand" to continue: ' a; [ "$a" = "I understand" ] || die "Cancelled. Nothing was changed."
if [ -n "$C0" ] && [ ! -f /etc/bc250-7c.allow-core0 ]; then
  echo
  echo "  ${Bd}Core 0 is fused off on this board${R}"
  cat <<TXT
  After the unlock the firmware always starts on core 0, so your fused-off core 0
  becomes the boot core. Unlike the other cores it can't be switched off:

    * If it is dead, the board hangs before Linux and comes back on stock by
      itself (or after a PSU power-off). The tool sees that and stops.
    * If it is flaky, it runs your whole system until its test catches it.
      Worst case: a crash or a damaged file during those first boots.
    * It is tested FIRST. If it fails, the unlock is switched off for good.
    * Back up anything important before you continue.
TXT
  read -r -p '  Type "core 0" to accept this risk: ' a; [ "$a" = "core 0" ] || die "Cancelled. Nothing was changed."
  echo "accepted $(date -Is)" > /etc/bc250-7c.allow-core0
fi

# ---------------------------------------------------------------- 2. kernel option
step "Kernel safety option (maxcpus=1)"
NEEDREBOOT=0
if grep -qw 'maxcpus=1' /proc/cmdline; then ok "already set"
else
  case $BL in
    auto)
      [ -e /run/ostree-booted ] && info "rpm-ostree makes a new deployment for this: it can take a minute."
      out=$($H bootopt add 2>&1); rc=$?
      [ $rc = 0 ] || die "$out
         Fix that before rebooting, or the unlock will refuse (sudo bc250-7c status explains it)."
      ok "$out"; NEEDREBOOT=1 ;;
    *) die "Add 'maxcpus=1' to your kernel command line (grubby / rpm-ostree kargs / grub config), reboot, then run this again." ;;
  esac
fi

# ---------------------------------------------------------------- 3. download
step "Downloading and verifying the unlock tools"
install -d "$LIB" "$STATE/test" /usr/local/sbin
fetch "$UP_UNLOCK_URL" "$UP_UNLOCK_SHA" "$LIB/bc250-unlock-cores.py"; ok "unlock script  (rw-r-r-0644/bc250-core-unlock, checksum verified)"
fetch "$UP_ONLINE_URL" "$UP_ONLINE_SHA" /usr/local/sbin/bc250-cpu-online; ok "CPU onliner   (evilpotato/bc250-partial-core-unlock, checksum verified)"
chmod 0755 /usr/local/sbin/bc250-cpu-online; chmod 0644 "$LIB/bc250-unlock-cores.py"

# ---------------------------------------------------------------- 4. install
step "Installing"
install -m 0755 "$HERE/bin/bc250-7c" "$LIB/bc250-7c"; ln -sf "$LIB/bc250-7c" /usr/local/sbin/bc250-7c
python3 -I "$LIB/bc250-7c" record >/dev/null || die "could not save the factory core mask"; ok "factory core mask saved"
PK=$($H parkall $C0)          # every thread of the extra cores, except APIC 0 (the boot CPU)
[ -f /etc/bc250-cpu-online.conf ] && cp -n /etc/bc250-cpu-online.conf /etc/bc250-cpu-online.conf.bak.bc250-7c
TESTED=1; for c in $EXTRAS; do [ -f "$STATE/test/core$c.result" ] || TESTED=0; done
if [ "$TESTED" = 1 ] && grep -q '^PARKED_APICS=' /etc/bc250-cpu-online.conf 2>/dev/null; then
  ok "update: your test results and core settings are kept"
else
  echo "PARKED_APICS=\"$PK\"" > /etc/bc250-cpu-online.conf; ok "test mode: extra CPU cores parked until they pass"
fi
install -m 0644 "$HERE/systemd/bc250-7c-unlock.service" /etc/systemd/system/
install -m 0644 "$HERE/systemd/bc250-cpu-online.service" /etc/systemd/system/
if [ "$STATE" != /var/lib/bc250-7c ]; then   # SteamOS: state lives on /home, so wait for it at boot
  for u in bc250-7c-unlock bc250-cpu-online; do
    install -d "/etc/systemd/system/$u.service.d"
    printf '[Unit]\nRequiresMountsFor=%s\n' "$STATE" > "/etc/systemd/system/$u.service.d/20-state.conf"
  done
fi
if [ -d /etc/atomic-update.conf.d ]; then     # SteamOS: keep our /etc files across OS updates
  cat > /etc/atomic-update.conf.d/bc250-7c.conf <<KEEP
/etc/bc250-cpu-online.conf
/etc/bc250-7c.disable
/etc/bc250-7c.allow-core0
/etc/systemd/system/bc250-7c-unlock.service
/etc/systemd/system/bc250-cpu-online.service
/etc/systemd/system/bc250-7c-unlock.service.d/**
/etc/systemd/system/bc250-cpu-online.service.d/**
/etc/systemd/system/sysinit.target.wants/bc250-7c-unlock.service
/etc/systemd/system/sysinit.target.wants/bc250-cpu-online.service
KEEP
  ok "kept across SteamOS updates (/etc/atomic-update.conf.d/bc250-7c.conf)"
fi
systemctl daemon-reload
systemctl enable bc250-7c-unlock.service bc250-cpu-online.service >/dev/null 2>&1 && ok "boot services enabled"
echo "$SECS" > "$STATE/test-seconds"
command -v restorecon >/dev/null && restorecon -RF "$LIB" /usr/local/sbin/bc250-cpu-online /usr/local/sbin/bc250-7c \
  /etc/systemd/system/bc250-7c-unlock.service /etc/systemd/system/bc250-cpu-online.service "$STATE" 2>/dev/null   # SELinux (Bazzite/Fedora)

# ---------------------------------------------------------------- 5. what next
step "Done. Here is what happens next"
cat <<TXT

  ${Bd}1. Reboot${R}$([ "$NEEDREBOOT" = 1 ] && echo " (needed: the kernel option was just added)")
$(if [ -f /etc/default/limine ]; then echo "     In the Limine menu, boot the top linux-cachyos-bc250 entry (not a snapshot)."
  else echo "     In the boot menu, boot the default (top) entry."; fi)
     On a cold boot you will see TWO boots in a row. That is the unlock,
     it is normal and takes about 30 seconds extra.

  ${Bd}2. Test the CPU cores${R}   sudo bc250-7c autotest $SECS
     Close Steam and games first. If the machine freezes: power off at the
     PSU for 60 s, boot, and run the same command again. A freeze means the
     core is bad, and it is recorded as such.

  ${Bd}3. Apply the results${R}   sudo bc250-7c finalize    then reboot

  Check progress any time:   sudo bc250-7c status
  A factory core misbehaving too?   sudo bc250-7c autotest --all   (tests those as well)
TXT
echo; echo "$HELP"; echo
if [ -t 0 ] && [ -t 1 ]; then
  read -r -p "  Reboot now? [Y/n] " a
  case "${a:-Y}" in [Yy]*) echo "  Syncing and rebooting..."; sync; systemctl reboot ;; *) echo "  OK. Reboot when you are ready:  sudo reboot" ;; esac
fi
