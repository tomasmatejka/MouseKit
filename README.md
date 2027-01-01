<p align="center">
  <img src="docs/icon.png" width="160" alt="MouseKit icon: a computer mouse with ears and a tail">
</p>

<h1 align="center">MouseKit</h1>

<p align="center">A small macOS menu bar app that fixes the mouse and leaves the trackpad alone.</p>

<p align="center">
  <a href="https://github.com/tomasmatejka/MouseKit/actions/workflows/test.yml"><img src="https://github.com/tomasmatejka/MouseKit/actions/workflows/test.yml/badge.svg?branch=main" alt="Tests"></a>
</p>

MouseKit reverses and smooths the mouse wheel, turns off pointer acceleration, and adds mouse gestures and actions for the extra buttons.

<p align="center">
  <img src="docs/gestures.png" width="480" alt="Gestures settings: six gestures, each with a picture and a menu of actions">
</p>

## Features

- **Reversed wheel.** The mouse scrolls the opposite way to the trackpad, which keeps its own direction.
- **Smooth scrolling.** The page glides instead of jumping with every notch. With ⌘, ⌃, ⌥ or ⇧ held, the wheel works in plain steps.
- **Constant scroll speed.** Every notch scrolls the same number of lines, from 1 to 10.
- **No pointer acceleration.** Turning it off or quitting MouseKit restores the tracking speed from System Settings.
- **Mouse gestures.** Six of them, each with an action you choose.
- **Extra buttons.** The middle button, the side buttons and any others your mouse has.
- **One switch for everything**, in the menu and in Settings.

### Default gestures

| Gesture | Action |
| --- | --- |
| Hold right, drag left | Next desktop |
| Hold right, drag right | Previous desktop |
| Hold right, drag up | Mission Control |
| Hold right, drag down | Minimize window |
| Hold right, click left | Toggle full screen |
| Hold left, click right | Zoom window |

A plain right click still works. Its menu opens when you release the button, because only then is it clear that it wasn't a gesture.

### Default buttons

| Button | Action |
| --- | --- |
| Middle button | Normal click |
| Button 4, usually the rear side button | Back |
| Button 5, usually the front side button | Forward |

Gestures and buttons can also show an app's windows or the desktop, close a window, or do nothing.

## Requirements

- macOS 14 or later
- A Mac with Apple silicon
- Command Line Tools (`xcode-select --install`); Xcode is not needed

## Install

There is no ready-made download. Build the app on your Mac:

```bash
git clone https://github.com/tomasmatejka/MouseKit.git
cd MouseKit
./make-certificate.sh   # once per Mac
./build.sh install
open /Applications/MouseKit.app
```

Then allow MouseKit in **System Settings › Privacy & Security › Accessibility**. Without that permission macOS doesn't let an app change scrolling and clicks.

`make-certificate.sh` creates a local signing certificate in your login keychain. macOS ties the Accessibility permission to it, so you don't have to grant it again after every update. At the first build, macOS asks whether `codesign` may use the key: choose **Always Allow**.

To update, quit MouseKit, then run `git pull` and `./build.sh install`.

### Uninstall

Quit MouseKit, move it from Applications to the Trash, and run:

```bash
defaults delete local.mousekit
tccutil reset Accessibility local.mousekit
```

You can also delete the certificate "MouseKit Local Signing" in Keychain Access.

## Good to know

- Don't run MouseKit together with another app that changes scrolling or gestures. Two apps that reverse the wheel cancel each other out.
- "Next desktop", "Previous desktop", "Mission Control", "Show app windows" and "Show desktop" use the standard macOS shortcuts (⌃→, ⌃←, ⌃↑, ⌃↓ and F11), so those have to be on in System Settings › Keyboard.
- "Back" and "Forward" send the swipe between pages that a trackpad sends. An app that doesn't know that swipe ignores it.
- If Accessibility shows MouseKit as allowed but nothing works, for example after you created a new certificate, run `tccutil reset Accessibility local.mousekit`, open the app and allow it again.

## Privacy

MouseKit never connects to the internet and collects nothing. It reads mouse clicks, drags and scrolling to do its job. It doesn't read the keyboard, and stores only its own settings on your Mac.

## Source

| File | What it does |
| --- | --- |
| `Sources/Core.swift` | Gesture recognition, wheel rewriting and the smooth scrolling curve, without side effects |
| `Sources/Glide.swift` | Plays smooth scrolling frame by frame |
| `Sources/Actions.swift` | What gestures and buttons can do |
| `Sources/Settings.swift` | Stored settings and the Settings window |
| `Sources/Artwork.swift` | The app icon, the menu bar icon and the pictures in Settings, all drawn in code |
| `Sources/main.swift` | Event tap, pointer acceleration and the menu |
| `Tests/main.swift` | Tests of `Core.swift`; `build.sh` runs them before every build and GitHub after every push |
| `Tools/main.swift` | Writes the app icon in all sizes |

## License

[MIT](LICENSE)
