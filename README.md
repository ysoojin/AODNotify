# AODNotify

AODNotify displays notification app icons on the stock iOS lock screen and Always-On Display after a configurable delay. Tapping an icon invokes the matched stock notification's default action, with authentication and app routing handled by iOS.

## Compatibility

- iOS 17.0, Dopamine RootHide (iPhone 14 Pro Max was used for the v0.2.13 device test)
- Package: `com.ysoojin.aodnotify`

## Settings

Settings → AODNotify: enable, hide banners, open app on icon tap, horizontal and vertical position, icon size, spacing, and display delay.

## Version 1.0.0

First regular release based on the user-confirmed app-opening behavior in v0.2.13. Removes diagnostic controls, test mode, and diagnostic hooks and logging. Retains the existing icon and notification action path and preference domain. The cleaned build needs device confirmation; the earlier v0.2.13 release remains available for rollback. No direct unlock API is used.
