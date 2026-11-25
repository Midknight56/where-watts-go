# Release app walk, Android (25 Nov 2026)

Signed release APK (version 0.1.0, code 1, not debuggable) on an emulator at 1080 x 2400 in airplane mode (a ping
answers "Network is unreachable"). No cloud call. Not a real phone.

| Walk | Steps passed | Crash or ANR lines |
| --- | --- | --- |
| Main 7968150 | found the Read label fault below | 0 |
| With the fix | 15 of 15 | 0 |

Steps: tour, setup, add a thing (0.4 kWh a day), add a bill, split (11.88 kWh), cut list, meter reading, note to the
provider, no model screen, Read label with cloud help off, rates with cloud help off, cloud help on with no signal,
the waiting count, kept after the app was closed, delete my data.

Fault found and fixed (pictures `before-read-label.png` and `after-read-label.png`): with nothing that can read a
label, "Read label" seemed to do nothing. Its message sat under the whole form, off the screen. It now shows under the
button, as on the web.

New check: every drawn text is measured against what is behind it. WWG screens had no faint text. Two unused colour
names (success and warning) pointed at chip fill colours, 1.01 to 1.23 to 1 as words; they are words colours now.
