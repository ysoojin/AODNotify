# AODNotify

AODNotify displays notification app icons only on the Always-On Display after a configurable delay. Waking to the normal lock screen restores the stock notification banners without requiring an icon tap. Tapping an icon invokes the matched stock notification's default action, with authentication and app routing handled by iOS.

## Compatibility

- iOS 17.0, Dopamine RootHide (iPhone 14 Pro Max was used for the v0.2.13 device test)
- Package: `com.ysoojin.aodnotify`

## Settings

Settings → AODNotify: enable, hide banners, open app on icon tap, horizontal and vertical position, icon size, spacing, and display delay.

## Version 1.0.2

After invoking an icon's stock notification action and observing the cover sheet depart, exclude the already tracked requests for that app from the tweak's icon and banner presentation. Other apps retain normal interactive stock notification banners on the awake lock screen. New request identifiers remain eligible, and no stock notification is deleted by the tweak. An unconfirmed opening is discarded when returning to AOD or after 15 seconds. A brief wake transition grace period allows an in-flight icon tap to finish. Requires device testing, including authentication cancellation and notification-cell reuse.

## Version 1.0.1

Show icons only in the AOD backlight state. Restore stock notification cell visibility as soon as the display leaves AOD, cancel delayed icon-hiding work, and retain pending notifications so icons can return on the next AOD entry. The existing stock icon action is unchanged. If the backlight hook is unavailable, leave native notifications visible. Requires iOS 17.0 device confirmation of the private backlight-state mapping and transition callback.

## Version 1.0.0

First regular release based on the user-confirmed app-opening behavior in v0.2.13. Removes diagnostic controls, test mode, and diagnostic hooks and logging. Retains the existing icon and notification action path and preference domain. The cleaned build needs device confirmation; the earlier v0.2.13 release remains available for rollback. No direct unlock API is used.
