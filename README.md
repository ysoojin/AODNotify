# AODNotify

AODNotify displays notification app icons only on the Always-On Display after a configurable delay. Waking to the normal lock screen restores the stock notification banners without requiring an icon tap. Tapping an icon invokes the matched stock notification's default action, with authentication and app routing handled by iOS.

## Compatibility

- iOS 17.0, Dopamine RootHide (iPhone 14 Pro Max was used for the v0.2.13 device test)
- Package: `com.ysoojin.aodnotify`

## Settings

Settings → AODNotify: enable, hide banners, open app on icon tap, horizontal and vertical position, icon size, spacing, and display delay.

## Version 1.0.1

Show icons only in the AOD backlight state. Restore stock notification cell visibility as soon as the display leaves AOD, cancel delayed icon-hiding work, and retain pending notifications so icons can return on the next AOD entry. The existing stock icon action is unchanged. If the backlight hook is unavailable, leave native notifications visible. Requires iOS 17.0 device confirmation of the private backlight-state mapping and transition callback.

## Version 1.0.0

First regular release based on the user-confirmed app-opening behavior in v0.2.13. Removes diagnostic controls, test mode, and diagnostic hooks and logging. Retains the existing icon and notification action path and preference domain. The cleaned build needs device confirmation; the earlier v0.2.13 release remains available for rollback. No direct unlock API is used.
