# Patches

Consumer-side notes for `Everywhere` (iOS). Build mechanics, upstream
tag matrix, `gomobile bind` flags, and per-core wiring quirks now live
upstream at
[ztyawc/EverywhereCore](https://github.com/ztyawc/EverywhereCore) —
see its README and `Scripts/build.sh` if you need to touch the Go side.

## Exact custom EverywhereCore version

`Scripts/wire_project.rb` pins the SwiftPM dependency to the exact
custom release selected for the TrollStore build:

```ruby
EVERYWHERE_CORE_VERSION = ENV.fetch('EVERYWHERE_CORE_VERSION', '2026.07.21-zty.1')
EVERYWHERE_CORE_REQ = { 'kind' => 'exactVersion', 'version' => EVERYWHERE_CORE_VERSION }
```

The workflow strips the leading `v` from its `core_tag` input and passes
the result through `EVERYWHERE_CORE_VERSION`. Exact resolution prevents
a future upstream release from silently replacing the custom Mihomo.
Tracking `branch main` is not viable because the development
`Package.swift` references an on-disk XCFramework; only tagged releases
contain the downloadable binary target.

## SwiftPM packages

`Scripts/wire_project.rb` registers four remote packages on the project:

| Package                                                    | Targets   | Pin                          |
| ---------------------------------------------------------- | --------- | ---------------------------- |
| `ztyawc/EverywhereCore`                                   | app + NE  | `exact 2026.07.21-zty.1`     |
| `simonbs/Runestone`                                        | app       | `upToNextMajor 0.5.0`        |
| `simonbs/TreeSitterLanguages` (JSON + YAML products)       | app       | `upToNextMajor 0.1.10`       |
| `Argsment/YAML`                                            | app       | `branch main`                |

Runestone is iOS-only — it powers the Tree-sitter editor that
ConfigEditor uses. The macOS sibling uses an `NSTextView`-backed editor
instead and pulls no Runestone-style dependencies.

## Wiring requirements `Scripts/wire_project.rb` enforces

These are not patches — they are settings that the Xcode project needs
on both targets for the framework to load and the Go runtime to find
its DNS resolver. The wire script is idempotent, so running it after
an Xcode UI edit reasserts them.

- `IPHONEOS_DEPLOYMENT_TARGET = 15.0` — the app's lower bound. Upstream
  `EverywhereCore`'s `Package.swift` requires `.iOS(.v15)`, so this is
  the floor.
- `libresolv.tbd` linked into both `Everywhere` and `EverywhereNE` —
  the Go runtime's DNS resolver path on darwin pulls `res_*` symbols
  from `libresolv`.
- No manual `Embed Frameworks` entry for the SwiftPM product. Xcode
  auto-embeds binary targets that appear in the Frameworks build phase.
  Adding the product to a Copy Files phase by `productRef` double-
  resolves and fails with `No such file or directory` on the bare
  product name.
- `ThirdParty/zashboard` registered as a folder reference (blue folder,
  `lastKnownFileType = folder`) on the app target's Resources phase —
  zashboard's `index.html` references its bundled assets via relative
  paths (`./assets/index-*.js`), which only works if Xcode preserves
  the directory layout on copy. The checked-in static bundle is
  Zashboard v3.15.0's official `dist-cdn-fonts.zip`; its source asset
  checksum is recorded in `ThirdParty/zashboard/VERSION`.

## NEPacketTunnelProvider on iOS

The Network Extension is shipped as an `.appex` bundled in
`Everywhere.app/PlugIns/`. The provider is loaded by the system's
`nesessionmanager`, talks to the app over the App Group container
`group.com.ztyawc.Everywhere`, and owns the `utun` device. The
extension links against the same `EverywhereCore` SwiftPM product as
the app and resolves the framework at runtime from the host app's
`Frameworks/` directory — only the app target embeds, not the extension.

### Mihomo uses the mixed TUN stack

Mihomo is normalized to `tun.stack: mixed` on iOS. In the pinned
`metacubex/sing-tun v0.4.21`, the pure gVisor stack fixes both TCP
send and receive buffers at 20 KiB. That creates a bandwidth-delay
product ceiling for every TCP flow (for example, roughly 1 MiB/s at
20 ms RTT). The mixed stack keeps UDP on gVisor but sends TCP through
the Darwin system stack, avoiding that per-flow ceiling while retaining
the direct `utun` file-descriptor path.

This choice is Mihomo-only. sing-box remains on gVisor because its
system stack requires Network Extension integration that Everywhere's
minimal platform bridge does not expose.
