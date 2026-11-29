# labwc

labwc is a stacking Wayland compositor based on wlroots and the Openbox
configuration specification.

## Package profile

| Field | Value |
| --- | --- |
| Upstream version | `0.20.3` |
| Package revision | `3` |
| Target | `x86_64-musl` |
| CPU baseline | Intel Skylake (Core i3-6100U) |
| Build system | Meson |
| wlroots ABI | `0.20` |

The recipe builds a native Wayland compositor and explicitly sets
`-Dxwayland=disabled`; it does not depend on or install Xwayland. The optional
systemd session target, icons, SVG rendering, translations and labnag are
disabled. Manual-page generation remains enabled.

The C compiler targets the reference Skylake CPU with `-O2 -march=skylake
-mtune=skylake -fno-plt`. The binary is restricted to `x86_64-musl`.

## Runtime

Start labwc from a Wayland session environment with a working user D-Bus
session and `XDG_RUNTIME_DIR`. Noctalia can provide the desktop shell on top
of labwc; it is not a compositor.

See the upstream [build instructions](https://github.com/labwc/labwc#build-and-installation)
and [documentation](https://labwc.github.io/).
