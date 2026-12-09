#!/bin/bash
# BC250-safe-core-unlock: uninstaller.   Usage: sudo ./uninstall.sh [-y]
#   -y   don't ask for confirmation
# The core unlock is volatile, so after removal a cold boot is plain stock (6 cores) again.
set -u
YES=0; [ "${1:-}" = "-y" ] && YES=1
if [ -t 1 ]; then Gn=$'\033[32m'; Rd=$'\033[31m'; Yl=$'\033[33m'; Bd=$'\033[1m'; D=$'\033[2m'; R=$'\033[0m'; else Gn=; Rd=; Yl=; Bd=; D=; R=; fi
ok()   { echo "  ${Gn}[ OK ]${R} $*"; }
info() { echo "  ${D}[ .. ]${R} $*"; }
warn() { echo "  ${Yl}[WARN]${R} $*"; }
die()  { echo "  ${Rd}[FAIL]${R} $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "Please run with sudo:  sudo ./uninstall.sh"

echo
echo "  ${Bd}BC250-safe-core-unlock : uninstall${R}"
echo "  This removes the boot services, the helper and its saved test results."
echo "  Your system goes back to stock: 6 CPU cores after the next cold boot."
echo
if (( ! YES )); then
  read -r -p "  Remove it now? [Y/n] " a
  case "${a:-Y}" in [Yy]*) ;; *) die "Cancelled. Nothing was changed." ;; esac
fi

# --- services and files
systemctl disable --now bc250-7c-unlock.service bc250-cpu-online.service >/dev/null 2>&1
rm -f /etc/systemd/system/bc250-7c-unlock.service /etc/systemd/system/bc250-cpu-online.service \
      /etc/systemd/system/bc250-cpu-online.service.d/10-7c.conf
rmdir /etc/systemd/system/bc250-cpu-online.service.d 2>/dev/null
systemctl daemon-reload
ok "boot services removed"
rm -rf /usr/local/lib/bc250-7c /var/lib/bc250-7c
rm -f /usr/local/sbin/bc250-7c /usr/local/sbin/bc250-cpu-online /etc/bc250-7c.disable
ok "helper, state and test results removed"
# restore the config we backed up at install time, if any
if [ -f /etc/bc250-cpu-online.conf.bak.bc250-7c ]; then
  mv -f /etc/bc250-cpu-online.conf.bak.bc250-7c /etc/bc250-cpu-online.conf; ok "restored your previous /etc/bc250-cpu-online.conf"
else
  rm -f /etc/bc250-cpu-online.conf
fi

# --- kernel option maxcpus=1 (the part people forget)
REMOVED_KOPT=0
if [ -f /etc/default/limine ] && grep -q 'maxcpus=1' /etc/default/limine; then
  tagged=0; { [ -f /var/lib/bc250-7c.limine-added ] || grep -q 'added by bc250-7c' /etc/default/limine; } && tagged=1
  go=1
  if (( ! tagged && ! YES )); then
    echo
    warn "'maxcpus=1' is in /etc/default/limine but was not added by this tool."
    read -r -p "  Remove it? Without the CPU-onliner service it leaves you on 1 CPU. [Y/n] " a
    case "${a:-Y}" in [Yy]*) ;; *) go=0 ;; esac
  fi
  if (( go )); then
    cp -n /etc/default/limine /etc/default/limine.bak.bc250-7c-uninstall
    sed -i -E '/^KERNEL_CMDLINE\[default\]\+=" maxcpus=1"/d' /etc/default/limine
    if grep -q 'maxcpus=1' /etc/default/limine; then
      warn "a 'maxcpus=1' entry is still in /etc/default/limine (custom format): remove it by hand"
    else
      limine-update >/dev/null 2>&1 && ok "removed maxcpus=1 from Limine and regenerated the boot entries" || warn "limine-update failed: run it by hand"
      REMOVED_KOPT=1
    fi
  fi
  rm -f /var/lib/bc250-7c.limine-added
fi

echo
ok "Uninstalled."
if grep -qw 'maxcpus=1' /proc/cmdline && (( ! REMOVED_KOPT )); then
  echo
  warn "${Bd}'maxcpus=1' is still on your kernel command line.${R}"
  echo "       Remove it from your bootloader config (grubby / rpm-ostree kargs / grub / limine),"
  echo "       otherwise the next boot will run on ONE CPU only."
fi
echo
info "Power off at the PSU for 60 s (cold boot) to return to the stock 6 cores, or just reboot."
