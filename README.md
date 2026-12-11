<div align="center">

<img src="assets/core-unlock.png" alt="BC250-safe-core-unlock testing a CPU core and showing the status dashboard" width="720">

# BC250-safe-core-unlock

### Safely test and enable the extra CPU cores on the AMD BC-250

**Tests each core. Keeps only the good ones. Re-applies itself on every boot.**

[![License: MIT](https://img.shields.io/badge/license-MIT-brightgreen.svg)](LICENSE)
[![Board](https://img.shields.io/badge/board-AMD%20BC--250-red.svg)](#requirements)
[![CPU](https://img.shields.io/badge/CPU-Zen%202%20%C2%B7%206%E2%86%928%20cores-blue.svg)](#what-is-this)
[![Linux](https://img.shields.io/badge/OS-Linux%20%C2%B7%20systemd-yellow.svg)](#requirements)
[![Tested](https://img.shields.io/badge/tested-BIOS%20P3.00%20%C2%B7%20CachyOS-success.svg)](#tested-on)

[What is this?](#what-is-this) ·
[Install](#install) ·
[Daily use](#daily-use) ·
[Troubleshooting](#troubleshooting) ·
[Remove](#remove-it) ·
[How it works](#how-it-works-technical)

</div>

---

## What is this?

The AMD BC-250 has **8 Zen 2 CPU cores on the chip, but only 6 are switched on** from the factory.
The other 2 were disabled, probably because many of them are faulty. (This is about the *CPU* cores.
The GPU cores are a separate thing and are not touched.)

Switching all 8 on blindly is a gamble: if one of those 2 cores is bad, the machine freezes or
shows a blank screen, and you are left to work out which core is the problem.

**This tool does the careful part for you:**

1. It **tests each of the 2 extra cores on its own**, with a real stress test.
2. It **keeps only the cores that pass** and leaves a bad one switched off. **YES, you can enable just one core.**
3. It **re-applies the unlock automatically on every cold boot**, because the unlock does not survive a full power-off.

Result on my board: **7 working cores / 14 threads** instead of 6 / 12.
It ran a 7-minute full-load stress test with 0 errors, and long gaming sessions at about 75 °C.

> [!WARNING]
> These cores were disabled for a reason. A bad core can freeze the machine instantly (the fix is always a
> power-off at the PSU, see [Troubleshooting](#troubleshooting)), and in theory could corrupt data.
> The unlock is **not permanent**: a cold boot always returns the board to stock. Back up anything important first.
> You use this at your own risk.

## How is this different?

The hard research was done by others: the SMU unlock by
[rw-r-r-0644](https://github.com/rw-r-r-0644/bc250-core-unlock) and the partial-unlock method, with a manual core-test
tool, by [evilpotato](https://github.com/evilpotato/bc250-partial-core-unlock). Doing it by hand means several
manual steps: find out which core is bad, edit kernel options and config, wire up boot services, and repeat after
every cold boot.

**This project wraps that into one guided, automatic, fail-safe flow:** a checked installer, a
test that can survive freezes, results that turn directly into the right configuration, and an unlock that
re-applies itself on every cold boot, with a clear dashboard that always tells you what to do next.

## What you get

- **Live test panel** with a progress bar, per-thread load, temperature and hardware-error counter.
- **Plain-English status** that always ends with the exact next command to run.
- **Resumable test**: if a bad core freezes the machine, just power-cycle and run the test again. The tool remembers and marks that core bad.
- **Fail-safe boot unit**: runs only when it is safe and never loops. If the unlock reboot hangs it retries at most 3 times, then stops. If the board hangs in its firmware with all cores on (something no tool can park around), it recognizes that and stops after the first try.
- **Works with other factory layouts**: it reads which cores are fused off on *your* board instead of assuming.
- **Clean uninstall** that puts everything back.

## Requirements

| You need | Notes |
|---|---|
| An **AMD BC-250** board | the installer checks and refuses on anything else |
| **Linux with systemd** | developed on CachyOS. Bazzite and SteamOS supported since v1.2 (see [Bazzite and SteamOS](#bazzite-and-steamos)) |
| **Root access** (`sudo`) | the unlock writes to the chip, so it must be root |
| `git`, `curl`, `python3`, `stress-ng` | install commands below |
| A way to cut power at the **PSU** | you may need it if a bad core freezes the machine |
| A supported bootloader | the kernel option is set up automatically on **Limine** (CachyOS), **rpm-ostree** (Bazzite, Fedora Atomic), **GRUB** (SteamOS, Arch, Debian/Ubuntu) and **grubby** (Fedora). Others: see [other bootloaders](#other-bootloaders) |

Install the tools you may be missing:

```bash
# Arch / CachyOS
sudo pacman -S --needed git curl python stress-ng

# Debian / Ubuntu
sudo apt install git curl python3 stress-ng

# Fedora
sudo dnf install git curl python3 stress-ng

# Bazzite (git, curl and python3 are already there; run brew as your normal user, not sudo)
brew install stress-ng

# SteamOS: install Homebrew first (https://brew.sh), as the deck user, then
brew install stress-ng
```

### Bazzite and SteamOS

Both have a read-only system, so the installer works around it:

| | Bazzite (Fedora Atomic) | SteamOS |
|---|---|---|
| Kernel option `maxcpus=1` | `rpm-ostree kargs` (makes a new deployment, takes a minute) | added to `/etc/default/grub`, then `update-grub` |
| `stress-ng` | Homebrew (preinstalled) | Homebrew |
| Helper and scripts | `/usr/local` (writable on both) | `/usr/local` |
| Test results | `/var/lib/bc250-7c` | `/home/.steamos/offload/var/lib/bc250-7c` (SteamOS updates replace `/var`) |
| Survives OS updates | yes | services and settings are on SteamOS's keep list (`/etc/atomic-update.conf.d/bc250-7c.conf`) |

On SteamOS, set a password for `sudo` first (`passwd` in Desktop Mode). If a SteamOS update drops `maxcpus=1`, the
unlock just refuses and you get the stock 6 cores. `sudo bc250-7c status` explains it and offers to add it again.

**Not yet tested on real hardware.** Both are handled in code and tested with mocks only. Reports are welcome.

## Install

Everything below is copy and paste. The whole thing takes about 20 minutes, most of it the core tests.

> [!TIP]
> Run these over **SSH** or at the console. Close **Steam and games** before testing, because they load the other cores and confuse the result.

### Step 1: Download and run the installer

```bash
git clone https://github.com/L33TDUDE/BC250-safe-core-unlock.git
cd BC250-safe-core-unlock
sudo ./install.sh --check      # optional: checks your board, changes nothing
sudo ./install.sh              # the real install, type "I understand" when asked
```

The installer shows what it found, adds one safe kernel option (`maxcpus=1`), downloads two small upstream
scripts and **verifies their checksums**, installs the boot services, and offers to reboot.

### Step 2: Reboot (you will see TWO boots, that is normal)

Answer **Y** to "Reboot now?", or run `sudo reboot`.

On a cold boot the board starts, switches the cores on, and **reboots by itself once**. That is the unlock
taking effect, and it adds about 30 seconds. After that you are at your normal desktop or login.

Check that you are in test mode:

```bash
sudo bc250-7c status
```

You should see the core mask `0xFF` and your extra cores listed as `NOT TESTED`.

### Step 3: Test the extra cores

```bash
sudo bc250-7c autotest 300
```

Each extra core is switched on alone and stress-tested for 300 seconds (5 minutes) with the live panel.
Use `600` for a more thorough test. The default is 600.

**If the machine freezes or goes black, that is the result: that core is bad.**
Power off at the PSU for 60 seconds, boot, and run the **same command again**. The tool notices, marks that core
bad, and carries on with the next one.

Then, in the same run, comes the **combination test** (v1.4): every core that passed runs **together**, under full
load, for the same time. Some boards pass every solo test but lock up with all 8 cores on (combined load: power,
clocks). If that happens, it tries again with **one extra core switched off** (core 7 first, then core 3) and keeps
the first set that holds, so such a board gets 7 cores instead of 6. A freeze here is handled the same way: PSU off
60 s, boot, rerun `autotest`, and it moves on to the next set.

### Step 4: Apply the results

```bash
sudo bc250-7c finalize
```

This keeps every core that passed (and the set that passed the combination test) switched on and everything else
switched off. Answer **Y** to reboot.

### Step 5: Check it worked

```bash
sudo bc250-7c status
nproc
```

On a board with one good extra core you should see **14 threads**. With two good cores, **16**.
If both extra cores are bad, the tool says so and you stay on the stock 6 cores (12 threads), with nothing lost.

That is it. From now on it unlocks again on every cold boot, by itself.

## Daily use

| Command | What it does |
|---|---|
| `sudo bc250-7c status` | Dashboard: what is on, what is tested, and **the next step** |
| `sudo bc250-7c autotest [seconds]` | Test the extra cores one at a time (default 600 s each) |
| `sudo bc250-7c autotest --all` | Also test the 6 factory cores, so a bad one can be switched off too ([details](#bonus-test-the-factory-cores-too-v11)) |
| `sudo bc250-7c finalize` | Apply the test results, then reboot |
| `sudo bc250-7c retest [core]` | Forget results and test again (all cores, or one: `retest 3`; `retest --all` includes the stock cores) |
| `sudo bc250-7c reset` | Clear a stuck unlock attempt so the next boot tries again |
| `sudo bc250-7c park 7` | Keep a core switched off by hand, then apply (undo: `retest 7`) |
| `sudo bc250-7c detect` | Show your board's factory layout and which cores are fused off |
| `sudo bc250-7c bootopt check` | Is `maxcpus=1` set for the next boot? (`bootopt add` / `bootopt remove` change it) |
| `sudo bc250-7c help` | Short help (`--version` shows the version) |

**Switch it off temporarily** (no uninstall needed):

```bash
sudo touch /etc/bc250-7c.disable     # then cold-boot: stock 6 cores
sudo rm /etc/bc250-7c.disable        # turn it back on
```

Or add `bc250.7c=off` to the kernel command line for a single boot.

### Bonus: test the factory cores too (v1.1)

Say one of your **factory** cores is the faulty one. The BIOS can only give you 6 cores or all 8, so you can't
keep the two extra cores and drop just that one. This tool can: unlock everything, then keep the bad core
switched off, for **7 cores / 14 threads**.

```bash
sudo bc250-7c autotest --all     # sets up test mode (parks the untested cores) and offers a reboot
# ...after the reboot...
sudo bc250-7c autotest --all     # tests each core, one at a time
sudo bc250-7c finalize           # switch off whatever failed, then reboot
```

- Cores **don't have to come in pairs**. Any single core can be off; only both threads of a core go together.
- **A factory-enabled core 0 can't be tested or switched off.** It is the boot CPU. If it is faulty, this method can't help. (A *fused-off* core 0 is a different case: see below.)
- While testing, the untested cores are switched off, so the machine feels slow until you finish.
- A bad stock core can only be parked **after the unlock**. If both extra cores fail, the unlock stays off and a
  bad stock core keeps running, exactly as it does on any stock board.
- Results you already have are kept, so cores 3 and 7 are not tested again.
- A freeze during a test is handled the same way as for the extra cores: PSU off for 60 s, boot, rerun `autotest`.

### Boards with core 0 fused off (v1.3, opt-in)

Most boards read `0x77` (cores 3 and 7 fused off). Some read a mask with **bit 0 clear**, for example `0x7E` (cores 0
and 7). The installer refuses these by default and says so:

```
Factory mask 0x7E has core 0 fused off. ...
```

Why it is different: after the unlock the firmware always starts on **core 0**. On these boards that is the fused-off,
untested core, and it becomes the boot core. The boot core runs everything and **can't be switched off**, so it
can't be parked while it waits for its test like the other extra cores.

If you accept that, opt in:

```bash
sudo ./install.sh --allow-core0      # asks you to type "core 0" after the usual warning
```

What happens then:

| Core 0 turns out to be | Result |
|---|---|
| **Dead** | the board hangs before Linux and comes back on stock (by itself or after a PSU power-off). The tool sees the firmware hang in the log and stops after one try (v1.2.1). |
| **Good** | it passes its test, then the other extra core is tested as usual: 7 or 8 cores. |
| **Flaky** | it runs your whole system until `autotest` catches it. **Worst case: a crash or a damaged file during those first boots.** Back up first. |

- `autotest` tests **core 0 first**, together with its second thread (cpu1, which is parked until then).
- If core 0 **fails or freezes** its test, the next boot does **not** unlock again, and `finalize` switches the unlock
  off for good: all or nothing, because core 0 can't be parked. You are back on your stock cores.
- Only core 0's second thread (cpu1) ever appears in `PARKED_APICS`; cpu0 is never parked.
- Not yet tested on a real core-0 board. Reports welcome.

## Troubleshooting

<details>
<summary><b>Every core passed, but with all of them on it locks up at boot or soon after</b></summary>

Each core passing on its own doesn't prove they all hold up **together**: with all 8 on, the board pulls a lot more
current, and a CPU overclock or undervolt that is fine at 6 cores can fail at 8. Since v1.4, `autotest` checks
exactly that with the **combination test** and falls back to 7 cores by itself.

Already finalized on an older version? Update and run it:

```bash
cd BC250-safe-core-unlock && git pull && sudo ./install.sh
sudo bc250-7c autotest      # switches the tested cores off at boot, reboots, then runs the combination test
sudo bc250-7c finalize
```

Or pick the core yourself: `sudo bc250-7c park 7` (or `park 3`). If no 7-core set is stable either, try stock CPU
clocks and voltage before giving up: that is usually the cause.
</details>

<details>
<summary><b>The machine froze or went black during the test</b></summary>

That is the expected result for a bad core. Power off at the **PSU** for at least 60 seconds (the unlock only
resets after a full power loss), power on, and run `sudo bc250-7c autotest` again. The tool marks the core that froze as BAD.
</details>

<details>
<summary><b>It froze on the automatic reboot and came back with 6 cores</b></summary>

Fixed in v1.1.1. Older versions rebooted while the system was still loading drivers, which can hang some boards,
and then refused to try again ("previous attempt did not complete ... NOT retrying"). Update, then:

```bash
cd BC250-safe-core-unlock && git pull && sudo ./install.sh
sudo bc250-7c reset      # clears the stuck attempt and offers a reboot
```

v1.1.1 waits for the drivers to finish loading before the reboot, and retries up to 3 times if a reboot still hangs.
If `status` says the *unlocked* boot hung, check `journalctl -b -1` before running `reset`.
</details>

<details>
<summary><b>Status says "the firmware hangs with all cores on"</b></summary>

Since v1.2.1. The unlock wrote the mask and Linux shut down cleanly for the reboot, but the board never started
with all 8 cores on: it hung in the firmware (no boot menu, no Linux), then lost power or reset itself, which brings
back the factory mask. The tool reads this from the previous boot's log and stops instead of retrying.

**This can't be fixed with this method.** The known unlock can only switch on *both* fused-off cores at once (the
SMU message writes `0xFF`, nothing in between), and parking only works for cores Linux starts itself. A core that
breaks the firmware's own startup is beyond reach. Your board runs normally on its stock cores; nothing is damaged.

To try once more anyway (for example after a BIOS change): `sudo bc250-7c reset`, then reboot. If you would rather
remove the tool: `sudo ./uninstall.sh`.

How it decides: if the previous boot's log shows the shutdown got as far as unmounting the filesystems after the
unlock reboot, the hang came after Linux, in the firmware. If the log stops earlier, or there is no saved log, it is
treated as a Linux-side hang and retried as before (up to 3 tries).
</details>

<details>
<summary><b>It rebooted twice when I turned it on</b></summary>

Normal. After a cold boot the unlock has to be re-applied, and it only takes effect on the next reset, so the
board restarts once by itself (about 30 s). Warm reboots do not repeat it.
</details>

<details>
<summary><b>Status says "maxcpus=1 missing, unlock will refuse"</b></summary>

Run `sudo bc250-7c status`. Since v1.1.2 it tells you which of these it is, and offers to fix the first one:

- **The boot menu wasn't regenerated.** `/etc/default/limine` (or `/etc/default/grub`) is only a template. It runs
  `limine-update` (or `update-grub`) for you. Then reboot.
- **You booted a different entry.** Snapshot entries and other kernels don't get the option, and Limine can remember
  your last choice. Reboot and pick the top `linux-cachyos-bc250` entry. On Bazzite: pick the top deployment.
- **The option isn't set at all** (for example after a SteamOS update). Run `sudo bc250-7c bootopt add`, then reboot.

Check after booting: `grep -c maxcpus=1 /proc/cmdline` should print `1`.
</details>

<details>
<summary><b>I only see 1 CPU (<code>nproc</code> says 1)</b></summary>

The kernel option `maxcpus=1` is set but the boot service that switches the CPUs on is not running. Common
causes: you uninstalled the tool but left `maxcpus=1` in your bootloader, or the service is disabled.

```bash
systemctl status bc250-cpu-online.service
sudo systemctl enable --now bc250-cpu-online.service
```

Or remove `maxcpus=1` from your bootloader config to go back to normal.
</details>

<details>
<summary><b><code>autotest</code> says the cores are not unlocked yet</b></summary>

The core mask is still the stock one. Reboot (or cold boot) and wait for the automatic second boot, then run it again.
If it never unlocks, check `systemctl status bc250-7c-unlock` and `journalctl -b -t bc250-7c`.
</details>

<details>
<summary><b>The installer refuses with "core mask is already 0xFF"</b></summary>

The cores are already unlocked, so the tool cannot read the original factory layout. Power off at the PSU for 60 s,
boot, and run the installer again.
</details>

<details>
<summary><b>It says "Steam is running"</b></summary>

Close Steam and any games. They put load on other cores, which muddies the stress-test result.
</details>

<details>
<summary><b>My SSH session dropped during the test</b></summary>

Most likely the machine froze (a bad core). Power-cycle at the PSU and rerun `autotest`. If it was only your network,
run the test inside `tmux` or `screen` so it survives a disconnect.
</details>

<details>
<summary><b>Both extra cores are bad</b></summary>

Some chips have two faulty cores. The tool detects this, tells you, and leaves you on the stock 6 cores.
Nothing is lost. You can run `sudo ./uninstall.sh` to remove it.
</details>

### Other bootloaders

The installer sets up **Limine**, **rpm-ostree**, **grubby** and **GRUB** (`/etc/default/grub`) automatically.
You can also run it on its own: `sudo bc250-7c bootopt add | remove | check`.

On anything else (for example systemd-boot) add the kernel option `maxcpus=1` yourself, reboot, and run the
installer again. Only Limine has been tested on real hardware so far.

## Remove it

```bash
cd BC250-safe-core-unlock
sudo ./uninstall.sh
```

The uninstaller stops and removes the services, deletes the helper and its saved results, restores any config it
backed up, and removes the `maxcpus=1` option it added (Limine, GRUB, rpm-ostree, grubby). If a `maxcpus=1` it
didn't add is left, it tells you, because **leaving it behind would make the next boot run on 1 CPU**. Then cold boot (PSU off for
60 s) to return to the stock 6 cores.

<details>
<summary><b>Manual removal</b> (if you deleted the folder)</summary>

```bash
sudo systemctl disable --now bc250-7c-unlock.service bc250-cpu-online.service
sudo rm -f /etc/systemd/system/bc250-7c-unlock.service /etc/systemd/system/bc250-cpu-online.service
sudo rm -rf /usr/local/lib/bc250-7c /var/lib/bc250-7c
sudo rm -f /usr/local/sbin/bc250-7c /usr/local/sbin/bc250-cpu-online /etc/bc250-cpu-online.conf
sudo systemctl daemon-reload
# then remove "maxcpus=1" from your bootloader config:
#   Limine: /etc/default/limine, then sudo limine-update      GRUB: /etc/default/grub, then sudo update-grub
#   Bazzite: sudo rpm-ostree kargs --delete-if-present=maxcpus=1
```
</details>

> If you had already installed [evilpotato's bc250-partial-core-unlock](https://github.com/evilpotato/bc250-partial-core-unlock),
> this tool replaces its `bc250-cpu-online` service with its own copy of the same script.

---

## How it works (technical)

You do not need this section to use the tool. It is here for people who want to know what it does to their machine.

### The unlock

The chip keeps a **core presence mask** at SMN register `0x5A870`. Factory boards read `0x77`
(bits 3 and 7 clear = cores 3 and 7 fused off, one per CCX). Writing `0xFF` enables all 8 cores. The register is
not writable from the host, so the write goes through an SMU mailbox message (queue 3, message `0x98`).
It only takes effect after the **next reset**, which is why a cold boot needs a second boot. The setting is
volatile: removing power for about 60 s restores the factory mask.

Boards can ship with a different mask (for example `0xD7`, cores 3 and 5 off). This tool reads the factory mask
at install time, treats every cleared bit as an "extra core" to test, and remembers it, because the register
reads `0xFF` after an unlock.

### Core numbering

Under mask `0xFF` the physical core `N` has APIC IDs `2N` and `2N+1`, which are logical CPUs `2N` and `2N+1`
(core 3 = cpu6 + cpu7, core 7 = cpu14 + cpu15). The firmware always boots on core 0 (cpu0), so cpu0 is never
parked. The tool **verifies the APIC ID of every CPU as it comes up**
and aborts if the mapping is not what it expects.

### Boot flow

```text
cold boot (mask 0x77)
   │
   ▼
bc250-7c-unlock.service ── writes marker ─▶ writes mask 0xFF ─▶ verifies ─▶ syncs ─▶ warm reboot
                                                                                       │
warm boot (mask 0xFF, kernel runs maxcpus=1 = only cpu0 online) ◀────────────────────┘
   │
   ▼
bc250-cpu-online.service ── onlines every CPU except the parked (bad) cores ─▶ clears marker
```

`maxcpus=1` keeps the kernel from onlining a bad core by itself. The onliner then brings up each CPU one
at a time, in order, and checks each APIC ID.

### Safety model

| Guard | What it prevents |
|---|---|
| Acts only if the live mask equals the **recorded factory mask** | touching a mask it does not understand |
| Requires `maxcpus=1` and a parked-core config | a bad core being onlined at boot |
| **Attempt marker** written and synced *before* the write, cleared only after a successful `0xFF` boot | boot loops. If the reboot hung *before* the unlocked boot started, it retries (max 3 tries). If the unlocked boot itself started and never finished, or the previous boot's log shows Linux shut down cleanly and the firmware hung (v1.2.1), it stops until you run `sudo bc250-7c reset` |
| Waits for device setup (`udevadm settle`) before the unlock reboot | a reboot in the middle of driver loading, which can hang some boards |
| Verifies the mask after the write; if wrong, **no reboot** | rebooting on a failed write |
| Pinned **SHA-256** of the upstream unlock script, checked at install and every run | a changed or tampered script running as root |
| Refuses if the GPU governor / OC services are already running | two programs talking to the SMU mailbox at once |
| **Resumable test**: a `.testing` marker per core | a freeze mid-test being forgotten. Next run marks that core BAD |
| **Combination test** (v1.4): all good cores together, then 7-core fallbacks, with the tested cores off at boot until it passes | a board that passes every solo test but locks up with all cores on |
| Core-0 boards: opt-in only (`--allow-core0`), core 0 tested first, no unlock after it fails or freezes (v1.3) | running a bad boot core that can't be parked |
| Kill switches: `/etc/bc250-7c.disable` or `bc250.7c=off` | being locked into the feature |

### Files installed

| Path | Purpose |
|---|---|
| `/usr/local/lib/bc250-7c/bc250-7c` | the helper (status, test, finalize, boot unlock) |
| `/usr/local/lib/bc250-7c/bc250-unlock-cores.py` | upstream unlock script (checksum pinned) |
| `/usr/local/sbin/bc250-cpu-online` | upstream CPU onliner (checksum pinned) |
| `/etc/bc250-cpu-online.conf` | which CPUs stay parked (`PARKED_APICS`) |
| `/etc/bc250-7c.allow-core0` | only on core-0 boards that opted in with `--allow-core0` |
| `/etc/systemd/system/bc250-7c-unlock.service` | writes the mask once per cold boot |
| `/etc/systemd/system/bc250-cpu-online.service` | onlines the good CPUs, clears the marker |
| `/var/lib/bc250-7c/` | factory mask, test results, attempt marker (SteamOS: `/home/.steamos/offload/var/lib/bc250-7c/`) |
| `/etc/atomic-update.conf.d/bc250-7c.conf` | SteamOS only: keeps the files above in `/etc` across OS updates |

### Logs

```bash
journalctl -b -t bc250-7c -t bc250-cpu-online     # this boot
journalctl -b -1 -t bc250-7c                       # the previous boot (the one that unlocked)
```

## Tested on

| Item | Value |
|---|---|
| Board | AMD BC-250 (ASRock) |
| BIOS | AMI **P3.00** (stock) |
| Factory mask | `0x77` (cores 3 and 7 fused off) |
| OS / bootloader | CachyOS, Limine |
| Result | core 3 defective (machine-check errors and freezes), core 7 good: **14 threads**, stress-clean, ~75 °C under gaming |

The unlock is software only and should not depend on the BIOS version, but only the setup above has been tested.
Other factory masks and bootloaders are handled in code but have not been run on real hardware.
Reports are welcome: please [open an issue](../../issues) with the output of `sudo bc250-7c status`.

## Credits

This project stands on other people's work. Both scripts below are MIT licensed, are **not** copied into this
repo, and are downloaded at install time at a pinned commit with a verified checksum.

- **[rw-r-r-0644/bc250-core-unlock](https://github.com/rw-r-r-0644/bc250-core-unlock)**: the SMU core-mask unlock script.
- **[evilpotato/bc250-partial-core-unlock](https://github.com/evilpotato/bc250-partial-core-unlock)**: the partial-unlock method and the CPU onliner that keeps bad cores parked.

## Help and community

Questions, results, or something not working? Come say hi:

- **X:** [@l33tguy](https://x.com/l33tguy)
- **Discord:** https://rarewojak.com/discord
- **Bugs and ideas:** [GitHub Issues](../../issues)

## License

[MIT](LICENSE). Provided as is, with no warranty. You are responsible for your hardware.

<div align="center">

**If it gave you an extra core, drop a star. It helps other BC-250 owners find it.**

</div>
