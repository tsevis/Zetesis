# Phase 2: nothing is lost (first part)

Built on the Swift engine. Measured on the owner's Mac on 2026-12-30, on copies only. No screen was measured here, so no Hz.

## What it does

- **Safety copies** (`EngineSwift/SafetyCopies.swift`). The topics and the choices the app keeps are copied to
  `Backups/<library>/Choices` in the app's support folder: when a library opens and when an update ends, if they changed.
  All of the last week stay, one a day for a month, one a month after that. Settings can go back to any of them; what is
  there at that moment is kept first. The password of the private collection is never changed by going back. Damaged or
  missing topics come back by themselves at the next update, and the damaged file is set aside.
- **The index** (`EngineSwift/IndexCare.swift`). Once a week a clone of it is looked through (`quick_check`) and kept if
  sound. A damaged index is replaced by that copy, with its page vectors, and then brought up to date. Before a change of
  its form the old one is kept. On APFS the clone takes room only for what changed since; after a full rebuild that is
  all of it, until the next check.
- **Strain** (`EngineSwift/Strain.swift`). Recognition and meaning wait while the Mac is hot, in Low Power Mode or
  critically short of memory. They look again every minute.
- **Recovery.** An engine that crashes is started once more; a search whose `llama-server` died is asked once more; a
  full disk has its own message.

## Measured on a copy of the real index (582 052 pages, 517 340 vectors)

| | |
|---|---|
| check of the sound index | 29.9 s |
| 50 pages of the file damaged: found in | 0.61 s |
| the kept copy put in its place | 0.07 s, all pages and vectors there |

## Damage done on purpose (made-up books, optimised engine)

| Trial | Outcome |
|---|---|
| engine killed more than 100 times (`kill -9`) in five libraries, books added and changed in between | every index sound, no book missing, no old text |
| the library's disk pulled out in the middle | update stops, index keeps its 401 books, goes on when the disk is back |
| the Mac's disk full | stops with its own message, 61 books before; with room again 201 of 201 |
| PDFs: noise, cut short, empty, beside a good one | the good one is read, the others are listed with 0 pages |
| damaged index, with and without a copy; damaged topics | mended (`EngineSwiftTests/SafetyTests.swift`) |
| engine stopped and continued three times, 4 s each (in place of sleep) | finishes, 201 of 201 books |

The first rounds found old text in the index for one or two books of 900. Two older faults, now mended:

- a file that changed while it was being read was noted as read in its new form
  (`testABookThatChangesWhileItIsReadIsReadAgain`);
- an engine killed between a new book's text and the note of what it was read from left a text that the next update
  trusted (`testATextLeftWithoutItsNoteIsNotTrusted`).

Still so, as in the Python engine: a book counts as changed by the size of its files. A change that leaves the size the
same is not noticed.

Not tried: a real sleep of the Mac, real heat, the app itself with its Settings on screen.

## Judgements

- **XPC: no.** The engine and `llama-server` are processes of their own already. What was missing was to begin again after
  a crash, and that is there now.
- **Python** remains only for the Piper voices.
- **Economy cores:** tried in Phase 0 (`PRIO_DARWIN_BG`): recognition went from 9–14 s to 38–224 s. The long work runs at
  nice 10 instead.

## Search by meaning: llama-server or Core ML

Measured on 2026-12-30: M1 Ultra, 128 GB, macOS 27.2.1, llama-server 486, coremltools 9.0. Both run bge-m3. The Core ML
model was made from the 16-bit GGUF that Ollama had on this Mac (nothing was downloaded), in the Neural Engine's layout,
in two parts because macOS 27 is reported to take no part above 1 GiB there. Scripts: `Zetesis-workshop/meaning`.

**One question** (50 questions, 36 of them Greek, 3 rounds; Core ML takes 64 tokens at most, the longest question had 25)

| | median | p95 | ready after | memory of the process | file |
|---|---|---|---|---|---|
| llama-server, Metal, 8-bit (today) | 16 ms | 18–22 ms | 1.0 s | 113 MB | 0.6 GB |
| Core ML, Neural Engine, 16-bit | 15.5 ms | 16 ms | 0.1 s; 8 s when macOS has not kept its prepared copy | 25 MB | 1.1 GB |
| Core ML, GPU, 16-bit | 26 ms | 29 ms | 0.3 s | 61–562 MB | 1.1 GB |
| Core ML, processor, 16-bit | 20 ms | 21 ms | 0.01 s | 14–22 MB | 1.1 GB |

The memory is what the process is charged for (`footprint`). The model's own file, mapped by both, is not in it, nor what
the Neural Engine holds. Energy was not measured. In llama-server a very long question takes more: 7.9 GB for one of
3 900 words.

**The same results?** The nearest of the 517 340 real pages, against today's 8-bit model:

| | Greek: first page the same | Greek: of the 20 nearest | Greek: of the pages shown | other languages: 20 nearest |
|---|---|---|---|---|
| llama-server, 16-bit | 97 % | 96.2 % | 92.6 % | 98.9 % |
| Core ML, Neural Engine, 16-bit | 97 % | 96.1 % | 92.4 % | 98.6 % |
| Core ML, Neural Engine, 8-bit | 100 % | 94.2 % | 89.3 % | 96.8 % |

So Core ML itself changes next to nothing: what differs is 16 bits against 8. On 105 Greek passages its vectors are within
0.9998 of the 16-bit llama-server. But the results are not identical to today's.

**Pages for the index.** Core ML takes texts of one fixed length. At 512 tokens the Neural Engine does 10.5 pages a second
and llama-server 14–22 of whole pages, in batches. 42 of the 200 pages were longer than 512 and would be cut (down to 0.74 of the same vector).

**Judgement: llama-server stays.** Core ML would save about 90 MB and the first second. It would cost a model twice as
large, a tokenizer of our own, slower describing of pages, waits of 8 to 16 s whenever macOS prepares the model again,
and results that are not quite the same. Worth another look if Zetesis is ever to work without `brew install llama.cpp`.

Seen on the way: of the library's 517 340 described pages only 12 have a fifth or more of Greek letters in the part that is read
(their first 2 000 letters). Greek
matters in the questions, which find pages in other languages. The Greek passages above came from the owner's own
documents, read on this Mac only.

## Updates while the app is closed: SMAppService

- **One item for macOS** (`LaunchAgents/com.tsevis.zetesis.updates.plist`, inside the app, registered by
  `BackgroundAgent`). System Settings lists it under Zetesis's own name, in Login Items & Extensions. When macOS or the
  person does not allow it, Settings says so and opens that page.
- **What it runs** (`zetesis-engine keep-watch`, `EngineSwift/LibraryWatch.swift`). The file inside the app is signed and
  cannot name a person's folders, so launchd can no longer watch them. This program does: it sleeps, and starts an update
  when something in a library changes, when its disk is back, and once an hour. One update at a time, the library that
  waits longest first. In a trial it was charged 3.5 MB and 0.08 s of processor in two minutes.
- **Its libraries** are noted in `Updates/<library>.json` in the app's support folder. Only the choices the app may make
  are read from there.
- **While a library is open in the app** the watch leaves it alone and stops an update of its own (`app.lock`). A change
  the app did not get to is seen to after it closes.
- **The older agents** (one per library, versions up to 1.15.0) are taken over, and removed once macOS allows the new one.
- **No update is left behind**: it ends with the watch, even one that crashes. The watch ends when the app is replaced, and
  macOS starts the new one's.

Better than before: a book added deep inside the library is seen at once, not within the hour. Different: with two
libraries, a long update of one keeps the other waiting.

Tried with the real engine on a made-up library, and in `EngineSwiftTests/BackgroundUpdatesTests.swift`. **Not tried** when this was written: the
registration itself (`SMAppService.register`), the page in System Settings, the start at login, and whether macOS asks again
for the external disk. They need the signed app in `/Applications`.
