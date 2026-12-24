# XboxBridge FocusRemote

Stable **4.1** home-screen navigation tweak for a jailbroken **iPad 3,1 on iOS 8.4.1**, using an Xbox wireless controller.

This repository keeps the version that was confirmed to boot and run normally on the target device.

## Status

- Tested device: iPad 3,1
- Tested OS: iOS 8.4.1
- Injection target: `com.apple.springboard` only
- Included package: `FocusRemote` 4.1

This release focuses on **home-screen navigation**. It does **not** include `FocusTouch`, global UIKit injection, or semantic IPC.

⚠️ Do **not** install 5.0 or later: 5.0 injected `com.apple.UIKit` globally and caused a boot loop on iOS 8.4.1. 4.1 is the last confirmed bootable version.

## Features / Controls

Home screen:
- D-pad or left stick: move icon focus (including Dock)
- A: open selected app / activate
- X: return to home screen (also exits app mode immediately)
- Move focus to the rightmost column and press Right → next page (leftmost + Left → previous page)
- B: Home button (`home pressed`)
- Y: Spotlight (`spotlight opened`)
- View: close folder (`folder closed`)
- Menu: lock (`lock pressed`)

In-app (virtual cursor + IOHID synthetic touch; **known limitation on iOS 8.4.1 iPad 3**: Settings and some native apps do not respond to these synthetic touches):
- A: tap at cursor
- B: back swipe
- LB: touch down/up toggle
- RB: swipe up

## Install

See [docs/INSTALL.md](docs/INSTALL.md). Also see [v4.1-original/README.md](v4.1-original/README.md) for Chinese notes.

## Package

Download from [Releases / v4.1](https://github.com/eicoky1988/XboxBridge-FocusRemote/releases/tag/v4.1):

```text
com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```
(identical mirror: `com.xboxbridge.focusremote_4.1-original-1_iphoneos-arm.deb`)

Base64 source used by the release workflow: `dist/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb.b64`

SHA-256:

```text
626b1d5f06b7574f0fe71ae21959c63b1d1cde893f265b7e79ec768562caf616
```

## Build

```sh
./build.sh
```
Or on macOS: `cd v4.1-original/source && sh build_mac.command`.

Note: `src/FocusRemote.mm` and `v4.1-original/source/FocusRemote.mm` are later working copies, not an exact 4.1 source snapshot; the 4.1 binary is authoritative.

## Rollback

If the device cannot boot normally after installation:

1. Boot into MobileSubstrate Safe Mode.
2. Remove:

```text
/Library/MobileSubstrate/DynamicLibraries/FocusRemote.dylib
/Library/MobileSubstrate/DynamicLibraries/FocusRemote.plist
```

3. Force-restart once.

## License

MIT
