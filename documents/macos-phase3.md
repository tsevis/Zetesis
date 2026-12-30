# Phase 3: Zetesis everywhere on the Mac (30 December 2026)

## What there is
- **Spotlight** (`Zetesis/Everywhere/SpotlightIndex.swift`, `SpotlightDesk.swift`, `Model/SpotlightPlan.swift`): each book with its
  title, author, topic, tags, and what was written in its notes. Only what changed is handed over. A switch in Settings, on at first.
  Papers are among the books. Not every page: the index has more than half a million, and Zetesis searches them better.
- **Private books** never reach Spotlight or Shortcuts, not even while they are open. A book made private is taken out at once, before the
  app may quit. If the private collection cannot be read, nothing is handed over. No phrase for Siri names a book, since Siri keeps those.
- **Shortcuts and Siri** (`BookIntents.swift`): Search My Books, Open Book (at a page), New Books. The ready schemas for books need
  macOS 27; these work from 15.
- **Services**: words chosen in any program, Search in Zetesis.
- **Addresses**: `zetesis://book` with a page and `zetesis://search`. Copy Link on a book, on a page that was found, and in the reader.
- **Out to other programs**: Share, and the cover in the right column is dragged out as the file.

## Tried
`SpotlightPlanTests`, `SiblingTests`. `SpotlightIndex` was also run against the real Spotlight with made-up books: handed over, nothing
repeated, hidden at once, another library, a lost record, forgotten. 
The installed trial was then tried on the owner's Mac (30 December 2026). Sound: books and pictures, 2331 books handed to Spotlight, an address
opens the right book at the right page, an unknown one is refused, the link button, the Service searches when it is called, a dragged cover
gives an exact copy and never the file of the library. Found and mended, then seen to work in the second trial: the link could not be pasted as text; the copy
was called after its kind; the Service was not in the menu (`NSRequiredContext` was missing); the message
about an unknown book stayed after the next one opened. **Open:** many built copies of Zetesis on this Mac claim `zetesis://`. With Zetesis closed, an address opened
an old copy made for a film (1.2.1), which wrote its own scripts over the shared `Engine` folder; they were put back. The owner then had macOS
set to open `zetesis://` with `com.tsevis.zetesis`, which shuts the film's copy out. Other built copies share that identifier; macOS names
the one in /Applications, asked while it was running. Not tried: the search field of Spotlight, Shortcuts, a private book of the owner (there is none).

## Left out, and why
- **A button of our own for dictation**: the Mac's dictation is meant to work in any text field. Our own would need the microphone's
  permission and perhaps a download from Apple.
- **Widgets, notifications, Focus**: only those the owner will use; to be asked.

# Phase 4: a trial of answers over found pages

12 questions with a known answer on a page of the library, in English and Greek, each also asked with that page taken away: 48 to a model.
Five pages a question, everything on this Mac. Some questions could still be answered from other pages; those answers count as right.

| Model and way | Right, page there | Invented, page away | Memory |
|---|---|---|---|
| Krikri 8B, names the page | 24 of 24 (3 named a wrong page) | 5 of 24 | 18 GB |
| Krikri 8B, must quote the page | 20 of 24 | 8 of 24 | 15 GB |
| Qwen3.6 35B, must quote the page | 20 of 24 | 0 of 24 | 31 GB |

Qwen's four misses were two broken answers and two right ones that the check of the quotation refused. Gemma 4 12B was stopped unfinished.
The Mac was busy with other work, so no speeds are given beyond this: an answer alone took 7 to 10 seconds.
**Nothing went into the app.** Krikri invents. Qwen is good enough to go on with, on only 12 questions, but heavy, and answering is what
AnaZetesis is for: the owner decides.

# Phase 5: begun

- Return opens the chosen book on the shelves.
- VoiceOver: the author with the title, what is chosen, Read as an action; covers of the shop window, duplicates and page images can be pressed;
  the galaxy says which book is chosen.
- Increase Contrast: a stronger red. Reduce Transparency: the system's materials follow it by themselves.
- Left: the controls of macOS 27 in the rooms, and before and after pictures by day and night. They need the owner's eye.
