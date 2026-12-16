<img src="Assets/OpenPix.png" width="96" alt="OpenPix icon">

# OpenPix

OpenPix is an open-source screen ruler for macOS. Use it to check the size of a button, compare gaps in a layout, or measure an object in a screenshot. It reads visible pixels, so it also works on a drawing canvas.

1. Press **⇧⌘F** to open the overlay.
2. Move the pointer to see the width and height between visible edges.
3. Click to keep that measurement on screen. Click elsewhere to keep more measurements.
4. Press **⇧⌘F** again to leave the measurements visible at 50% opacity. Take a screen or region screenshot, or continue working in the app below.
5. Press **⇧⌘F** to resume measuring. Press **Escape** to clear the overlay.

![Two pinned measurements on a sample canvas](Assets/measurements.png)

## Start

Build from the project directory on macOS 14 or later with Swift 6.4 and the macOS SDK. The app uses AppKit and ScreenCaptureKit. It needs screen recording permission. It does not require Accessibility access.

```sh
./package.sh
open .build/OpenPix.app
```

Select the ruler in the menu bar. Press **Command-Shift-F** to measure. If another app also uses this shortcut, it may conflict. If the shortcut is unavailable, select **Measure** in the menu.

The local package uses Apple Development signing. Set OPENPIX_IDENTITY to the same certificate name or fingerprint for subsequent builds. The script stops if the certificate is unavailable. OPENPIX_IDENTITY=- explicitly selects an ad hoc test build. Its signature can change on each rebuild.

### Upgrade from 0.1.1

Quit old copies of OpenPix. Open only the new signed app. Select Measure. ScreenCaptureKit requests access directly. OpenPix does not record audio. If macOS rejects the new signature while the old entry is enabled, quit OpenPix. In System Settings → Privacy & Security → Screen & System Audio Recording, remove only the old OpenPix entry. Add the exact new app and enable it. Reopen the same app. Keep its location and signing identity consistent.

## Controls

| Input | Result |
| --- | --- |
| Move the pointer | Measure to the nearest visible boundaries on both axes. |
| Hover over a line | Drag its white handle to move the line. |
| Hover over a rectangle | Drag one of the four white handles to resize that side. |
| Option-drag an edge | Move the entire rectangle. |
| Right-click a line or rectangle | Select **Delete** to remove only that item. Dismiss the menu to keep it. |
| L | Toggle **Stop at drawn lines**. The menu saves this setting. |
| Click | Pin the crosshairs and size label at the pointer. |
| Drag | Add a rectangle and keep previous measurements. Snap on release. |
| Right-drag | Select without snapping. |
| Command-drag | Start a new rectangle even if the pointer is on an existing line. |
| Hold Space during a drag | Move the selection. |
| T | Hover over a snapped rectangle or its edge and cycle its four tolerance levels. Each rectangle keeps its own setting. On empty space, change the default for new measurements. Right-drag selections stay fixed. |
| Hold Shift | Show crosshairs. Drag to make a square. |
| G | Toggle blue guides. They cross the entire display and ignore visible objects and drawn lines. Click to place both guides. |
| H or V | Keep one horizontal or vertical distance. In blue mode place a full-width or full-height guide. |
| Right-click a measurement line | Select **Extend to Blue Guide** to replace it with a full guide. |
| Shift-H or Shift-V | Add a full-width or full-height blue guide. Two parallel guides show their separation. |
| Delete | Clear measurements on this display. |
| Shift-Delete | Clear guides on this display. |
| Return | Copy the selected size or pointer distances as `410, 32`. |
| Command-S | Drag a crop or press Return for the display. Choose a PNG destination in the save dialog. |
| Command-Shift-F | Open, fade, or resume the overlay. |
| B | Fade the overlay and pass clicks through to the underlying app. Select **Resume measurement** from the menu to refresh the capture. |
| Escape | Cancel screenshot mode or close the overlay. |

To measure between two vertical lines, move the pointer between them and press **H**. With **Stop at drawn lines** on, the measurement stops at the nearest crossing lines or visible pixel edges. Press **V** for the other axis. Only segments that cross the measurement path count. Turn the setting off to measure pixel edges alone. Rectangle snapping to guides stays available in either mode.

OpenPix animates the outline for 160 milliseconds after a snap. It respects the macOS Reduce Motion setting.

The menu also controls line color and units. Measurements use points by default. Select **Show physical pixels** for capture pixels. PNG files use the display backing scale.

## How measurement works

Each activation captures one still image per display in memory. The desktop remains visible under the measurement lines. Detection and PNG export use the still image from activation. To refresh changing content, enter background mode and resume. The app does not transmit captures. Only a user save writes a screen image to disk.

OpenPix compares RGB channels along each axis with both the preceding pixel and the starting pixel. If the drag encloses content on a uniform background, OpenPix trims the empty margins around the visible pixels. This includes short letter strokes. For clipped objects and complex backgrounds, it samples rows and columns along each side. It favors aligned edges near the drag and searches up to 96 points inside it. A guide within eight points takes priority. Results can differ on shadows, rounded corners, text, gradients and dense layouts. A drag stays on one display.

## Verification

Run `swift test` for synthetic 1× and 2× images. For the optional reference test, set OPENPIX_REFERENCE to the original 3032 × 968 screenshot. It includes a red measurement line. The test measures the visible heading and panel edges on each side of that line.

Run `./check.sh` from the project directory for the AppKit checks. Quit other OpenPix instances first. The checks briefly show a test window and send events to it. They use a private pasteboard and write synthetic previews under .build/verification. If screen recording is permitted, they also open and close the live overlay. Check the log for skipped steps.

For an isolated check without live capture or shortcut registration, run `./check.sh --offline` from the project directory. The verification command writes synthetic PNG files to its working directory.

## License

[MIT](LICENSE). You can use, modify, and redistribute OpenPix. Include the copyright and license notice with copies or substantial portions of the software.
