# HP Pavilion x360 T0Y58PA: Wayland and PipeWire profile

This profile uses the supplied `lshw.txt` inventory for the HP Pavilion x360
Convertible T0Y58PA#ACJ. It describes the repository's intended target; it is
not a claim that the packages have already been tested on the physical laptop.

## Hardware identified

| Component | Detected device | Software implication |
| --- | --- | --- |
| CPU | Intel Core i3-6100U, 2.30 GHz (Skylake) | Build target is `x86_64-musl` with Skylake compiler tuning |
| Memory | 4 GiB DDR3-1600 | Keep browser process and cache use modest |
| Graphics | Intel HD Graphics 520 (Skylake GT2) | Kernel `i915` DRM driver and Mesa userspace |
| Wi-Fi | Intel Wireless 3165 | Kernel `iwlwifi` / `iwlmvm` modules and firmware |
| Ethernet | Realtek RTL810xE | Kernel `r8169` module |
| Card reader | Realtek RTS522A | Realtek PCI/MMC kernel support |
| Audio | Sunrise Point-LP HD Audio | Kernel HDA/ALSA path; PipeWire handles userspace routing |
| Touch | ELAN touchscreen and stylus | HID multitouch and ELAN kernel support |
| Pointer | Synaptics PS/2 touchpad | PS/2 Synaptics driver |
| Platform | HP WMI, Intel virtual buttons and lid switch | HP/platform input and sensor support |

The supplied hardware report identifies the SATA AHCI controller but does not include the disk model or filesystem. You have confirmed that this system has a mechanical HDD and an ext4 root partition, so this profile applies HDD-specific I/O scheduling and ext4 settings.

## Package selection

- **linux7.3** contains the device-specific kernel configuration and checks
  that the i915, Intel Wi-Fi, Realtek Ethernet/card-reader, HDA audio, USB,
  touchscreen and touchpad drivers remain enabled.
- **labwc** is the Wayland compositor. Its template explicitly disables
  Xwayland and does not install an Xwayland server dependency.
- **noctalia** is the desktop shell on top of labwc. It has native Wayland
  dependencies and uses PipeWire/WirePlumber for media features.
- **tofi** is the Wayland application launcher; **wlsunset** is a Wayland
  colour-temperature utility; **brightnessctl** controls kernel-exposed
  backlight devices.
- **librewolf** launches with the GTK Wayland backend forced. Its audio client
  uses PipeWire's PulseAudio-protocol service, not the PulseAudio daemon.
- **velotype** disables GPUI's X11 features and validates that the resolved
  Rust dependency graph contains no X11 platform libraries.
- **aria2** is a command-line downloader and has no graphical display or audio
  backend. Its binary is still tuned for the target Skylake CPU.

The recipes are limited to `x86_64-musl`. Any binary using
`-march=skylake` requires a Skylake-compatible or newer Intel CPU; it is not
a generic x86_64 build.

## HDD and ext4 tuning

The kernel package installs a udev rule that selects the built-in BFQ scheduler only for rotational SATA `sd*` disks. BFQ favors desktop responsiveness during background I/O rather than absolute peak throughput. Verify it after boot:

```sh
cat /sys/block/sda/queue/rotational
cat /sys/block/sda/queue/scheduler
```

Use the actual whole-disk name if it is not `sda`. The first command should report `1` for rotational media; the scheduler list should show `[bfq]`. The rule does not select BFQ for SSDs.

For the ext4 root entry in `/etc/fstab`, append `lazytime` to its existing mount options; preserve the UUID, filesystem type and dump/pass fields. This reduces inode timestamp writes. Following an unclean power loss, on-disk timestamps can lag in-memory timestamps by up to 24 hours. Keep ext4's ordered data mode and write barriers enabled. Do not use `nobarrier`, `data=writeback` or a long `commit=` interval just for benchmark scores.

The aria2 profile in `examples/aria2/hp-pavilion-hdd-ext4.conf` uses ext4 `falloc`, modest parallelism and a 32 MiB shared cache to reduce allocation stalls and competing disk seeks. Copy it to `~/.config/aria2/aria2.conf` or merge its settings into the existing configuration.

## 4 GiB memory tuning with zram

The custom kernel enables the LZ4 zram module. Install Void's `zramen` package, apply the included service configuration and enable it:

```sh
sudo xbps-install -S zramen
sudo cp examples/hp-pavilion/zramen.conf /etc/sv/zramen/conf
sudo ln -s /etc/sv/zramen /var/service/
```

This creates a zram swap device with a 2 GiB virtual-size cap, using LZ4 to keep compression overhead low on the dual-core CPU. zram allocates physical memory on demand; the full 2 GiB is not reserved at boot. If a disk swap area already exists, keep it as the lower-priority fallback; zramen sets zram priority to 32767.

Only after confirming zram is active, install the matching VM tuning:

```sh
sudo install -Dm644 examples/hp-pavilion/99-vm-tuning.conf \
  /etc/sysctl.d/99-hp-pavilion-vm.conf
sudo sysctl -p /etc/sysctl.d/99-hp-pavilion-vm.conf
```

For persistence with Void's runit init, add `sysctl --system` to the existing `/etc/rc.local` (do not overwrite other commands). Verify after reboot with `swapon --show`, `zramctl` and `sysctl vm.swappiness vm.page-cluster`. The swappiness value of 180 is specifically for the fast zram tier; do not apply it without active zram.

## Wayland session startup

Copy `examples/labwc/autostart` to `~/.config/labwc/autostart` and make it executable. Use it only if PipeWire and Noctalia are not already started by another session autostart mechanism. Start labwc with a user D-Bus session and a valid `XDG_RUNTIME_DIR`.

## PipeWire session setup

Install the `pipewire` package. Void's package also installs a PipeWire
session manager (WirePlumber). For the PulseAudio-compatible endpoint used by
LibreWolf and other client applications, add the standard PipeWire and
WirePlumber configuration snippets to the user configuration directory:

```sh
mkdir -p "$HOME/.config/pipewire/pipewire.conf.d"
ln -s /usr/share/examples/wireplumber/10-wireplumber.conf \
  "$HOME/.config/pipewire/pipewire.conf.d/10-wireplumber.conf"
ln -s /usr/share/examples/pipewire/20-pipewire-pulse.conf \
  "$HOME/.config/pipewire/pipewire.conf.d/20-pipewire-pulse.conf"
```

Start PipeWire as the logged-in user from the Wayland session. PipeWire needs
a user D-Bus session and `XDG_RUNTIME_DIR`; start labwc under a session
manager that supplies them, or use `dbus-run-session` where appropriate.

Do not run the PulseAudio sound-server daemon alongside PipeWire. LibreWolf's
`pulseaudio` build option is the client protocol support only;
`pipewire-pulse` provides the server endpoint. This is the compatibility
interface recommended by the [Void Linux PipeWire guide](https://docs.voidlinux.org/config/media/pipewire.html).

The laptop's HDA controller is exposed through the kernel's ALSA driver.
PipeWire's ALSA SPA plugin handles the hardware device. The optional
`alsa-pipewire` package is only needed for applications that themselves use
the ALSA client API and should be routed through PipeWire.

## Installation and verification

Install the packages required by the intended session, adding the optional
utilities as needed:

```sh
sudo xbps-install -S linux7.3 linux7.3-headers linux-firmware \
  linux-firmware-intel labwc noctalia tofi librewolf brightnessctl \
  wlsunset aria2 velotype pipewire zramen
```

Keep a known-working kernel installed until the new kernel has booted and
graphics, Wi-Fi, Ethernet, audio, touch input, suspend/resume and storage have
been checked. The custom kernel recipe is intended only for the hardware
profile above.

For the standard Wayland and PipeWire service setup, see the
[Void Linux Wayland guide](https://docs.voidlinux.org/config/graphical-session/wayland.html)
and [PipeWire guide](https://docs.voidlinux.org/config/media/pipewire.html).
