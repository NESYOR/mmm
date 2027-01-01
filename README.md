# Multi Magic Mouse

A local macOS menu bar prototype with optional one-finger tap to click and 17 configurable gestures. Tap or swipe left, right, up, or down with two, three, or four fingers. Pinch or spread with two fingers.

## Try it on a Mac

Use macOS 13 or later with Xcode Command Line Tools installed. Connect the Magic Mouse over Bluetooth. From the project directory run `make run`. This builds and ad-hoc signs `build/MultiMagicMouse.app`, quits any running copy from that build directory, and opens the updated app.

1. Click the mouse icon in the menu bar. All gestures start off. If needed, choose **Rescan devices** after connecting or waking the mouse.
2. Tap the mouse surface with two fingers, then reopen the menu. **Last gesture** should show **2 fingers · Tap**. Try a swipe, pinch, or spread and lift all fingers between attempts.
3. Under **Editing · All apps**, leave **All apps** selected to change global defaults. Choose **3 fingers · Up** and then **Control Center**. Use **Test action** in the same submenu to try it. Allow Accessibility access in System Settings → Privacy & Security when prompted, then retry. The system actions send Fn-C, Control-Up or Command-Space and depend on macOS keyboard settings.
4. To customize one app, use **Editing → Choose application…**, pick the app, then assign a gesture. The editing selection only controls which settings you change. During use the frontmost app determines the active mappings. **Off** disables a default in that app. **Use default** removes the override.
5. For custom automation, create a shortcut in Apple Shortcuts and select **Run Shortcut…** with its exact name. For example, a shortcut can open several work apps together. **Open app, file or folder…** stores a local path. Reassign it if the item moves.

Choose **Pause actions** to test recognition without running mappings. The menu bar icon stays static. Open the menu to see the finger count and type of the last recognized gesture.

## Tap to click

Enable **Settings → Tap to Click** in the mouse menu and allow Accessibility access when prompted. Rest the pointer over an item, lightly tap the mouse with one finger, then lift. The first lift clicks immediately. Tap again within the macOS double-click interval and within four screen points of the first click to double-click. For example, double-tap a folder in Finder to open it. The setting starts off, applies across apps, and persists across restarts.

The default maximum tap duration is 250 ms. Adjust it under **Settings → Sensitivity…**. A long hold, finger movement beyond the tap threshold, or a detected physical button press or scroll cancels the click. **Pause actions** also pauses tap to click.

## Adjust sensitivity

Open **Settings → Sensitivity…** from the mouse menu. The sliders save automatically and apply across apps starting with the next gesture. **Restore Defaults** resets only the six sliders. Your gesture mappings are stored separately.

| Setting | Default | Effect |
|---|---:|---|
| Swipe distance | 12% | Lower it to trigger a swipe with less movement. |
| Pinch / spread distance | 12% | Lower it to recognize smaller changes in finger separation. |
| Zoom sensitivity | 2.0× | Raise it to magnify faster after zoom starts. |
| Finger placement delay | 75 ms | Raise it if two-finger swipes fire before your third finger lands. |
| Maximum tap duration | 250 ms | Raise it to allow slower taps. |
| Swipe / pinch timeout | 800 ms | Raise it to allow more time to start a swipe, pinch, or spread. |

## How it works

Multi Magic Mouse runs locally in the macOS menu bar. The app uses Objective-C and C and requires no external server or third-party runtime.

```mermaid
flowchart TD
    Mouse[Magic Mouse] -->|Bluetooth| MT[macOS MultitouchSupport]
    MT -->|Touch frames| Recognizer[Identify swipe, tap, pinch, or spread]
    Recognizer -->|One-finger tap when enabled| Click[Left click at pointer]
    Recognizer -->|Multi-finger gesture| Lookup{Override for the frontmost app?}
    Lookup -->|Yes| App[Use app mapping]
    Lookup -->|No| Global[Use global mapping]
    App --> Action{Selected action}
    Global --> Action
    Action --> Open[Open an app, file, or folder]
    Action --> System[Send a system keyboard shortcut]
    Action --> Zoom[Send trackpad magnification events]
    Action --> Shortcut[Run an Apple Shortcut]
    Action --> Off[Off or unassigned: do nothing]
```

### Reading the touch surface

[Mouse.m](Sources/Mouse.m) loads Apple's private `MultitouchSupport.framework` and registers a callback for touch frames. Each frame describes the contacts on the mouse at a particular instant. The callback checks each contact's touch state and passes the active count, contact IDs, normalized X and Y positions, and frame timestamp to the recognizer.

### Recognizing a swipe

For a three-finger swipe to the right, [Swipe.c](Sources/Swipe.c) matches each contact to its starting position by ID. It checks how far the fingers moved together and whether each finger moved far enough to the right.

```text
    Start                End
  ╭─────────╮        ╭─────────╮
  │ ●       │        │       ● │
  │ ●       │   →    │       ● │
  │ ●       │        │       ● │
  ╰─────────╯        ╰─────────╯
```

| Recognition rule | Default threshold |
|---|---|
| Active fingers | 2, 3, or 4 |
| Time since the current finger count was reached | 75–800 ms |
| Average movement along the swipe axis | At least 12% of the touch surface's width or height |
| Movement of each finger in the swipe direction | At least 5.5% of the same dimension |
| Direction | Average movement along the swipe axis must be at least 1.6 times the perpendicular movement, using normalized coordinates |

The first 75 ms give additional fingers time to land. If another finger lands before recognition, the recognizer records fresh starting positions and restarts the timer. Once it recognizes a swipe or the finger count drops, it waits for all fingers to lift. This prevents a four-finger swipe from triggering a second action as you lift one finger.

### Taps, pinch, and spread

With the default settings, the recognizer uses the following thresholds.

- **Tap** with two, three, or four fingers. Land all fingers within 100 ms and lift them within 250 ms of the first touch. Keep movement within 0.04 normalized units. The action fires on the last lift, using the highest simultaneous finger count.
- **Pinch** by moving two fingers toward each other. **Spread** by moving them apart. Each finger must move at least 0.035 normalized units in opposing directions, and the distance between them must change by at least 0.12 units. The same 75–800 ms window applies as for swipes.

### Zooming web pages

1. Open the mouse menu and select **Editing → Choose application…**. Pick your browser, such as Safari.
2. Set **2 fingers · Pinch → Zoom Out** and **2 fingers · Spread → Zoom In**.
3. Bring a web page to the front and try each gesture. If prompted, allow Multi Magic Mouse in **System Settings → Privacy & Security → Accessibility** and retry.

Position the pointer over the page, spread to magnify, and pinch to return to normal size. You can reverse direction without lifting your fingers. Lifting ends the gesture. The browser controls how long the magnification stays visible. Repeat the setup for each browser you want to control.

Zoom uses experimental [Quartz gesture fields](https://github.com/noah-nuebling/mac-mouse-fix/discussions/366) to simulate a trackpad pinch. Support depends on the browser and macOS version. [Safari treats pinch magnification as temporary](https://support.apple.com/en-mide/guide/safari/ibrw1068/mac). **Test action** sends one magnification step. Use the physical gesture over a web page to test continuous zoom.

### Choosing and running an action

[Main.m](Sources/Main.m) looks up the frontmost app by bundle identifier when it receives a gesture. It checks that app's mapping first, then falls back to the global mapping. An explicit **Off** override stops the lookup. The app saves mappings locally in `NSUserDefaults`.

For example, you could configure these mappings. The named shortcuts in this example are automations you create in Apple Shortcuts.

| Gesture | All apps | Safari | VS Code |
|---|---|---|---|
| Two fingers left | Open Finder | Run “Open reading list” | Open project folder |
| Three fingers up | Control Center | Use default | Open Terminal |
| Four fingers down | Run “Start focus session” | Off | Use default |

The app uses `NSWorkspace` to open local items and launch named shortcuts through the `shortcuts://run-shortcut` URL scheme. For Control Center, Mission Control, and Spotlight, it uses `CGEvent` to send the corresponding keyboard shortcut.

## Limits and testing

The app observes touches alongside macOS. Native scrolling and system gestures may also fire. It monitors the first device with family ID 112 or 113 using the private MultitouchSupport framework. Other mouse revisions may use different IDs. The framework's availability, data layout and reported contact count need verification on each macOS and mouse combination.

Run `make test` on macOS or Linux to exercise the C recognizer with simulated frames. To verify four-finger support on a physical mouse, perform a four-finger tap and check that **Last gesture** shows **4 fingers · Tap**.

References for the [device families](https://deepwiki.com/sukolsak/jitouch/5.3-device-integration-and-callbacks), [touch layout](https://github.com/lauschue/Remotastic/blob/main/MultitouchSupport.h) and [Shortcuts URL scheme](https://support.apple.com/guide/shortcuts-mac/run-a-shortcut-from-a-url-apd624386f42/mac).

## Ideas for future versions

- Record custom keyboard shortcuts directly in the app.
- Recognize circular movements.
- Assign actions to different zones on the touch surface.
- Show live finger positions on a virtual mouse.
- Suppress conflicting native gestures where macOS permits it.
