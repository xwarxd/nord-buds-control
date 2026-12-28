<p align="center">
  <img src="docs/images/icon.png" alt="Nord Buds Control icon" width="110">
</p>

# Nord Buds Control

A small Android app that changes the touch controls on OnePlus Nord Buds 4. You save your favourite setups as presets, then switch between them with one tap.

Different moments need different controls. Set up a preset once, for example for music, calls or the gym, and load it whenever you need it, even from the Quick Settings panel. No account is needed, because the app talks straight to your buds.

<p align="center">
  <img src="docs/images/presets.png" alt="Saved presets" width="240">
  <img src="docs/images/controls.png" alt="Touch controls for one bud" width="240">
  <img src="docs/images/system.png" alt="Settings and quick tile" width="240">
</p>

## What it does

- **Change what each touch does.** Set single tap, double tap, triple tap and slide for the left and right bud.
- **Save presets.** For example, one for music and one for calls.
- **Switch from the Quick Settings panel.** Add the tile, and each tap loads the next preset.
- **Works without the internet.** The app talks to your buds over Bluetooth.

## Install

1. Pair the buds with your phone as usual.
2. Download the APK from the [latest release](https://github.com/xwarxd/nord-buds-control/releases/latest) and open it.
3. Take the buds out of the case, open the app and choose them from the list.

On your phone the app is called **Buds Control**.

## Good to know

- It was made for and used with the OnePlus Nord Buds 4. Other models may not work.
- Only one app can control the buds at a time. If the official app cannot connect, press **Release** on the System tab.

## Ideas and requests

Would you like a new feature, or did something not work? Feel free to [tell me here](https://github.com/xwarxd/nord-buds-control/issues/new). You do not need to be technical, just describe what you would like. All ideas are welcome, big or small, and I reply quickly.

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install).

```
flutter pub get
flutter build apk --release
```

This is an unofficial app. It is not made or supported by OnePlus.

Licence: [MIT](LICENSE)
