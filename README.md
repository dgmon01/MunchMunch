# MunchMunch

A territory-capture game for Android phones. Steer your ball out of your land, draw a loop, come home, and everything inside the loop is yours.

No ads, no sign-in, no internet. The only permission it asks for is vibration.

## How to play

- Drag anywhere on the screen to steer.
- Leave your land to draw a trail. Get back to your land to capture what you looped around.
- Your trail is your weak spot. If a rival crosses it, or you cross it yourself, you are out. Cross a rival's trail and they are out.
- In a head-on crash the bigger player wins. An equal match takes out both. A player inside their own land always wins.
- Don't hit the edge of the map.
- There are two modes: Normal, and Chaos, which is faster and has more rivals.

## Install

Download the APK from the Releases page and open it on your phone. It needs Android 7.0 or newer on a 64-bit (arm64) phone.

## Build

You need:

- Godot 4.7.2 (standard, not .NET)
- Python 3 with SCons (`pip install scons`)
- A C++ compiler: MSVC on Windows, or the Android NDK for phone builds
- For an APK: Godot's Android export templates, a JDK and the Android SDK

Get the code with its submodule:

```
git clone --recurse-submodules https://github.com/dgmon01/MunchMunch.git
cd MunchMunch
```

### Play it on Windows

Build the C++ game code from the `native` folder. Use the full path to `extension_api.json`:

```
cd native
python -m SCons platform=windows target=template_debug custom_api_file=<full path>/native/extension_api.json
```

Then open the project in Godot and press Play.

### Make an APK

1. Build the C++ code for phones, also from `native`:

   ```
   python -m SCons platform=android arch=arm64 target=template_release custom_api_file=<full path>/native/extension_api.json ANDROID_HOME=<sdk path>
   ```

2. Copy `export_presets.example.cfg` to `export_presets.cfg`. Git ignores that copy.
3. Add your own signing key in Godot's export window, or through the `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER` and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` variables.
4. Export with the "Android release" preset.

An APK signed with a different key won't install over an existing copy. Uninstall the old one first.

## Folders

| Folder | What is in it |
|---|---|
| `game/` | Screens, drawing, sound and saving (GDScript) |
| `native/` | Game rules and land outlines (C++) |
| `bin/` | Tells Godot where the built C++ code is |
| `icon/` | App icon and launch screen |
| `history/` | The old HTML game |

## History

1. **Inkreef**: the game started as a single HTML page under this name.
2. **v5**: the HTML version grew up to v5.2 and was renamed MunchMunch. That page is in `history/` and runs in any browser.
3. **Godot**: from v6.0 the game is rebuilt in Godot with the rules in C++, to run at 120 frames a second. It also has new menus and a new dark mode.

## Licence

MIT, see `LICENSE`. Some bundled parts have their own licences: the fonts (SIL Open Font License) and earcut (ISC, in `native/third_party/earcut`).

### Godot Engine

This game uses Godot Engine, available under the following license:

```
Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

Godot also includes other open-source parts. Their notices are in [Godot's COPYRIGHT.txt](https://github.com/godotengine/godot/blob/4.7.2-stable/COPYRIGHT.txt).
