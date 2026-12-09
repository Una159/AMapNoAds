# Host UI evidence (17.06.0)

Local analysis of the supplied AMapiPhone Mach-O executable (arm64, 188574464 bytes; LC_ENCRYPTION_INFO_64 cryptid=0). Parsed chained pointer format 6, Objective-C class list and method encodings: 13,569 class entries. No host binary or extracted private resources are distributed.

| Class | Confirmed method | Encoding |
|---|---|---|
| AJXContainerView | getElementLine | `@16@0:8` |
| AJXContainerView | getElementCssClassName | `@16@0:8` |
| AJXImageView | getElementLine | `@16@0:8` |
| AJXImageView | getElementCssClassName | `@16@0:8` |
| AJXImageView | loadSuccess:loadInfo: | `v28@0:8B16@20` |
| AJXAnimatedImageView | didMoveToWindow | `v16@0:8` |

Class hierarchy: AJXContainerView → AJXImageView → AJXAnimatedImageView → UIImageView. The earlier auto picker rejected UIImageView subclasses, inadvertently rejecting AJX containers. New picker explicitly includes business containers subject to existing size/page checks; image mode avoids non-leaf AJX containers. Source fingerprints continue to hash only source line and CSS class, not user data or image URL. The new fingerprint schema matches independently of legacy fingerprints; rules are not reset. Image lifecycle hooks require exact runtime signatures and host version, and schedule coalesced rescans only when rules exist. No unconditional removal of unknown business views. Weather/limit-route share WINWeatherLimitView; not automatically removing that combined class avoids removing restriction information.

Runtime verification needed: existing rules and new image/block rules across tab switches, image reloads and restoration; successful build does not certify host behavior.
