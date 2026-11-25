# iPhone source chip report

The iPhone uses the existing source chip and the answer’s reported side. It shows “On this device”, “In the cloud”, or “Source not reported” when the model returned a usable result without a reported side.

| Screen | Placement and visibility |
| --- | --- |
| S04 Add a thing | After the read messages and above the thing form. Photo recognition needs usable label text. The text read needs at least one accepted quote. Typed and typical choices start without a chip. |
| S06 Hours | Below the read button and before the suggestions. A match or a suggestion that needs a choice shows the chip. Manual sliders start without one. |
| S07 Add a bill | After the read messages and above the bill fields. A successful pasted bill read shows the chip. Direct entry starts without one. |
| S09 Cut list | Under the thing name in each card that uses filled model wording. Built in wording has no chip. |
| S10 Meter | After the meter fields and read messages. A validated photo reading shows the chip until the value is edited or the entry closes. |
| S12 Provider note | Between the subject and body when the note uses a filled model draft. Built in wording has no chip. |
| S13 Rate cards | Between the topic and quote on each card produced by a completed job with source metadata. Older jobs and cards remain readable. |

## Red run

The 8 SideChipTests ran on sim ios3-iPhone17 with the app files at 6604902 (tests kept). 8 of 8 failed, each at its
chip check. A first red run had the bill case pass: the bill form has a section titled "On this device" (key
`device_form`), and the test matched those words. The chip now carries the test id `source.chip`, and the tests look
for the id and the words together, so the bill case fails on the old code too.

## Green run

8 of 8 passed in light. 8 of 8 passed in dark (simulator booted, appearance read back as dark before the run).

## Pictures

With `PICS` set, each case saves the screen after its read, before and after, at SE and iPhone 17 size, light and
dark: `docs/receipts/ios-wwg-side-chip/`.
