# Zetesis Manual

Version 1.4.1, macOS 15 or later. Free and open source under the MIT License.

Zetesis searches inside every book of a folder you choose. This manual follows the order in which you
meet things: the first launch, searching, reading and writing notes, the shelves, topics and their carts, duplicates, the
galaxy, AnaZetesis, and the settings. What the app is made of, and how to build it, is in the [README](README.md).

**New in version 1.4**

- **[The cart](#9-topics).** Under a topic's shelves stands a librarian's cart with the books of other topics
  that belong there: put one on the shelf, send it back, or take the whole cart. Choosing a few books brings
  a cart of the books most like them.
- **[The reading room](#6-the-reading-room).** The reader is now a room with only the book in it: one page, two
  facing pages or a scrolling column, with a place out of focus round them and its choices a click away.
- **[Notes](#7-notes).** Mark words, underline them and stick notes on a page. They are written into the PDF, so
  Acrobat and Preview show them, and the books that have notes wear a yellow slip on the shelves.
- **[The rack of duplicates](#12-duplicates).** The copies of each book stand together, with a balloon that
  compares the files and a ribbon on the one to keep.
- **[The galaxy](#13-the-galaxy).** The whole library as a night sky, flat or in depth, with everything that
  ties one book to another, and the covers when you come near.

## Contents

1. [First launch](#1-first-launch)
2. [The window](#2-the-window)
3. [Searching](#3-searching)
4. [Searching by meaning](#4-searching-by-meaning)
5. [A book and its pages](#5-a-book-and-its-pages)
6. [The reading room](#6-the-reading-room)
7. [Notes](#7-notes)
8. [The shelves](#8-the-shelves)
9. [Topics](#9-topics)
10. [Suggestions](#10-suggestions)
11. [My Library](#11-my-library)
12. [Duplicates](#12-duplicates)
13. [The galaxy](#13-the-galaxy)
14. [AnaZetesis](#14-anazetesis)
15. [Adding books](#15-adding-books)
16. [Scanned books](#16-scanned-books)
17. [Settings](#17-settings)
18. [Keyboard and pointer](#18-keyboard-and-pointer)
19. [When something is wrong](#19-when-something-is-wrong)
20. [Where things are kept](#20-where-things-are-kept)

## 1. First launch

Zetesis opens with a guide:

1. Add the folders that hold your books, with **Add Folder…** or by dragging them from Finder. Any folder will
   do, a Calibre library included, and subfolders are read too.
2. See how many books were found and in which formats.
3. Press **Build My Library**. While the books are read, the guide shows how topics work and what you can do.

You can close the guide at any time after that; reading goes on. **Help → Zetesis Guide** opens it again.

Zetesis reads PDF, EPUB, Word, RTF, OpenDocument, plain text, and folders of Markdown with images. DjVu books need
djvulibre, from [Homebrew](https://brew.sh): `brew install djvulibre`. For other formats see
[Adding books](#15-adding-books).

Zetesis does not move or rename your books, and changes one only to write the [notes](#7-notes) you make in
it. Apart from those it writes inside the folder only if you ask for topic
folders ([Settings](#17-settings)), or if an earlier version on this Mac kept the library's data in a `_SEARCH` folder inside it, which it goes
on using. A `_SEARCH` folder that came with a library from somewhere else is left alone.

The first indexing of a large library takes a while. After that only new and changed books are read.

## 2. The window

- **The sidebar** holds the whole library, the recent books, the books sorted automatically, the
  [duplicates](#12-duplicates), the [galaxy](#13-the-galaxy), the suggestions, My Library, and your topics. During a search the numbers beside them count the books that match.
  At its foot you see what Zetesis is doing, or when the index was last brought up to date.
- **The middle** holds the books: a list, or the shelves.
- **The right** shows the chosen book.

In the toolbar:

| Control | What it does |
|---|---|
| **List / Shelves** | Shows the books as a list or on shelves |
| **✨ magnifier** | Adds meaning to the search; there only when search by meaning is ready |
| **Relevance, Matches, Title, Date added** | The order of the books |
| **Export** | Saves every book of the search, with its best passages, as one file (see [Searching](#3-searching)) |
| **AnaZetesis** | Opens [AnaZetesis](#14-anazetesis); during a search, asks it the words of the search |
| **Round arrow** (⌘R) | Looks for new books now |

## 3. Searching

Type in the search field. Results arrive while you type, from two letters on.

![Searching for "acanthus" in the list: the books that have the word, and the chosen book's matching pages](documents/screenshots/search.jpg)

| You type | You find |
|---|---|
| `acanthus scroll` | pages with both words |
| `"acanthus scroll"` | pages with the exact phrase |
| `geom*` | words that begin with *geom* |
| `mosaic OR tessera` | pages with either word |
| `mosaic -roman` | pages with the first word and without the second |

Accents and capitals make no difference: `μαιανδρος` finds *μαίανδρος*.

Books whose title, author, topic or tags match come first. Under them come the books that have the words
inside, each with the number of matching pages and its two best passages. Choose a topic in the sidebar to
see only its books; the search stays.

**Saving a search.** The **Export** menu in the toolbar saves every book of the search, with its best passages,
as one file, and Finder shows it when it is written.

| Format | What it is for |
|---|---|
| **PDF…** (⌘E) | To read or print |
| **Web Page…** | To read in a browser |
| **Markdown…** | For other programs. It does not say where your books are, unless you tick **Keep the links to the books on this Mac** in the save panel |
| **JSON…** | For other programs. It names each book's files on this Mac, so look before you pass it on |

## 4. Searching by meaning

Search by meaning finds pages about what you describe, even when they use other words or another language.
A question in Greek finds English pages.

It needs two things that the app does not download by itself:

```bash
brew install llama.cpp
hf download ggml-org/bge-m3-Q8_0-GGUF bge-m3-q8_0.gguf
```

Then switch on **Settings → Search by Meaning → Prepare search by meaning**. Every page is read once, in the background, newest
books first. A large library takes hours, but each book can be searched as soon as it is done.

Press the ✨ magnifier and describe what you are looking for. Books with your exact words keep their
highlighted passages; books found only by meaning list their **Nearest Pages by Meaning**.

## 5. A book and its pages

Choose a book to see its cover, its topic and its files. **Read** opens it in Zetesis, **Preview** in your
PDF app, **Finder** shows the file, and **md Folder** opens its Markdown folder when it has one.

During a search, every matching page is listed with its passage. Click a page number, or double-click the
passage, to open the reader there. Without a search you see **Similar Books** instead. A book that researches
of [AnaZetesis](#14-anazetesis) quote lists them under **Quoted in … researches**.

![The reader, open at a matching page: the word marked on the page, and the other matching pages listed at the left](documents/screenshots/reader.jpg)

In the reader the words are highlighted, and all the other matching pages are listed at the left. A book
without a PDF shows the text of the page. The reader is a room of its own, the
[reading room](#6-the-reading-room), and what you write there are the book's [notes](#7-notes).

## 6. The reading room

The reader is a room with nothing in it but the book: the pages take nearly the whole
window, and round them stands a place seen out of focus. The slip at the foot names the book and the page, and
its arrows turn the pages; so do the left and right arrow keys and the space bar. To go straight to a page,
click the page number on the slip (or press ⌥⌘G), type the page and press Return; Esc leaves you where you were.
A number past the end of the book goes to its last page.

![The reading room: two facing pages of a book, a plate and its text, with an evening room out of focus round them](documents/screenshots/reading-room.jpg)

Click the margin, anywhere beside the pages, for the room's choices:

- **Pages**: one page at a time, two facing pages as the open book shows them (the cover stands alone), or
  all the pages scrolling in one column, as wide as the room.
- **Round the Book**: a library, a beach, a room by a window, an evening by lamplight, a garden, plain
  linen, or a picture of your own, which Zetesis only reads and shows out of focus.
- **Margin**: how much of the place shows round the pages.
- **Full Screen**, **Pages Found** to show or put away the list of matching pages, **Open in Acrobat** and
  **Show in Finder**.

The choices are kept for the next book. Click the margin again, or press Esc, to put the card away.

![The room's choices, after a click on the margin: one page, two pages or scroll, the places round the book, and the width of the margin](documents/screenshots/reading-room-choices.jpg)

A book opens in the reading room from **Read** on its page, from a page number of a search, with a double
click on the shelves or in the [galaxy](#13-the-galaxy). It opens in a window of its own.

## 7. Notes

In the [reading room](#6-the-reading-room) you can write in a book, as with a pencil and a pad of yellow slips.

- **Mark words.** Choose some words and the markers come up beside them: four colours, an underline, and
  a marker with a pencil, which marks the words and opens a slip to write a note about them.
- **Stick a note.** The slip with a plus, at the foot of the room, sticks a note where you next click the
  page. One left empty comes off again.
- **Open a note.** Click a mark or a note to read it, write on it, change its colour or take it off the page.
  Notes made in Acrobat or Preview open the same way.
- **All the notes.** The list at the foot of the room counts the book's notes and shows them in a slip at
  the side; click one to go to it.

![A few lines chosen on a page, with the markers beside them: four colours, the underline and the marker with a note](documents/screenshots/notes.jpg)

![The same lines marked in yellow, with the note about them on its slip: the words marked, the note, the colours, the bin and Done](documents/screenshots/note.jpg)

The notes are written **into the book's PDF**, as Acrobat writes them, so every other reader shows them too.
This is the one thing Zetesis ever writes in a book. It writes the new file beside the old one, reads it back,
and only then puts it in its place, a moment after you stop writing and again when the window closes. A file
that is protected, or that stands where nothing can be written, can only be read: the tools are dimmed.

On the shelves a book with notes wears a slip of yellow paper on its cover, or a yellow tab on its spine,
whoever made the notes. The books are looked through as they come into view, so the slips appear a moment
after the covers.

![On the shelves, the book that has the note wears a slip of yellow paper on its cover](documents/screenshots/note-shelf.jpg)

A note changes the book's file, so Zetesis tells its index that only notes were added: the book is not read
again, and what a search finds in it stays as it was.

## 8. The shelves

Choose **Shelves** in the toolbar. One slider, at the bottom right, sets how far you stand from the books.

**Far away: the wall.** The whole library in small covers, topic by topic, in the order of the colours.

![The library as a wall of covers](documents/screenshots/shelves-wall.jpg)

**Nearer: the spines.** A book is as thick as it has pages, and takes its colour from its cover.

![Books on shelves, showing their spines](documents/screenshots/shelves.jpg)

**Nearest: the covers,** facing out, in proportion to the size of their pages.

![Books on shelves, showing their covers](documents/screenshots/shelves-covers.jpg)

**Searching on the shelves.** While you see spines, up to 24 books, those with the most matching pages, turn
to show their covers, with the number of pages on each. Other matches stay bright; everything else fades,
and on long shelves closes up to bring the matches together.

![A search on the shelves: matching books turn to show their covers](documents/screenshots/shelves-search.jpg)

With the books:

- **Point** at a book to see its title, author and topic in the bar below.
- **Click** to open it beside the shelves. ⌘-click to choose several.
- **Double-click** to read it.
- **Drag** across it to leaf through it (see below).
- **⌥-drag** it onto a topic in the sidebar to file it.
- **Right-click** to read it, open it in Acrobat or move it to a topic.

**Leafing through.** Press on a book on the shelf and drag sideways: it opens where it stands and its pages turn
with the pointer. Drag back to turn them back. They are taken from the whole book, from beginning to end; during
a search they are the pages that match. The bar below shows the page. The book stays open when you let go: drag
across it to go on, or click a page to read from there. Esc, or a click elsewhere, puts it back. Bring the
shelves nearer to see the pages larger.

In **All Books** the books stand by topic. Order them by matches or by date added and they stand in one
line instead.

The first time you open the shelves, Zetesis makes the covers in the background, beginning with the books on
screen; the bar at the bottom counts them. They are made once. The cover is looked for in the first four
pages of the PDF. A bare binding gets its title stamped on it, and a book without a picture gets a cloth one.

## 9. Topics

A new book gets its topic from the other books in its folder, or from the books most like it, when they
clearly agree. Otherwise it stays unsorted and waits in [Suggestions](#10-suggestions). Topics given
automatically are marked ✨ until you confirm or change them.

| To | Do this |
|---|---|
| Make a topic | Press **+** beside *Topics* |
| File books | Drag them from the list onto a topic, ⌥-drag them from the shelves, or right-click them; in the list, ⌘- or ⇧-click chooses several |
| Change one book's topic | Click the topic in the book's page |
| Confirm an automatic topic | Click the topic, then **Correct, Keep It** |
| Rename, merge or remove a topic | Point at it and press **…**, or right-click it |

Giving a topic the name of another one joins the two. Before a topic is removed you see where each of its
books would go. **⌘Z** undoes any of these. Your files stay where they are.

**The cart.** Under a topic's books stands a cart, as a librarian leaves one by a shelf: on it wait the books
of other topics that are like this one's. Point at a book and press **+** to put it on the shelf, or **↩** when
it is not for this shelf; it is not brought again. The cart is as long as its books need. Point at its
handle, at the right end, and **Put All on the Shelf** comes out: it takes the whole cart, and those books
stay marked ✨. The same is in the cart's **…** menu. A click on a book shows it, and it can be dragged onto
any topic. The number beside a topic in the sidebar says how many books wait on its cart.

![A topic's shelves with its cart at the foot of the window: the books of other topics that are like this one's, waiting to be put on the shelf](documents/screenshots/cart.jpg)

A topic is known by the books you filed under it yourself: the more of them, the better its cart. Only
unsorted books and books marked ✨ are brought. To see books you filed elsewhere as well, press **…** on the
cart and choose **Also Books I Filed Myself**; they carry a pin and are never moved with the rest. A cart
left empty rolls away; the same choice, and **Bring Back the Books I Sent Away**, are then in the topic's
menu in the sidebar.

**Books like these.** Choose two or three books and a cart appears under them with the books most like them.
Press **+** on those that belong, or point at the cart's handle for **Select All**, then **Move to Topic**
and **New Topic…**: a topic gathered from a handful of books.

## 10. Suggestions

Suggestions gathers what Zetesis would change. Nothing happens until you say so.

- **On the Carts**: every topic's [cart](#9-topics) that holds books, with the first of them. **Show the
  Shelf** goes to the topic, **Put All on the Shelf** empties the cart onto it.
- **Could Be Topics**: books of one topic that belong together, with the words their titles share. Give them
  a **New Topic…**, or **Move to Topic**. The **…** button chooses the books, or drops the idea with
  **Not a Topic**.
- **Move to …**: books whose neighbours are filed elsewhere. Press a topic to accept it, **Keep It Here** to
  refuse, or **Move All**.
- **Which Topic?**: books with up to three likely topics.

A topic you chose or confirmed is never questioned. Suggestions and similar books need llama.cpp and the
bge-m3 model ([Searching by meaning](#4-searching-by-meaning)), but are ready in minutes, whether search by
meaning is on or off.

## 11. My Library

What your library lacks, and what it has twice.

- **Missing** lists books that several of yours cite and you do not have, the most cited first. Choose one to
  read the passages that name it; the page number opens that page in the reader. **Copy Citation** puts the
  reference on the clipboard.
- **Duplicates** shows the same book in several files, side by side: the same file, the same text in another
  file, another edition or scan, or one book inside another. Zetesis never deletes or moves them; **Finder** shows
  you the file.

Bibliographies are printed in many ways and scans are read with mistakes, so some entries are wrong. **I Have
It**, **Not Interested** and **Not Duplicates** hide an entry; ⌘Z or **Show Again** brings it back. The lists are made
again after each update that changed something.

The same reading serves two other places. The copies stand together on [the rack of duplicates](#12-duplicates),
where Zetesis says which to keep; and the books of yours that cite each other, or cite the same missing works,
are tied in [the galaxy](#13-the-galaxy).

## 12. Duplicates

**Duplicates** in the sidebar puts every book you have more than once on a steel
rack, its copies together between two bookends, over a card that says what they are to one another. Point at a
group, or click it, and a balloon compares the copies: whether each file is typeset or a scan and how fine the
scan is, its pages, its size and its year. A green ribbon marks the copy Zetesis would keep, and the balloon says
why: pages set from text before a scan, then the sharper scan, a scan in colour, the more complete copy and the
more recent file. **Keep** on a copy sets the others aside: they leave the shelves and the search, and their files
go to the folder `_Duplicates` at the top of your library, under the path they had. A copy takes the folder with its
Markdown version along. **Show the Folder** under the rack opens `_Duplicates`: delete
the copies there, or move them elsewhere. Zetesis does not read that folder, and deletes no file in it. ⌘Z, or
**Bring Them Back** under the rack, returns the copies that are still there to where they were; one whose place has
been taken since stays in the folder. Zetesis brings back only what it moved there itself: anything else you keep in
a folder of that name is left alone. A copy that cannot go whole only leaves the shelves, and the rack says so:
its file could not be moved, or the folder of its Markdown is not the copy's own. In a library of several folders each folder has its own `_Duplicates`.

**Not Duplicates** says that they are not copies of one book, or that you want them all: the group leaves the rack
and the books stand apart again. **Show Again** in [My Library](#11-my-library) brings such groups back. The files
are read when a group comes into view, so the ribbons appear a moment after the books, and not at all while the
library's disk is away.

![The rack of duplicates: copies between bookends, a green ribbon on the one to keep, and a balloon comparing three scans of one book](documents/screenshots/duplicates.jpg)

On the ordinary shelves the copies of one book stand together with a band of yellow tape round them, which
carries their number; a copy whose others stand on another shelf wears a band alone. Point at the tape, or click
it, for the same balloon.

Nothing here deletes or moves a file. To remove a copy for good, **Finder** on the book's page shows the file,
and the Trash is yours to use.

## 13. The galaxy

**Galaxy** in the sidebar shows the whole library as a night sky. Every book is a star, and it
stands by what it says: books that say nearly the same are neighbours, whatever their topic. A longer book is a
larger star, and a book that your other books cite has four rays, longer the more of them cite it. Each topic
lights the sky round its books in a colour of its own and is named there, so a topic is a cloud, and a book
filed far from its cloud is easy to see.

![The galaxy in 3D: every book of the library a star in its topic's colour, with the lines that tie them and the panel that names each kind](documents/screenshots/galaxy.jpg)

**What ties the books.** The lines are what ties one book to another. The panel at the bottom left names each kind, counts it, and
turns it on or off with a click:

- **Alike in meaning**: a faint thread from each book to the books most like it.
- **Same author**: a gold constellation through the books of an author who has two or more.
- **One cites the other**: an amber streak that grows brighter towards the book cited.
- **Shared sources**: a teal arc between books that cite the same works your library does not have.
- **Rare tags in common**: a dashed green thread through the few books that share a tag.
- **Same publisher**: a dashed violet thread, where the books that cite them name the publisher.
- **Copies and editions**: an orbit round two files of one book, as round a double star.

**A book and its ties.** Point at a star to see its book and everything that ties it, each tie in its colour and the tied books by
name. Click chooses the book and opens it at the side; a double click opens it in the reading room. While you
search, the books found stay bright and the rest fade.

![A book chosen in the galaxy: its card names what ties it, the others fade, and the book opens at the side](documents/screenshots/galaxy-book.jpg)

**Moving about.** Two fingers on the trackpad move the sky and a pinch brings it nearer; with a mouse, drag to move it and turn
the wheel to come nearer. The buttons at the bottom right do the same, and the one between them shows the whole
sky again. **2D** and **3D** beside them lay the sky flat or give it depth: in 3D the sky leans back, books tied
to each other keep near in depth too, and a drag turns it (hold Option and drag to move it; two fingers turning
on the trackpad turn it as well).

**Covers.** Come near enough and the stars become the books' covers, each edged in its topic's colour; a book
without a picture is a card with its title. The lines stay between them, and a click or a double click does
what it does on a star. Zetesis remembers whether you left the sky flat or deep, and which ties you had on.

![The galaxy from near: the stars have become the books' covers, with the lines still between them](documents/screenshots/galaxy-covers.jpg)

**What it needs.** Where books stand comes from what Zetesis knows of each book's meaning, which needs llama.cpp and the bge-m3
model ([Searching by meaning](#4-searching-by-meaning)) but not the hours of describing every page; a library
without them is laid out by topic and by its other ties, and the panel says so. The citations and publishers come from the same reading
as **My Library**, so they appear after the first update that follows the first launch of this version.

## 14. AnaZetesis

[AnaZetesis](https://github.com/tsevis/AnaZetesis) is a second app, for questions that one search does not
answer. It reads the pages of this library that speak about a question and writes a report with the quotations,
the books and the pages. It reads the index of Zetesis and never changes it, or your books.

- The **AnaZetesis** button in the toolbar opens it. During a search the button reads **Ask AnaZetesis** and
  takes the words of the search there as a question; nothing is read until you start the research there.
- A book that its reports quote lists them on its page, under **Quoted in … researches**. Click one to open
  the report in AnaZetesis.
- In AnaZetesis, **Show in Zetesis** opens a book here, at the page that is quoted. A book that is not in this
  library is not opened.

When AnaZetesis is not on this Mac, the button opens its page on GitHub.

## 15. Adding books

Copy a book into the folder. While Zetesis is open, it is indexed as soon as the copy has finished. To have
that while Zetesis is closed too, switch on **Settings → Updates → Also update while Zetesis is closed**.

To add another folder, use **Settings → Library → Add Folder…**. A folder inside one you already have is not added: its
books are there already.

**Books in other formats** (MOBI, PRC, AZW, FB2, CBZ, XPS) must become PDF first. When there are any, *My Library*
shows them under **Other Formats**. **Convert to PDF with Biblioteca…** opens them in Biblioteca, which puts each PDF
beside its original; Zetesis then adds it by itself. If Biblioteca is not on your Mac, the button opens its page on
GitHub. AZW3 and KFX files cannot be read or converted.

Name files `Title (Author)` when you can: that is how they are shown. For other names, the title and author
come from the book itself, where it carries them.

## 16. Scanned books

Pages that are only pictures are read with the text recognition of macOS, in the background. A book can be
searched as soon as it is done.

macOS does not read Greek. For scanned Greek books, with or without polytonic accents, install Tesseract:

```bash
brew install tesseract tesseract-lang
```

Until then, scanned books with Greek titles wait, and the sidebar says how many.

## 17. Settings

Press **Settings** at the foot of the sidebar, or choose **Zetesis → Settings…** in the menu bar (⌘,). Settings take the main window; **Back to the Books** or
Escape returns.

- **Library** shows the folders of the library. **Change…** opens another library; each keeps its own index.
  **Add Folder…** adds a folder to this one, and **Remove** takes an added folder's books out of it; the files stay
  where they are.
- **Updates**
  - **Update Now** looks for new books.
  - **Also update while Zetesis is closed** lets macOS start the update by itself.
  - **Keep topic folders in the library** makes a folder of links, one subfolder per topic. Nothing is moved;
    switching it off leaves the folder as it is.
  - **Rebuild the Index from Scratch** is for when something looks wrong. Your topics are kept.
- **Search by Meaning**: see [Searching by meaning](#4-searching-by-meaning).
- **Language**: English, Greek, Italian, German, French, Spanish, Portuguese, Dutch or Ukrainian. It changes when Zetesis is opened again.
- **Help** opens the guide and the log, which shows what the updates did.

## 18. Keyboard and pointer

| Keys | Action |
|---|---|
| ⌘R | Look for new books now |
| ⌘E | Export the search as PDF |
| ⌘Z | Undo the last change of topics, or bring back the copies just set aside |
| ⌘, | Settings |

On the shelves:

| Keys | Action |
|---|---|
| ⌘+ / ⌘− or a pinch | Nearer, farther |
| Arrow keys | After clicking a book: the next one |
| Drag across a book | Leaf through it |
| ⌥-drag a book | File it under a topic in the sidebar |

In the reading room:

| Keys | Action |
|---|---|
| ← → or Space | Turn the pages |
| ⌥⌘G, or a click on the page number | Type a page and press Return to go to it |
| Click the margin | The room's choices; again, or Esc, to put them away |
| Choose words | The markers come up beside them |

In the galaxy:

| Keys | Action |
|---|---|
| Two fingers, or a drag in 2D | Move the sky |
| Pinch, the wheel, or ⌘ with two fingers | Nearer, farther |
| Drag in 3D | Turn the sky; with ⌥, move it |
| Two fingers turning, in 3D | Turn the sky |
| Click, double click | Choose a book, read it |
| Esc | Let the chosen book go |

## 19. When something is wrong

| You see | What to do |
|---|---|
| *The library's disk is not connected* | Connect it. Searching works without it; opening books does not. |
| A new book does not appear | Press ⌘R. If it still does not, look in **Settings → Help → Open Log**. |
| A scanned book finds nothing | It may be waiting its turn; the foot of the sidebar shows how many are left. |
| No Suggestions row, no Similar Books | llama.cpp or the bge-m3 model is missing. Install both, then press **Look Again** in Settings. |
| A book on the shelves has a plain cloth cover | It has no PDF, or its first pages show no cover. |
| The markers in the reading room are dimmed | The file is protected, or stands where nothing can be written. It can be read, not written in. |
| The rack shows no green ribbons | The library's disk is away: the copies cannot be compared until it is connected. |
| The galaxy says the books stand by topic | llama.cpp or the bge-m3 model is missing ([Searching by meaning](#4-searching-by-meaning)). |
| The galaxy shows no citations between your books | They are read with My Library, at the first update after this version is installed. Press ⌘R. |
| Results look wrong or incomplete | **Settings → Updates → Rebuild the Index from Scratch**. |

## 20. Where things are kept

| Folder | What is in it |
|---|---|
| `~/Library/Application Support/Zetesis` | The index, your topics, the text of the books, and how many notes each book has |
| `~/Library/Caches/com.tsevis.zetesis` | The covers; they are made again if deleted |
| `~/Library/Logs/Zetesis.log` | The log |

Everything is done on your Mac. No book, search or title is sent anywhere. Your books are never moved or
deleted, and nothing is written in them but the notes you make in the reading room.
