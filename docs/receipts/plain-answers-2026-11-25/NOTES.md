# Model answers shown as plain text (25 Nov 2026)

A phone model writes marks ("**Circle**"), and screens drew them. The marks now go where each answer comes in, on the
web and Android. The person's own words, and quotes checked against them or a pasted schedule, are never changed.

| Place | Where |
| --- | --- |
| Model screen, Try it (device and cloud) | On device model |
| Label photo words | Add a thing |
| Hours: the thing names | Hours |
| Photo bill quotes | Bills |
| Cut list lines | Cut list |
| Note to the provider (subject and body) | Note |

Not changed: typed label facts, pasted bill quotes and rate quotes (checked word for word against the person's text),
and the meter reading (its answer shape allows digits only). Tests (each failed on the old code): web
`model-words.test.ts` and `plain-answer.spec.ts`, Android `ModelWordsTest.kt`. Picture: `try-it-before-after.png`.
