# Multi Magic Mouse

A local macOS menu bar prototype with 12 configurable swipes. Use two, three, or four fingers to swipe left, right, up, or down.

## Try it on a Mac

Use macOS 13 or later with Xcode Command Line Tools installed. Connect the Magic Mouse over Bluetooth. From the project directory run `make run`. This builds and ad-hoc signs `build/MultiMagicMouse.app`.

1. Click the mouse icon in the menu bar. All gestures start off. If needed, choose **Rescan devices** after connecting or waking the mouse.
2. Place two fingers on the mouse. Check the number beside the icon, swipe together, then lift all fingers. Reopen the menu to check **Last swipe**. Repeat with three and four fingers to see how many contacts the hardware reports.
3. Under **Editing · All apps**, leave **All apps** selected to change global defaults. Choose **3 fingers · Up** and then **Control Center**. Use **Test action** in the same submenu to try it. Allow Accessibility access in System Settings → Privacy & Security when prompted, then retry. The system actions send Fn-C, Control-Up or Command-Space and depend on macOS keyboard settings.
4. To customize one app, use **Editing → Choose application…**, pick the app, then assign a gesture. The editing selection only controls which settings you change. During use the frontmost app determines the active mappings. **Off** disables a default in that app. **Use default** removes the override.
5. For custom automation, create a shortcut in Apple Shortcuts and select **Run Shortcut…** with its exact name. For example, a shortcut can open several work apps together. **Open app, file or folder…** stores a local path. Reassign it if the item moves.

Mappings persist in user defaults. **Pause actions** keeps the contact display and recognition active for testing until resumed or relaunched.

## Limits and testing

The app observes touches alongside macOS. Native scrolling and system gestures may also fire. It monitors the first device with family ID 112 or 113 using the private MultitouchSupport framework. Other mouse revisions may use different IDs. The framework's availability, data layout and reported contact count need verification on each macOS and mouse combination.

Run `make test` on macOS or Linux to exercise the C recognizer with simulated frames. The thresholds in Sources/Swipe.c use normalized surface coordinates. Move together by at least 12% of the relevant axis within 0.8 seconds. Lift all fingers between gestures.

References for the [device families](https://deepwiki.com/sukolsak/jitouch/5.3-device-integration-and-callbacks), [touch layout](https://github.com/lauschue/Remotastic/blob/main/MultitouchSupport.h) and [Shortcuts URL scheme](https://support.apple.com/guide/shortcuts-mac/run-a-shortcut-from-a-url-apd624386f42/mac).
