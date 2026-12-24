# Installation guide

This guide installs the stable **4.1** release on a jailbroken iPad 3 running iOS 8.4.1.

## Requirements

### System / jailbreak
- **Device**: iPad 3 (`iPad3,1`, armv7). Other devices untested.
- **OS**: iOS 8.4.1. Other iOS versions untested.
- **Jailbreak**: untethered (pangu / TaiG / etason) with **Cydia Substrate / MobileSubstrate** (installed by Cydia by default).
- **VoiceOver**: NOT required. Do not enable VoiceOver.

### Controller
- Xbox wireless controller with **Bluetooth HID**, **Vendor ID `0x045E`** (Xbox One S / Series Bluetooth).
- Pair in **Settings → Bluetooth** on the iPad.
- Other VIDs / non-Bluetooth controllers will not be matched.

### Auxiliary software on iPad
| App | Why | Needed |
|-----|-----|--------|
| **Filza** (or iFile) | Install `.deb`, remove files during rollback | Yes |
| **Cydia** | Uninstall package; Substrate Safe Mode | Recommended |
| **OpenSSH** | Optional SSH rescue (`root` / `alpine` by default) | Optional |
| **Apple File Conduit 2 (afc2)** | Optional full-disk AFC access from Mac for rescue | Optional |

### Auxiliary software on Mac (optional)
- `pymobiledevice3` (`pip install --user --break-system-packages pymobiledevice3`) or `libimobiledevice` (`brew install libimobiledevice`, `ifuse`) for USB file transfer / rescue.
- macOS + Xcode command line tools for building from source only.

## 1. Download the package

Download from [Releases / v4.1](https://github.com/eicoky1988/XboxBridge-FocusRemote/releases/tag/v4.1):

```text
com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```
(identical mirror in the release: `com.xboxbridge.focusremote_4.1-original-1_iphoneos-arm.deb`)

SHA-256:

```text
626b1d5f06b7574f0fe71ae21959c63b1d1cde893f265b7e79ec768562caf616
```

## 2. Copy the package to the iPad

You can use any of these methods:

- Filza’s built-in transfer
- AirDrop
- USB transfer
- `pymobiledevice3 afc push`

Example with `pymobiledevice3`:

```sh
pymobiledevice3 afc push com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb /Downloads/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```

## 3. Install the package

On the iPad:

1. Open Filza.
2. Go to:

```text
/Downloads
```

3. Tap:

```text
com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```

4. Choose **Install**.
5. Let Filza finish.

## 4. Reboot

Force-restart once:

```text
Power + Home for 10 seconds
```

Wait for the iPad to return to the lock screen or home screen.

## 5. Wait for the startup grace period

The tweak deliberately ignores controller input for about **60 seconds** after boot.

Wait at least 60 seconds before testing.

## 6. Pair the controller

1. Turn on the Xbox controller.
2. Put it into pairing mode.
3. Connect it in iOS Bluetooth settings.

## 7. Test on the home screen

Home screen:

- D-pad or left stick to move icon focus (including Dock)
- A to open the selected app
- X returns to the home screen
- Move focus to the rightmost column and press Right for next page (leftmost + Left for previous page)
- B acts as Home button
- Y opens Spotlight
- View closes a folder
- Menu locks the screen

App-internal control (virtual cursor + IOHID synthetic touch) is present in 4.1, but Settings and some native apps on iOS 8.4.1 iPad 3 do not respond to synthetic touches. App-mode keys: A tap, B back swipe, LB touch toggle, RB swipe up.

## Rollback

If the system cannot boot normally:

1. Force-restart: hold **Power + Home** until the Apple logo appears, then release.
2. **Immediately press and hold Volume Up** the moment the white Apple logo appears; keep holding until the lock screen (1–2 min). This boots with MobileSubstrate disabled (Safe Mode).
3. Open Filza.
3. Delete:

```text
/Library/MobileSubstrate/DynamicLibraries/FocusRemote.dylib
/Library/MobileSubstrate/DynamicLibraries/FocusRemote.plist
```

4. Force-restart once.

## Build from source

Run:

```sh
./build.sh
```

Requirements:

- macOS
- Xcode command line tools
- iPhoneOS SDK

The build outputs `build/FocusRemote.dylib` and the packaged `.deb`.
`dist/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb.b64` is the base64-encoded release artifact used by the GitHub Actions workflow.
