# rnicro Void packages

Custom XBPS source packages for Void Linux, targeting `x86_64-musl`.

## Packages

| Package | Description |
| --- | --- |
| [aria2](srcpkgs/aria2/) | Command-line download utility |
| [brightnessctl](srcpkgs/brightnessctl/) | Brightness and LED control |
| [labwc](srcpkgs/labwc/) | Wayland stacking compositor |
| [librewolf](srcpkgs/librewolf/) | Privacy-focused Firefox-based browser |
| [linux7.3](srcpkgs/linux7.3/) | Custom Linux kernel and headers |
| [noctalia](srcpkgs/noctalia/) | Wayland desktop shell |
| [tofi](srcpkgs/tofi/) | Wayland application launcher |
| [velotype](srcpkgs/velotype/) | Native Markdown editor |
| [wlsunset](srcpkgs/wlsunset/) | Wayland colour-temperature utility |

## Target

Packages using `-march=skylake` require an Intel Skylake-compatible or newer CPU. The custom `linux7.3` kernel configuration and system tuning target the HP Pavilion x360 T0Y58PA.

See the [device profile](docs/hp-pavilion-x360-t0y58pa.md) for hardware-specific details.
