# Screen Mirror for Android 1.0.1

Shows the screen of your Android phone or tablet in a window on your Windows PC – over Wi-Fi or USB. You can
use the device with the mouse and keyboard of the PC. One click on the icon in the taskbar is enough: the app
finds the device by itself, even after a new IP address.

<p align="center">
  <img src="docs/how-it-works.svg" width="860" alt="A Windows PC with a window showing the screen of an Android phone next to it: the picture goes to the PC over Wi-Fi, mouse and keyboard input goes to the phone; a USB cable is needed only once for setup.">
</p>

## Requirements

- Windows 10 or 11 (64-bit, also on ARM)
- Android device with USB debugging turned on, on the same Wi-Fi network as the PC – or connected by USB cable
- No administrator rights needed, no app on the Android device

Language: chosen automatically from the Windows display language – German if Windows is set to German,
otherwise English. This applies to the app and the installer; there is nothing to set.

## Installation

1. Download `AndroidScreenMirror-<version>.zip` from the
   [Releases page](https://github.com/fivehead10518/screen-mirror-for-android/releases/latest) and unzip it.
2. Double-click `Setup.exe`. Windows may ask for confirmation ("Windows protected your PC" → *More info* →
   *Run anyway*) because the program is not signed.
3. Choose whether you want a desktop shortcut and click **Install**.

It is installed to `%LOCALAPPDATA%\Programs\AndroidScreenMirror`, with an entry under *All apps* in the Start
menu and under *Settings → Apps* (for uninstalling). To pin it to the taskbar: right-click the entry in the
Start menu → *Pin to taskbar*.

## First start (one time only)

1. On the Android device, turn on **developer options**: *Settings → About phone* (or *About tablet*)
   *→ tap "Build number" 7 times*.
2. *Settings → System → Developer options →* turn on **USB debugging**.
3. Connect the device to the PC with a USB cable and allow the prompt on the device.
4. Start the app (it is listed as *Android Screen Mirror* in the Start menu). It switches the device to Wi-Fi
   mode – after that you can unplug the cable.

If several Android devices can be reached, the app asks once which one to use and remembers your choice.
Devices with *Wireless debugging* (Android 11 or later) that are already paired with this PC are found as well.

## Usage

- The window opens centred in the right third of the main screen, at a fixed size with exactly the aspect
  ratio of the device (no black bars). Its title is the name of the device.
- The title bar follows the light/dark mode of Windows.
- Clicking the app icon again while the window is open brings the window to the front.
- New IP address of the device: found automatically. After restarting the device, Android turns off the
  Wi-Fi mode – connect the cable once and start the app again.

## Security and privacy

- "USB debugging" gives connected PCs far-reaching access to the Android device. Only connect it to your own
  PC; if you no longer use the app, turn off USB debugging and the developer options again.
- To find the device after an IP change, the app checks the devices of your own local network (/24) for the
  adb port 5555. Nothing is sent to the internet. Everything runs locally between the PC and the device.
- Only this is stored: the serial number and the last IP address of the selected device in
  `%APPDATA%\AndroidScreenMirror\device.json`. Delete this file to use a different device.

## Uninstall

*Settings → Apps → Installed apps → Android Screen Mirror → Uninstall*. If you want, the settings are removed
as well.

## Technology and licenses

The app uses [scrcpy](https://github.com/Genymobile/scrcpy) and the Android Debug Bridge (adb). The installer
and all dialogs use the Windows task dialog.

Screen Mirror for Android is licensed under the MIT License (`LICENSE`). Licenses of the included components
in `third_party/`: see `THIRD-PARTY-NOTICES.txt`. "Android" is a trademark of Google LLC; this program is not
affiliated with Google or Microsoft.
