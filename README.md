<h1 align="center">Nothing Buds</h1>

<p align="center">
  ANC, battery and playback controls for Nothing and CMF earbuds, in your Omarchy bar.
</p>

<p align="center">
  <a href="https://plugins.omarchy.org/plugin.html?id=io.github.saiaungminkhant.nothing-buds"><img src="https://img.shields.io/badge/Omarchy-plugin-9ece6a" alt="Omarchy plugin"></a>
  <img src="https://img.shields.io/github/manifest-json/v/SaiAungMinKhant/omarchy-nothing-buds?label=version" alt="Version">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/SaiAungMinKhant/omarchy-nothing-buds" alt="MIT license"></a>
</p>

<p align="center">
  <img src="preview.png" alt="The panel on a dark and a light Omarchy theme" width="720">
</p>

## Features

- **Noise control:** off, transparency, and ANC at low, mid, high or adaptive.
- **Battery:** each bud and the case, or the one battery of over-ear models.
- **Sound:** ultra bass, spatial audio, low lag mode and audio codec.
- **Device icons:** the bar and panel show the model you have paired.
- **Several pairs:** pick which one the panel controls.
- **Find my buds:** asks first, because the tone is loud.

The panel follows your theme and shows only what your model supports. It is
developed on CMF Buds 2 and also works with the models in
[this table](#rfcomm-channel). Others may work too.

## Install

```sh
omarchy plugin add https://github.com/SaiAungMinKhant/omarchy-nothing-buds.git --enable
```

Then open the panel and click **Set up now**. Nothing is installed before that
click, and nothing runs as root. Setup adds:

- the `earbuds` command in `~/.local/bin`
- `earctl.service`, a systemd user service that keeps the connection open
- your earbuds' address in `~/.config/earbuds`, if only one pair is paired
- [earctl](https://github.com/DaanHessen/earctl), which talks to the buds. If
  you don't have it, click **Install earctl** and confirm in the terminal

### Requirements

| | |
|---|---|
| Always | `bluez-utils`, `jq`, `perl` |
| To build earctl | Git, Rust (Cargo), a C toolchain, `pkgconf`, and the D-Bus and OpenSSL headers |
| To build earctl on OpenSSL 4, as on Arch | `openssl-3` and `binutils` |

An earctl you installed yourself is used as it is and never rebuilt. If it is
older than the pinned commit, some controls stay hidden until you update it.

## Uninstall

Run both, in this order:

```sh
~/.config/omarchy/plugins/io.github.saiaungminkhant.nothing-buds/setup/uninstall.sh
omarchy plugin remove io.github.saiaungminkhant.nothing-buds
```

It removes only what setup installed and leaves files you edited. Add
`--keep-earctl` to the first command to keep earctl.

## Configuration

With several pairs, the panel follows the connected one until you pick another.
From a terminal:

```sh
earbuds list                      # every pair, and which one is picked
earbuds select AA:BB:CC:DD:EE:FF
earbuds select none               # follow the connected pair again
```

To fix the widget to one pair, add the address to its entry in
`~/.config/omarchy/shell.json`. `channel` is optional:

```json
{ "id": "io.github.saiaungminkhant.nothing-buds", "address": "AA:BB:CC:DD:EE:FF", "channel": 16 }
```

### RFCOMM channel

Models listen on different channels. If your buds stay silent, the panel finds
the right one and remembers it. You can also run `earbuds discover-channel`.

| Model | Channel | Confirmed by |
|---|---|---|
| CMF Buds 2 (B179) | 16 | me |
| Nothing Ear (3) (B173) | 15 | [@kasemeyer](https://github.com/SaiAungMinKhant/omarchy-nothing-buds/issues/2) |
| Nothing Ear (a) (B162) | 15 | [@coryblische](https://github.com/SaiAungMinKhant/omarchy-nothing-buds/pull/11) |
| Nothing Headphone (1) (B170) | 15 | [@kasemeyer](https://github.com/SaiAungMinKhant/omarchy-nothing-buds/pull/8) |

Is your model missing? Please open an issue with its name and channel.

## Limits

- There is no equalizer or gesture editor yet.
- Only one program can talk to the buds at a time. Before you use BudsLink or
  ear-web, run `systemctl --user stop earctl.service`.

## Security

- earctl is built from one pinned commit with its locked dependencies.
- Setup never overwrites a file it can't prove is its own, unless you pass
  `--replace-existing`.
- Programs run by absolute path, with time and output limits.
- Addresses, channels and settings are checked before use.

`bash setup/test.sh` tests this without root or network access.

## Contributors

<a href="https://github.com/SaiAungMinKhant"><img src="https://github.com/SaiAungMinKhant.png?size=100" width="50" height="50" alt="@SaiAungMinKhant" title="@SaiAungMinKhant: maintainer"></a>
<a href="https://github.com/kasemeyer"><img src="https://github.com/kasemeyer.png?size=100" width="50" height="50" alt="@kasemeyer" title="@kasemeyer: Ear (3) and Headphone (1) support, codec selector"></a>
<a href="https://github.com/johannSo"><img src="https://github.com/johannSo.png?size=100" width="50" height="50" alt="@johannSo" title="@johannSo: Qt 6.12 and OpenSSL 4 support"></a>
<a href="https://github.com/coryblische"><img src="https://github.com/coryblische.png?size=100" width="50" height="50" alt="@coryblische" title="@coryblische: switching between paired buds"></a>
<a href="https://github.com/zeeshan-origin"><img src="https://github.com/zeeshan-origin.png?size=100" width="50" height="50" alt="@zeeshan-origin" title="@zeeshan-origin: asking before ringing the buds"></a>
<a href="https://github.com/Carloj005"><img src="https://github.com/Carloj005.png?size=100" width="50" height="50" alt="@Carloj005" title="@Carloj005: device icons"></a>

[earctl](https://github.com/DaanHessen/earctl) by
[@DaanHessen](https://github.com/DaanHessen) does the talking to the buds.

## License

[MIT](LICENSE). The Ear (3) and Headphone (1) drawings are by
[@Carloj005](https://github.com/SaiAungMinKhant/omarchy-nothing-buds/pull/12).
`ConfirmCard.qml` is adapted from the Omarchy shell, also
[MIT](licenses/omarchy-LICENSE). earctl is a separate program under AGPL-3.0.

Not affiliated with Nothing Technology Limited. "Nothing", "CMF" and the product
names are their trademarks, used here only to say what this controls.
