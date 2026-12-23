# Pawsway

A desktop companion for macOS and Windows 11. Pick a character, let it wander across your desktop, or drag it somewhere cozy. It wriggles while you hold it and responds to how you let go. Clicks pass through the transparent corners.

![Pawsway character preview](preview.png)

[Dragging](Grab.mp4) · [Winter dance](Winter.mp4) · [Cursor chase](Chase.mp4) · [Femme Soule](Femme-Soule.mp4) · [New movements](Femme-Motion.mp4)

## Get started

### macOS

On macOS 12 or later, install the Xcode Command Line Tools, then run these commands from the repository root.

```sh
./build.sh
open Pawsway.app
```

Click the paw in the menu bar or press **Control + Option + 3** to open settings.

### Windows 11

Download and extract the repository, open the [Windows](Windows) folder and double-click **Start.cmd**. Keep the [Skins](Windows/Skins) folder beside the source and launcher. The script uses the .NET Framework compiler to build Pawsway.exe, checks the embedded skins and launches the app. After that, open **Pawsway.exe** directly.

Right-click the tray icon or press **Alt + Shift + 3** to open settings. See the [Windows guide](Windows/README.txt) for updates and troubleshooting.

## Keeping the pet above games

Enable **Всегда поверх окон** (Always on top) in the main settings menu for maximum window priority. This setting applies to all characters and persists across launches. It suspends both full-screen hiding options and the hide-behind-window action. Turn it off to restore your previous preferences. Manual hide still works.

For games, use borderless or windowed mode. Exclusive full-screen rendering and protected overlays can prevent the pet from appearing.

## Adjusting a character

Select a skin and open **Внешний вид…** (Appearance). Change size from 60% to 220% and width from 85% to 120% in one-percent steps. Width stretches the entire sprite horizontally. Choose a shadow for light backgrounds or a white glow for dark ones, then adjust the strength. Watch the character on your desktop as you adjust it.

Choose **Для Фамм** on Femme Soule for 130% size, 110% width and a 70% shadow. **Сбросить** restores 100% size and width with effects off. Close the panel with **Готово**. Each built-in skin and custom filename or folder keeps its own settings. Existing small, medium and large preferences carry over as 70%, 100% and 140% until you customize a skin.

![Femme Soule from left to right at original size, with the recommended shadow preset and with glow](Femme-Appearance.png)

## How your companion behaves

Open **Состояние** (State) in settings for a snapshot of energy, mood, curiosity, boredom and attachment. You can leave all five alone. Pawsway takes breaks and recovers on its own.

- Leave the pointer still and a curious pet may come over, sit at a small distance and tilt its head. A fast approach can make it jump back. Only the explicit chase shortcut moves the pointer.
- A quick tap can prompt a happy hop. A gentle move leads to a short sit, a long hold invites a closer look, and a fast release throws the pet in the direction of the drag. Three quick grabs make it turn away for a few seconds. Its mood settles on its own.
- Each walk starts with 20 possible destinations. The pet favors free space and accounts for windows, pointer distance, energy and eight recent stops.
- A tired pet slows down, sits, sleeps and stretches after waking.
- Spending time together builds attachment, making visits more frequent. Only attachment persists between launches. Pawsway saves it locally and does not record pointer history.

Hiding pauses the simulation. Mint explores, Peach seeks company, Lilac takes longer breaks, Frost stays active, and Femme Soule loves music. Custom skins get a consistent profile based on their folder or file name. Each skin has its own attachment score. On upgrade the active skin inherits the previous score. Others start at 45%.

Femme Soule folds her arms when upset, recoils with raised hands when startled and nods while listening. Her extra gestures reflect mood, curiosity and recent actions.

## System reactions

Open **Реакции** (Reactions) in settings to switch reactions on or off. Dragging and manual actions take priority. All checks run locally. Pawsway does not capture keystrokes, screen images, audio or file contents.

- Sustained typing sends the pet to a bottom corner where clicks pass through. It resumes after four quiet seconds. macOS uses an aggregate key event counter. Windows estimates typing from input activity while the pointer stays still.
- After five minutes without input the pet sleeps and greets you on return. Set **Расписание сна…** for sleep and night fatigue (11 PM to 6 AM local time by default). Disable **Ночной сон** to turn off both.
- During music the pet alternates dancing, listening and resting according to its energy and personality. Stopping playback ends the routine. macOS listens for Apple Music and Spotify playback changes. Windows uses the current system media session. Some players do not report music or playback changes.
- At 20% battery or less the pet briefly looks tired. Connecting power makes it celebrate.
- Enable **Загрузки файлов** (off by default) to sit during downloads. Pawsway checks the Downloads folder for recently modified .crdownload, .part, .download and .opdownload entries. macOS may ask for folder access. Short downloads and other locations or formats may go undetected.
- The pet hides during recognized full-screen games and returns afterwards. Detection uses system game signals, app categories or installation paths and window bounds. Enable **Скрывать в любом полном экране** to include other full-screen apps.
- Set **День рождения…** for a yearly greeting. Only the day, month and last greeting year are saved locally. Clear the date on macOS or choose **Отключить** on Windows to disable it.

## Throwing and landing

Flick the pet and release while moving to throw it. Pause before releasing to place it gently. A throw stays on the current display and works even with window play disabled. Higher impacts take longer to recover from. Sideways speed carries into a short slide. Grab the pet again to stop a throw.

With window play enabled, a falling pet can land on a clear top edge or catch an exposed corner within reach and climb up. It gathers speed before jumping, leans when a window moves and can lose its footing on a sudden shift. Size and width changes update contact points during the trip. Custom images use the standard cat proportions for contact.

## Playing on windows

Leave about one character height above a window and a clear stretch of its top edge. Open settings and choose **Прогуляться по окнам сейчас** (Explore windows now), or drop the character with its feet near the top edge. Move the window to take the pet along. Minimize it and the pet falls to the bottom of the work area.

Pawsway can climb a side, walk along the top, sit and swing its feet, jump to a second visible window, or duck behind the frame. Hiding uses a local mask on the pet. It never changes the order of your windows. When there is no suitable ledge it can cling to the edge of the screen and rest above the taskbar or Dock.

Drag the pet between displays or let it explore on its own. macOS uses screen points and the display’s backing scale. Windows uses physical coordinates and a PerMonitorV2 manifest. Uncheck **Играть с окнами** (Play on windows) to turn off automatic excursions and window tracking. You can still drag the pet between screens.

Pawsway reads window bounds, stacking order and identifiers through Core Graphics or Win32 and DWM. It does not capture screen images, store window names, request Accessibility access or require administrator privileges. If geometry is unavailable, the pet uses the screen edges. Maximized windows often leave too little space above them.

## Choose a skin

The menus are in Russian. On Mac, click a preview in settings. On Windows, open **Персонаж** (Character) and click a preview. The character changes immediately and Pawsway remembers your choice.

The five built-in characters are Mint, Peach, Lilac, Frost and Femme Soule. Selecting Frost starts a four-second dance followed by a water break. Select Frost again to replay it.

### Shared movements and signature gestures

All five built-in characters have 22 animation sheets with 144 frames each. They share climbing, jumping, falling, landing, waving, stretching, sitting down, standing up, startling, sulking and listening. Each character also has two signature gestures. Mint sniffs the air or reaches toward its sprout, Peach nuzzles its paws or kneads, Lilac nods off or curls its tail, Frost warms her mittens or conducts, and Femme Soule has her own expressive poses.

![Shared movements followed by the two signature gestures for Mint, Peach, Lilac, Frost and Femme Soule](Movements.png)

### Femme Soule movements

[Watch the 38-second preview](Femme-Motion.mp4). Select Femme Soule with the shortcut modifier and F. Press the same modifier with 7 to watch her wake up and stretch, or 8 to see her sit down and stand up. Leave the pointer still to give her a chance to wave.

Choose **Прогуляться по окнам сейчас** with two clear window tops to see the climb and jump. She bends her knees when she lands. The new poses use separate arm, leg, head and tail movements.

### Add a custom skin

1. Choose **Открыть папку Skins…** (Open Skins folder). This creates a folder beside Pawsway.app or Pawsway.exe.
2. Copy the entire [Mint folder](Windows/Skins/Mint) into Skins under a new name, such as `Blueberry`. Keep the action filenames unchanged.
3. Edit the PNGs, then reopen settings and click your character. Select it again after editing to reload the files.

Each folder represents one character. Each transparent PNG contains a single action, with 12 frames per row. Frames measure 144 × 144 pixels and run from left to right, starting at the top left. The first frame of `Idle.png` supplies the thumbnail.

The current format uses 1728 × 1728 PNG sheets with 144 frames per action. For a custom skin, keep at least the first eight files. Include optional sheets to replace the fallback poses.

| Group | PNG filenames without the extension |
| --- | --- |
| Required | Idle, Run, Sleep, Sit, Dance, Drink, Grabbed, Carry |
| Window and air | Dangle, Climb, Jump, Fall, Land |
| Reactions | Wave, Stretch, Startle, Sulk, Listen |
| Transitions | SitDown, Rise |
| Signature gestures (include both) | ExtraA, ExtraB |

Legacy folders with the original frame counts (24, 48, 24, 24, 60, 192, 120 and 48 in the required order) still work. Older 2592 × 4320 single-sheet PNGs still work directly inside Skins.

Windows embeds the five built-in folders when you run Start.cmd. Rebuild after editing built-in artwork. Custom skins load directly from disk.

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

Hiding stops animation updates and keeps shortcuts available. Choose **Выйти из Pawsway** to quit. Adjust movement speed under **Скорость**.

## Development

After building on macOS, run the checks from the repository root. Export after changing artwork or reaction curves. This overwrites the bundled sheets and Reactions.bin. The tests compare every exported reaction sample against the live renderer.

```sh
.build/Pawsway --export
.build/Pawsway --test
./package-windows.sh
```

New animations use `animationFrameCount` in [Export.swift](Sources/Export.swift), exactly 144 frames per loop or completed action. Windows caches the current and previous action for built-in skins. The packaging script preserves the folder hierarchy and includes only the five built-in skins.

Playback follows the display during active movement, with up to 120 Hz during dragging on supported Macs. Idle and sleep updates drop to about 20 and 12 per second respectively.

## Credits

Femme Soule is an unofficial fan adaptation of a character from [Drunken Goddess Reflux](https://store.steampowered.com/app/4150720/). Character design by odyk. [Alliance Arts announcement](https://alliance-arts.co.jp/news-detail/2793/). Keep Famme.jpeg in the project root for macOS builds.

[Pose reference](Femme-Soule.png) · [Drink animation](Femme-Shot.mp4)
