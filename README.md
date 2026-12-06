Configuration files for programs I use frequently (mostly Emacs).

I use KDE Plasma alongside niri.

# niri environment

- Shell: zsh
- Terminal emulator: foot
- Text editor: Emacs
- Status bar: waybar
- Notification daemon: mako
- App launcher: fuzzel
- Browser: Firefox & qutebrowser
- Output manager: kanshi
- Key remapping daemon: keyd

![niri setup](niri.png)

# Manual fixes and setup notes (niri + Plasma on Fedora, ThinkPad T14)

Things that are not captured by the dotfiles themselves and had to be
worked out by hand.

## niri

### Keybinds on a Swedish layout

niri matches the unshifted keysym, so binds must use the key as it is
at base level.

- `Mod+Shift+Slash` never matches (`/` is Shift+7 on `se`). Use
  `Mod+Shift+7` for `show-hotkey-overlay`.
- `[` and `]` are AltGr+8 / AltGr+9, so `BracketLeft` / `BracketRight`
  binds don't fire.  Use keys that need no AltGr (e.g. `Mod+Comma`,
  `Mod+Period`, `Mod+Shift+Comma`).

### Stable output names

Connector names (DP-3 / DP-4) flip between boots. Use the `"Make Model
Serial"` string from `niri msg outputs` instead in niri output blocks
and kanshi profiles.

## Autostart entries (niri vs Plasma)

Override system entries by copying them from `/etc/xdg/autostart/` to
`~/.config/autostart/` with the **same filename**, then edit the copy:

|App                                  |Override                                                           |
|-------------------------------------|-------------------------------------------------------------------|
|`org.kde.xwaylandvideobridge.desktop`|`NotShowIn=niri;` (its window stays visible and unclosable in niri)|
|`blueman.desktop`                    |`NotShowIn=` the session(s) where the tray applet isn't wanted     |
|`nm-applet.desktop`                  |single line `NotShowIn=KDE;GNOME;niri;` (adjust to taste)          |
|`solaar.desktop`                     |`Hidden=true`                                                      |

Run `systemctl --user daemon-reload`, then log out and in. Autostart
is only evaluated at session start.

## Waybar

Docking is handled by kanshi, which starts the right Waybar config per
profile to ensure the status bar only shows up on one monitor:
- `~/.config/waybar/base.jsonc`: all modules, no `output`.
- `~/.config/waybar/config`: `include` base, `"output": "eDP-1"`
  (laptop only).
- `~/.config/waybar/config-docked`: `include` base, `"output":
  "!eDP-1"` (external only, laptop screen stays on).
- `~/.config/kanshi/config` profiles `docked` / `mobile`, each
  `exec`-ing `~/.config/kanshi/waybar.sh <config>`.

## Icon theme (black tray icons)

- Some tray apps (pasystray: `audio-volume-medium`) request
  non-symbolic icons, which CSS can't recolor.  The icon theme must be
  `breeze-dark`: `gsettings set org.gnome.desktop.interface icon-theme
  breeze-dark`
- Plasma's GTK sync (`gtkconfig` kded module) rewrites
  `~/.config/gtk-3.0/settings.ini` and gsettings.  Set Breeze Dark in
  System Settings (colours and icons) as well so it doesn't revert.

## xdg-desktop-portal / file dialogs

- Pin the backend in `~/.config/xdg-desktop-portal/niri-portals.conf`
  (file name = lowercase `XDG_CURRENT_DESKTOP`; it replaces niri's
  shipped one rather than merging):

```ini
[preferred]
default=gnome;gtk
org.freedesktop.impl.portal.FileChooser=kde
org.freedesktop.impl.portal.Settings=gnome
```

- The KDE backend is a Qt app, so it was light in niri until it got
  Plasma's Qt variable: `systemctl --user edit
  plasma-xdg-desktop-portal-kde`

```ini
[Service]
Environment=QT_QPA_PLATFORMTHEME=kde
```

Restart with `systemctl --user restart plasma-xdg-desktop-portal-kde
xdg-desktop-portal`.
