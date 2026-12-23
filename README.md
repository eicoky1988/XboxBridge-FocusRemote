# XboxBridge FocusRemote

Stable **4.1** home-screen navigation tweak for a jailbroken **iPad 3,1 on iOS 8.4.1**, using an Xbox wireless controller.

This repository keeps the version that was confirmed to boot and run normally on the target device.

## Status

- Tested device: iPad 3,1
- Tested OS: iOS 8.4.1
- Injection target: `com.apple.springboard` only
- Included package: `FocusRemote` 4.1

This release focuses on **home-screen navigation**. It does **not** include `FocusTouch`, global UIKit injection, or synthetic system touch.

## Features

- D-pad and left-stick navigation on the home screen
- A opens the selected app
- B acts like the home button
- X returns to the home screen
- Y opens Spotlight
- LB / RB page left / right
- View closes a folder
- Menu locks the screen

## Install

See [docs/INSTALL.md](docs/INSTALL.md).

## Package

Prebuilt package:

```text
dist/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```

SHA-256:

```text
b0c315eb9bbc68c249621a9cf5a1c05299b3ef62d3b5b07d516ecb8889b6a7a6
```

## Build

```sh
./build.sh
```

The script compiles `src/FocusRemote.mm` for `armv7` and packages `deb/` into a Debian package.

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
