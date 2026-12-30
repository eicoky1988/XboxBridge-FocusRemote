# Installing FocusRemote 4.1

This archive is for a jailbroken iPad3,1 (armv7) on iOS 8.4.1 with MobileSubstrate, Cydia and Filza. Other configurations are unverified. Use a compatible Xbox Bluetooth HID controller (Microsoft vendor ID 0x045E). VoiceOver is optional. The 6.0 core has the same library and filter. Reinstalling will not fix missed taps.

**Before installing**, back up your data and confirm you have a way to disable tweaks. Private APIs in SpringBoard can cause crashes or boot problems. Skip installation if recovery is unavailable. Remove conflicting experimental FocusRemote or FocusTouch packages in Cydia first.

1. Download [the original .deb](https://github.com/eicoky1988/XboxBridge-FocusRemote/releases/download/v4.1-archive.1/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb). On a Mac, run the following from the download directory.

   ```sh
   shasum -a 256 com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
   ```

   Stop unless the first column is `626b1d5f06b7574f0fe71ae21959c63b1d1cde893f265b7e79ec768562caf616`.

2. Use Filza file transfer or USB. For USB, create `/var/mobile/Media/Downloads` in Filza if missing. Connect only the target iPad, unlock it and trust your Mac. With pymobiledevice3 already set up, confirm the device appears in `pymobiledevice3 usbmux list`, then run

   ```sh
   pymobiledevice3 afc push com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb /Downloads/com.xboxbridge.focusremote_4.1-1_iphoneos-arm.deb
   ```

3. Keep the controller off. Open **/var/mobile/Media/Downloads** in Filza. Standard AFC paths are relative to /var/mobile/Media. Tap the package, check `com.xboxbridge.focusremote` version 4.1 and choose Install once. Stop on errors. Confirm the version under Installed in Cydia.
4. Reload SpringBoard once if prompted. No routine forced reboot is needed. Verify a responsive home screen. After a cold boot, allow at least 60 seconds before connecting the controller in Settings → Bluetooth.
5. Try the D-pad or left stick to select icons, A to launch, X to return home and LB/RB to change pages. Focus can skip icons or require another press. In-app cursor movement can work even if taps fail. Use the touchscreen instead of reinstalling.

## Privacy and recovery

A matching controller starts a touch listener. Local diagnostics can include touch coordinates, event identifiers, inputs and app identifiers. Keep `/var/mobile/Documents/FocusRemote.log`, its fallback `/tmp/FocusRemote.log` and system logs private. Initialization removes the old FocusRemote.calib file.

Turn off the controller and remove XboxBridge FocusRemote in Cydia, then respring when prompted. If stuck at startup, on supported Substrate setups hold Volume Up from the Apple logo until the lock screen to try loading without tweaks. A Safe Mode label may be absent. If Cydia fails but Filza works, move only FocusRemote.dylib and FocusRemote.plist out of `/Library/MobileSubstrate/DynamicLibraries/` into a backup folder, then finish removal in Cydia. Avoid repeated forced restarts and Finder/iTunes restore or update operations.
