# AMDRM

Play FairPlay DRM video (Netflix, etc.) in Safari and WebKit-based apps on a Hackintosh with an Intel iGPU and an AMD dGPU, without boot-args, kexts, or disabling SIP.

`amdrm.sh on` routes DRM to the AMD GPU while you watch; `amdrm.sh off` puts the system back exactly as it was.

## Who this is for

Hackintoshes where:

- the SMBIOS is an iMac / Mac mini model that has an iGPU (e.g. `iMac20,1`, `iMac19,1`), and
- the Intel iGPU is enabled alongside a supported AMD GPU (Polaris, Vega, Navi), and
- Netflix in Safari (or an app built on WebKit, such as Friendly Streaming) fails with an error like **S7706**.

If you can switch to `iMacPro1,1` / `MacPro7,1` or use WhateverGreen's `unfairgva`, those also work, but they change behaviour system-wide and permanently. AMDRM is for people who want the change only while they're watching.

## Usage

```sh
./amdrm.sh status   # show current state
./amdrm.sh on       # enable (asks for your password), then restart the streaming app
./amdrm.sh off      # disable and verify the system is back to stock
```

Optional: put it on your `PATH`, e.g. `ln -s "$PWD/amdrm.sh" ~/.local/bin/amdrm.sh`.

## What it does

`on` writes one root-owned file:

```
/Library/Managed Preferences/com.apple.AppleGVA.plist
    gvaForceAMDKE = YES
```

It creates the folder if it doesn't exist and remembers that it did. `off` deletes the file (and the folder, if AMDRM created it) and confirms no app can still see the setting. The file is tagged `_managedBy = amdrm`, and the script refuses to touch a file it didn't create.

## Why it works

1. **AppleGVA picks the DRM GPU from the board-id.** Its `Info.plist` has a per-board "System Support" table. iMac boards with an iGPU carry `forceOfflineRenderer = 1`, so DRM key exchange and decode go to the headless Intel iGPU. iMac Pro / Mac Pro boards don't, so they go to the AMD GPU.
2. **On a PC, Apple's Intel DRM path fails.** The Intel decoder logs `AVD error: Perf capability check failed: 0xe00002be`. AppleGVA can't hand FairPlay a DRM instance, so FairPlay can't build its key request (`ckb_createRequestData err -15842`, AVFoundation `-11800`), and Netflix reports S7706. Nothing is ever sent to Netflix.
3. **AppleGVA has an override, `gvaForceAMDKE`**, but the obvious ways to set it don't reach Safari. WebKit's GPU process, where FairPlay runs, is sandboxed. It is denied reads of both `~/Library/Preferences/com.apple.AppleGVA.plist` and `/Library/Preferences/com.apple.AppleGVA.plist`. That's why `defaults write com.apple.AppleGVA gvaForceAMDKE -bool YES` appears to do nothing.
4. **The sandbox does allow `/Library/Managed Preferences`** (`(allow file-read* (subpath "/Library/Managed Preferences"))` in `com.apple.WebKit.GPUProcess.sb`). With the setting there, the GPU process reports `plugin is ATI`, the key request succeeds, the license is accepted (`statuses: {usable: 2}`), and protected video decodes on the AMD GPU.

## Side effects while ON

- **Video decoding:** AppleGVA applies `force AMD` to every decode session that *starts* while the setting is on, in any app, not only DRM sessions. A real iMac Pro decodes everything on its AMD GPU, so this is a normal configuration, but it isn't strictly DRM-only.
- **Encoding is not touched.** Screen sharing, Sidecar, AirPlay and screen recording stay on Intel Quick Sync.
- **Sessions already running keep their GPU,** and turning it off affects only sessions started afterwards.

## Troubleshooting

- `defaults read com.apple.AppleGVA` ignores Managed Preferences, so it shows nothing even when AMDRM is on. Use `amdrm.sh status`, which reads the value the way apps do.
- To see what the DRM pipeline is doing, stream the logs while playing:
  `/usr/bin/log stream --style compact --predicate 'process == "com.apple.WebKit.GPU" OR process == "VTDecoderXPCService"'`
  Lines to look for: `plugin is` (`ATI` = AMD, `INTEL KBL, offline` = iGPU), `ckb_createRequestData … err`, `AVD error`, `deny(1)`. (In zsh, use `/usr/bin/log`; bare `log` is a shell builtin.)

## Tested on

| | |
|---|---|
| macOS | 15.8 Sequoia (24H241), SIP enabled |
| SMBIOS | iMac20,1 |
| GPUs | Intel UHD 630 (Comet Lake) + AMD Radeon RX Vega 64 |
| Kexts | Lilu 1.7.2, WhateverGreen 1.7.1, no DRM boot-args |
| Apps | Netflix in Friendly Streaming (WKWebView) |

Reports from other configurations are welcome.

## Credits

The analysis builds on [WhateverGreen](https://github.com/acidanthera/WhateverGreen)'s DRM documentation and its `unfairgva` / Shiki work by vit9696 and contributors. No WhateverGreen code is included.

## License

[MIT](LICENSE)
