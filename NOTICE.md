# Notice, attribution & license

Armoury Crate for Mac is an independent, unofficial project. It is not affiliated with,
endorsed by, or supported by ASUS. "Armoury Crate", "ROG" and related marks belong to
ASUSTeK Computer Inc.; they are used here only to describe the look-and-feel inspiration
and the hardware it interoperates with.

## License

This project is released under **GPL-3.0-or-later**. The full text is in
[`LICENSE`](LICENSE); you may also obtain it at
<https://www.gnu.org/licenses/gpl-3.0.html>.

## Protocol references

No source code from the official Armoury Crate application is included in this
repository. The HID report layouts and protocol sequences were implemented after
studying these public projects and packets observed from the hardware:

- [G-Helper](https://github.com/seerge/g-helper) (GPL-3.0) — keyboard Aura packet
  conventions (`color_mode`, speed/brightness fields), HFX chunked wave sequence,
  Delta S ear-cup I2C bridge sequence, Harpe mouse ambient lighting and battery queries.
- [OpenRGB](https://openrgb.org/) (GPL-2.0-or-later) — ASUS Aura USB controller
  packet layout and the FALCHION per-LED key-matrix addresses.
- [RogControl-macos](https://github.com/pengubow/RogControl-macos) — asusd N-KEY
  keyboard Aura packet (`0x5D 0xB3 / 0xB5 / 0xB4`).
- [asusctl](https://github.com/OpenGamingCollective/asusctl) — N-KEY Aura support
  notes (including per-key / 4-zone variants under the same USB PID `0x19B6`).
- [michaelkeiluweit/rog-g713pv-per-key-rgb](https://github.com/michaelkeiluweit/rog-g713pv-per-key-rgb) —
  independent confirmation of the `0B05:19B6` keyboard controller.

Only protocol layouts, bytes and timing conventions were reused; the Swift code in this
repository was written independently.

## Product images / reference screenshots

All ROG product photos, reference screenshots, logos and trademarks remain the property
of ASUSTeK Computer Inc. / their respective owners. They are included only to identify
the hardware this project interoperates with, for interface study, and for
non-commercial documentation. They are **not** licensed under GPL-3.0.

- The hero laptop image (`Resources/ROGLaptopOfficial.png`) is a cropped and
  background-removed version of a ROG 枪神 7 product photo from ZOL's gallery:
  <https://detail.zol.com.cn/1466/1465008/pic.shtml>.
- The peripheral tiles (`Resources/ROGIcon*.png`) are cropped and
  background-removed images from the official ROG product galleries for ROG DELTA S,
  ROG FALCHION, ROG FALCHION ACE HFX and ROG HARPE ACE AIM LAB EDITION.
- `docs/reference/` contains screenshots from the official ASUS Armoury Crate 6
  documentation / ROG article and the product images above. See the file list in
  [`docs/reference/README.md`](docs/reference/README.md).

## AniMe Matrix geometry

The FLARE II ANIMATE’s real 37-column × 12-row active mask (row r begins at column r×2; 312 active cells in row-major order) is taken from
<https://github.com/MikeOpitz99/PolyWollyWin> (`renderer.py`), an independent open-source controller for the keyboard.

## Official AniMe Vision animations

The seven AniMe Vision content-library animations bundled as
`Resources/ROGAnime_*.bin` were downloaded as GIFs from the public ASUS ROG
AniMe Vision Pixel Editor page
<https://rog.asus.com.cn/content/anime-vision-pixel-editor/> and converted frame by
frame to the FLARE II ANIMATE’s 312-LED staggered layout (19 × 24 cells).
The additional ROG Logo clips (`Resources/ROGAnime_ROGLogo.bin`, `Resources/ROGAnime_ROGLogoGlitch.bin`) were converted from the `normal/asus_2.gif` and `normal/asus_8.gif` stock Armoury Crate animations in
<https://github.com/AgonXhaferi/anime_matrix_animations>, which states that its files were taken from Armoury Crate's AniMe Matrix library and remain ASUS property.

The artwork and animation content remain the property of ASUSTeK Computer Inc.;
they are not licensed under GPL-3.0. The official page describes the content as
available for supported ROG devices.

## Data sources

All telemetry comes from public macOS / XNU / IOKit / AppleSMC interfaces:

- `host_processor_info`, `host_statistics64`, `sysctlbyname`, `getifaddrs`,
  `FileManager` file-system attributes
- `IOAccelerator` / `IOPCIDevice` IORegistry properties
- `IOPSCopyPowerSourcesInfo` and `AppleSmartBattery` registry properties
- `AppleSMC` via IOKit (read-only for temperatures and fans; fan writes only when the
  standard `F0Md` / `F0Tg` keys are exposed)
- `IOHIDManager` / `IOHIDDeviceSetReport` for ASUS vendor (`0x0B05`) devices.

Nothing is sent over the network. No kext is installed. No system file is modified.
