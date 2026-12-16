<img src="Assets/OpenPix.png" width="96" alt="OpenPix icon">

# OpenPix

OpenPix is an MIT-licensed screen ruler for macOS. Measure objects and gaps in any app, including a drawing canvas, a screenshot, or a web page. OpenPix detects changes in the color of visible pixels. It does not need access to the app's UI element tree.

**Press ⌘⇧F to measure. Press it again to fade the marks. Press it once more to resume. Escape closes the overlay.**

[![OpenPix compares button heights, gaps, and heading alignment on the Vite website](Assets/OpenPix-preview.webp)](https://raw.githubusercontent.com/Ansonhkg/openpix/main/Assets/OpenPix-Launch.mp4)

[**Watch the launch video with sound**](https://raw.githubusercontent.com/Ansonhkg/openpix/main/Assets/OpenPix-Launch.mp4) · 27 seconds · 1080p

[Agent quick start](#agent-quick-start) · [Keyboard shortcuts](#keyboard-shortcuts) · [Mouse controls](#mouse-controls) · [Examples](#examples) · [Build](#build) · [Tests](#tests)

## Agent quick start

1. Start OpenPix once. Look for the ruler in the macOS menu bar. [Build the app](#build) if necessary.
2. Bring the target app to the front. Put the pointer on the correct display. Wait for scrolling and animations to stop.
3. Check the ruler menu for the current state. Use the table below. If the shortcut is unavailable, use the menu command.
4. Check **Show physical pixels**, **Blue guides**, and **Stop at drawn lines**. These settings affect the result. For a normal object measurement, turn **Blue guides** off.
5. Hover inside a uniform area to measure the gap between edges. To measure an entire object, drag around it with a small margin. Release the mouse button and wait for the outline to settle.
6. Read the width and height from the label. Report the units. If you need clipboard text, press **Return** immediately after the drag. This replaces the clipboard contents.
7. Leave the overlay faded if the user needs the marks. Close it only when the user is finished with all measurements.

| Ruler menu command | Current state | What to do |
| --- | --- | --- |
| **Measure** | Closed | Press **⌘⇧F** or select **Measure** to take a new capture. |
| **Fade measurements** | Active | Measure or edit. Press **⌘⇧F** or **B** to work in the app below. |
| **Resume measurement** | Faded | Marks stay visible at 50% opacity. Clicks go to the app below. Press **⌘⇧F** to capture the display again and restore the marks. |

**The desktop stays live, but detection uses a still image.** If the page scrolls or the target moves, fade and resume before measuring again. Existing marks keep their screen coordinates. They do not follow objects.

Use the mouse and keyboard to operate OpenPix. The commands in [Tests](#tests) run verification windows. They do not measure the user's current target.

## Keyboard shortcuts

⌘ means Command, ⇧ means Shift, and ⌥ means Option. Send letter keys individually and release each key before the next press. Use the global shortcut from any app. Use the other controls while the measurement overlay is active, unless the table specifies another state.

### Session and output

| Keys | Action |
| --- | --- |
| **⌘⇧F** | Open → fade → resume. Wait for each capture to finish before pressing again. |
| **B** | Fade the active overlay. Resume with **⌘⇧F** or the ruler menu. |
| **Escape** | Close the active or faded overlay and clear the session on all displays. In screenshot mode, the first press cancels that mode only. |
| **Return** or **keypad Enter** | Copy the current selection as `width, height`, for example `410, 32`. Without a current selection, copy the pointer distances. |
| **⌘S** | Enter screenshot mode. Drag a crop or press **Return** for the whole current display. Choose a PNG destination in the save dialog. |
| **Delete** or **Forward Delete** | Clear all rectangles, pinned crosshairs, and held distances on this display. Keep the guides. |
| **Shift + Delete** or **Shift + Forward Delete** | Clear the blue guides on this display. Keep the measurements. |

When you need an earlier measurement, read its label directly. Hovering changes the target for **T**. It does not select that rectangle for **Return**. In blue mode, pointer distances cover the entire display if there is no current selection.

### Measurements and guides

| Keys | Normal mode | Blue guide mode |
| --- | --- | --- |
| **G** | Switch to full-display blue crosshairs. | Return to normal measurement. Placed guides remain. |
| **H** | Hold the horizontal distance at the pointer. | Place a full-width horizontal guide. |
| **V** | Hold the vertical distance at the pointer. | Place a full-height vertical guide. |
| **Shift + H** | Place a horizontal guide. It can snap to a nearby edge. | Place a horizontal guide at the pointer. |
| **Shift + V** | Place a vertical guide. It can snap to a nearby edge. | Place a vertical guide at the pointer. |
| **L** | Toggle **Stop at drawn lines** for distance measurements. | Blue lines always cross the display. The setting applies when you return to normal mode. |
| **T** | Cycle the tolerance for the snapped rectangle under the pointer. | The same rectangle control applies. Blue guides ignore contrast. |
| **Hold Shift** | Show full-display crosshairs. Hold through a drag to make a square. | Constrain a rectangle drag to a square. |
| Hold **Space** during a drag | Move the rectangle as you draw it. Release Space to continue sizing. | Same action. |

### Tolerance

- Hover inside a snapped rectangle or over its edge. Press **T** to recalculate that rectangle alone. You can also press **T** immediately after release at the original drag endpoint.
- The four levels cycle from 1 to 4 and back to 1. Level 1 detects faint edges. Higher levels ignore more subtle changes. A new capture starts at level 2 for new measurements.
- Each snapped rectangle keeps its own level and drag bounds. On empty space away from the last release point, **T** changes the default for the current display. Free selections stay fixed.
- Read the tolerance message and the updated size. If the edge moves away from the pointer, hover over the rectangle again before the next press.

## Mouse controls

| Input | Result |
| --- | --- |
| Move the pointer | See the distances to the nearest boundaries on both axes. A white handle appears over an existing line. |
| Click in open space | Pin both distances and their label. Click elsewhere to add more. In blue mode, place both guides. |
| Left-drag around an object | Draw a rectangle. It follows the pointer and snaps only on release. Earlier rectangles remain visible. |
| Right-drag | Draw a free rectangle without snapping. |
| Command-drag | Start a new rectangle on top of an existing line or edge. |
| Shift-drag | Constrain the rectangle to a square. |
| Hover over any rectangle | Show four white handles. Drag one side to resize it. The opposite side stays fixed. |
| Option-drag a rectangle edge | Move the whole rectangle without changing its size. |
| Drag a line or guide | Move it using its white handle. Moving one arm of a pinned crosshair separates it from the other arm. |
| Right-click a line, guide, or rectangle | Choose **Delete** to remove only that item. On a crosshair, only the targeted arm is removed. Dismiss the menu to keep the item. |
| Right-click a held distance or crosshair arm | Choose **Extend to Blue Guide** to replace that line with a guide across the display. |

## Examples

![Two pinned measurements on a sample canvas](Assets/measurements.png)

### Measure the gap between two lines

1. In normal mode, put the pointer at the left boundary and press **Shift + V**. Repeat at the right boundary.
2. Check that **Stop at drawn lines** is on. Move the pointer between the guides and press **H**.
3. Read the horizontal distance. A nearer visible pixel edge can shorten the measurement. For the full separation, read the spacing label between adjacent parallel guides.

For a vertical gap, use **Shift + H** twice and then **V**. Only drawn segments that cross the measurement path can stop it. With **Stop at drawn lines** off, only pixel edges stop a distance measurement. Rectangle snapping to guides remains available.

### Compare two objects

1. Drag around the first object. Copy its dimensions with **Return** if needed.
2. Drag around the second object. Both rectangles stay visible.
3. Hover over either rectangle and press **T** to include or exclude a shadow. Check that the other label stays unchanged.
4. To correct a side manually, drag that side's handle. Use **Option-drag** on an edge to move the entire rectangle.

### Save an annotated screenshot

1. Pin or hold the measurements you want to include. The temporary pointer preview, handles, and status messages are excluded from the PNG.
2. Press **⌘S**. Drag a region or press **Return** for the display. Press **Escape** before choosing a region to return to measurement mode.
3. Save the PNG. OpenPix closes the overlay **before** the save dialog opens. Canceling that dialog does not restore the session.

OpenPix uses the image captured when you opened or resumed the overlay. To capture the current live desktop with faded marks, press **B** and use a macOS screen or region screenshot instead.

## Menu settings

Select the ruler icon in the menu bar.

| Setting or command | Effect |
| --- | --- |
| **Show physical pixels** | Switch from macOS points to capture pixels. On a 2× display, 100 points correspond to 200 capture pixels. PNG export uses the display backing scale in either mode. |
| **Blue guides** | Toggle **G**. Guides span the current display and ignore barriers. Check this setting before a new task. |
| **Stop at drawn lines** | Toggle **L**. Enabled by default. Applies to guides, held distances, pinned crosshairs, and rectangle edges. |
| **Use teal lines** | Change the normal pink measurement color to teal. Guides stay blue. |
| **Close overlay** | Clear the session and keep OpenPix running. |
| **Keyboard controls** | Open the built-in shortcut summary. |
| **Quit OpenPix** | Close the overlay and exit the menu bar app. |

OpenPix saves the unit, color, and drawn-line settings between launches. Blue guide mode lasts until you toggle it off or quit the app.

## Capture and detection

- OpenPix uses AppKit and ScreenCaptureKit. It captures each display separately in memory. Keep a drag on one display. A display configuration change closes the overlay.
- The detector compares RGB values along each axis. For content on a uniform background, it trims empty margins to include short letter strokes. On complex backgrounds, it samples edges along each side. A guide within eight points takes priority for rectangle snapping.
- A snap takes about 160 milliseconds. OpenPix skips the transition when macOS Reduce Motion is on. Shadows, rounded corners, gradients, and dense text can change the detected bounds. Use **T**, manual resizing, or a right-drag if necessary.
- The app does not transmit captures or record audio. It writes a screen image to disk when you save a PNG. **Return** writes the measured dimensions to the system clipboard.

## Build

Use macOS 14 or later, Swift 6.4, and the macOS SDK. Run these commands from the repository root.

```sh
./package.sh
open .build/OpenPix.app
```

The package script uses Apple Development signing. Set `OPENPIX_IDENTITY` to a certificate name or fingerprint to select another identity. Keep the same signing identity across builds. The script stops if the selected certificate is unavailable.

For a temporary build without a development certificate, run `OPENPIX_IDENTITY=- ./package.sh`. An ad hoc build can lose screen capture access after a rebuild.

### Troubleshooting

| Symptom | Action |
| --- | --- |
| The shortcut opens another app or does nothing | Use **Measure** in the ruler menu. Check for another OpenPix instance or another app using **⌘⇧F**. |
| macOS denies capture | Check the app path and error code in the alert. OpenPix needs screen recording access. Basic measurement does not require Accessibility access. |
| The permission is on, but capture still fails after an upgrade | Verify the running path and signing identity. An older ad hoc signature can cause a mismatch. The Mac owner can remove the stale OpenPix entry in **Privacy & Security → Screen & System Audio Recording**, add the exact signed app, and reopen it. |
| The measurement no longer matches the page | Fade and resume to capture the new content. Check units, guide mode, and drawn-line limits. |
| Clicks go to the underlying app | Resume measurement. Check for full-opacity marks before editing. |

## Tests

Run these commands from the repository root. Use a graphical macOS session for the AppKit checks.

| Command | Coverage |
| --- | --- |
| `swift test` | Synthetic 1× and 2× images, snapping, text bounds, and capture error handling. |
| `./check.sh --offline` | Unit tests and an isolated AppKit test window. Skips live capture and registration of the measurement shortcut. |
| `./check.sh` | Adds shortcut registration and live capture checks when access is available. Quit other OpenPix instances first. |
| `./check.sh --test-hotkey` | Also sends synthetic **⌘⇧F** events if the process has screen capture and event posting access. |

The AppKit checks use a private pasteboard. They write synthetic PNG previews to `.build/verification/`. Check the log for skipped steps. An offline pass does not verify live desktop interaction.

Two optional image tests require local reference files. Set `OPENPIX_REFERENCE` to the original 3032 × 968 screenshot and `OPENPIX_TEXT_REFERENCE` to the 580 × 124 text sample. The repository does not include these files.

## License

[MIT](LICENSE). You can use, modify, and redistribute OpenPix. Include the copyright and license notice with copies or substantial portions of the software.
