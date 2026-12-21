# Pawsway

A desktop companion for macOS and Windows 11. Pick a character, let it wander across your desktop, or drag it somewhere cozy. It wriggles while you hold it and sits for three seconds after you let go. Clicks pass through the transparent corners.

![Pawsway character preview](preview.png)

[Dragging](Grab.mp4) · [Winter dance](Winter.mp4) · [Cursor chase](Chase.mp4) · [Femme Soule](Femme-Soule.mp4)

## Get started

### macOS

On macOS 12 or later, install the Xcode Command Line Tools, then run these commands from the repository root.

```sh
./build.sh
open Pawsway.app
```

Click the paw in the menu bar or press **Control + Option + 3** to open settings.

### Windows 11

Download and extract the repository, open the [Windows](Windows) folder and double-click **Start.cmd**. Keep all 14 PNG files together with the source and launcher. The script uses the .NET Framework compiler to build Pawsway.exe, checks the embedded skins and launches the app. After that, open **Pawsway.exe** directly.

Right-click the tray icon or press **Alt + Shift + 3** to open settings. Pawsway uses the primary monitor on Windows. See the [Windows guide](Windows/README.txt) for updates and troubleshooting.

## Choose a skin

The menus are in Russian. On Mac, click a preview in settings. On Windows, open **Персонаж** (Character) and click a preview. The character changes immediately and Pawsway remembers your choice.

The five built-in characters are Mint (Мята), Peach (Персик), Lilac (Сирень), Frost (Иней) and Femme Soule. Selecting Frost starts a four-second dance followed by a water break. Select Frost again to replay it.

### Add a custom skin

1. Choose **Открыть папку Skins…** (Open Skins folder). This creates a folder beside Pawsway.app or Pawsway.exe.
2. Copy [skin0.png](Windows/skin0.png) into that folder, give the copy a unique name and edit it. Keep the original files in Windows intact.
3. Reopen settings to refresh the previews. Click the new skin to try it. Select it again after editing to reload the file.

Each custom skin is one transparent **2592 × 4320 PNG** containing 18 columns and 30 rows of 144 × 144 pixel frames. Read across each row from the top left. The first frame supplies the thumbnail. Files with the wrong dimensions are disabled. The separate Femme Soule pages use a different format.

| Animation | Frame count | Zero-based slots |
| --- | ---: | --- |
| Idle | 24 | 0–23 |
| Run | 48 | 24–71 |
| Sleep | 24 | 72–95 |
| Sit | 24 | 96–119 |
| Dance | 60 | 120–179 |
| Drink | 192 | 180–371 |
| Grab / struggle | 120 | 372–491 |
| Carry | 48 | 492–539 |

## Keyboard shortcuts

Hold **Control + Option** on macOS or **Alt + Shift** on Windows and press a key below. Use the top number row.

| Key | Action |
| --- | --- |
| 1 / 2 | Show / hide |
| **3** | **Open settings at the pointer** |
| ← / → | Previous / next skin |
| F | Switch to Femme Soule |
| 4 | Dance |
| 5 | Drink |
| 6 | Start a cursor chase |
| 7 | Sleep |
| 8 | Sit |
| 9 | Follow the pointer |
| 0 | Struggle |

Release the character before starting an action. Action shortcuts show a hidden character and interrupt the current activity.

**Cursor chase moves your pointer.** Keep the mouse still on the character’s screen. The character approaches and carries the pointer for 1.5 seconds. Move the mouse, press a mouse button or press Esc to cancel. The pointer stays where the chase stopped. Ordinary following leaves you in control.

Hiding stops animation updates and keeps shortcuts available. Choose **Выйти из Pawsway** to quit. Settings also include size (Размер) and speed (Скорость).

## Development

After building on macOS, run the checks from the repository root. Export only when refreshing the Windows artwork, as this overwrites the bundled sheets.

```sh
.build/Pawsway --test
.build/Pawsway --export
zip -j Pawsway-Windows11.zip Windows/Start.cmd Windows/Pawsway.cs Windows/skin*.png Windows/README.txt
```

New animations use `animationFrameCount` in [Export.swift](Sources/Export.swift), exactly 144 frames per loop or completed action. Femme Soule uses ten 12 × 12 sheets, from skin4.png through skin4-9.png. Windows caches the current and previous pages. The four original single-sheet skins retain the 540-frame layout above.

Playback follows the display during active movement, with up to 120 Hz during dragging on supported Macs. Idle and sleep updates drop to about 20 and 12 per second respectively.

## Credits

Femme Soule is an unofficial fan adaptation of a character from [Drunken Goddess Reflux](https://store.steampowered.com/app/4150720/). Character design by odyk. [Alliance Arts announcement](https://alliance-arts.co.jp/news-detail/2793/). Keep Famme.jpeg in the project root for macOS builds.

[Pose reference](Femme-Soule.png) · [Drink animation](Femme-Shot.mp4)
