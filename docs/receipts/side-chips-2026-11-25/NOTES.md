# Which side answered, on Android (25 Nov 2026)

Android showed the side chip (On this device / In the cloud) only after Try it. It now shows it, with the same words
and component, where the web does.

| Screen | When, and where |
| --- | --- |
| Add a thing | After a photo or label read, under the read button |
| Hours | After a read that named something, under the read button |
| Add a bill | After a read bill, above the fields |
| Cut list | On each line the model worded, under its name |
| Meter log | After a photo reading, above the list of readings |
| Note | Under the subject, when the model worded it |
| Rates | On each card read on this phone, under its topic |

Tests: `ReadSideChipTest.kt`, one case per screen at 320 and 390 dp, light and dark, 200% text; all 10 failed first.
Picture: `android-chips.png`.
