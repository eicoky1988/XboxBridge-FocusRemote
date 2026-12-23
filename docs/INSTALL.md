# Installation guide

This guide installs the stable **4.1** release on a jailbroken iPad 3 running iOS 8.4.1.

## Requirements

- iPad 3,1
- iOS 8.4.1
- Jailbreak with MobileSubstrate / Cydia Substrate installed
- Filza File Manager or another `.deb` installer
- Xbox wireless controller paired over Bluetooth

## 1. Download the package

Download:

```text
dist/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```

SHA-256:

```text
b0c315eb9bbc68c249621a9cf5a1c05299b3ef62d3b5b07d516ecb8889b6a7a6
```

## 2. Copy the package to the iPad

You can use any of these methods:

- Filza’s built-in transfer
- AirDrop
- USB transfer
- `pymobiledevice3 afc push`

Example with `pymobiledevice3`:

```sh
pymobiledevice3 afc push dist/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb /Downloads/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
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

Use:

- D-pad or left stick to move
- A to open
- B for home
- X to return home
- Y for Spotlight
- LB / RB to page left / right
- View to close a folder
- Menu to lock

App-internal control is not part of this 4.1 package.

## Rollback

If the system cannot boot normally:

1. Force-restart while holding **Volume Up** to enter MobileSubstrate Safe Mode.
2. Open Filza.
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

The build outputs:

```text
build/FocusRemote.dylib
dist/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
```
