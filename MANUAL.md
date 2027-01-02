# Zetesis Manual

Version 1.19.0, macOS 15 or later. Free and open source under the MIT License.

Zetesis searches inside every book of a folder you choose. This manual follows the order in which you
meet things: the first launch, searching, reading and writing notes, the shelves, topics and their carts, duplicates, the
galaxy, AnaZetesis, the settings, the papers, the shop window, the globe, the private collection, and Zetesis in other programs. What the app is made of, and how to build it, is in the [README](README.md).

**New in version 1.19**

- **[Ask only some books](#14-anazetesis).** Choose books, or a whole topic, and take them to the desk of AnaZetesis for a question to them alone.

**New in version 1.18**

- **[Find and Wanted](#22-the-shop-window).** Look for any book or paper in two open catalogues of the internet, see which you have, and keep
  one list of those you want, with your notes.
- **[Your choices follow the file](#9-topics)** when it is renamed or moved: the language of a book, and how far you are with a paper (1.18.1).

**New in version 1.17**

- **[A new shelf](#9-topics)** opens with three places, its sign and a cart of first books for it. Choose others from your whole
  library, several at once, or from a folder of your Mac.
- **[Files from the Finder](#9-topics)** can be dragged onto the shelf of any topic (1.17.1).
- **[Papers on a topic's shelf](#21-the-papers)**, where you want them there.

**New in version 1.16**

- **[Zetesis in other programs](#25-zetesis-in-other-programs).** Spotlight, Shortcuts, Siri, the Services menu, and links to a page.
- **[Safety copies](#17-settings)** of your topics, your choices and the index.
- **[Free books you downloaded](#22-the-shop-window)** leave the shop window's cart and stand in a list of their own (1.16.4).

**New since version 1.4**

- **[The private collection](#24-the-private-collection).** Books that others who use your Mac should not come upon are
  hidden inside Zetesis until you give a password.
- **[The papers](#21-the-papers).** Papers apart from the books, each topic a course with the one to read next.
- **[The shop window](#22-the-shop-window).** Books you do not have, one topic at a time.
- **[The globe](#23-the-globe).** Your books on the countries that published them.
- **[Books by language](#2-the-window)**, and all the books of an author on one shelf.
- **[Reading aloud](#reading-aloud).** The voices of the Mac, or Piper's, read a book to you.
- **[Duplicates](#12-duplicates).** All the suggested copies kept at once; the files of the others go to `_Duplicates`.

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
- **[The round table](#13-the-round-table-and-the-galaxy).** One book, and round it those that have to do with it.
- **[The galaxy](#13-the-round-table-and-the-galaxy).** The whole library as a night sky, flat or in depth, with everything that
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
10. [Sorting](#10-sorting)
11. [Not in the Library](#11-not-in-the-library)
12. [Duplicates](#12-duplicates)
13. [The round table and the galaxy](#13-the-round-table-and-the-galaxy)
14. [AnaZetesis](#14-anazetesis)
15. [Adding books](#15-adding-books)
16. [Scanned books](#16-scanned-books)
17. [Settings](#17-settings)
18. [Keyboard and pointer](#18-keyboard-and-pointer)
19. [When something is wrong](#19-when-something-is-wrong)
20. [Where things are kept](#20-where-things-are-kept)
21. [The papers](#21-the-papers)
22. [The shop window](#22-the-shop-window)
23. [The globe](#23-the-globe)
24. [The private collection](#24-the-private-collection)
25. [Zetesis in other programs](#25-zetesis-in-other-programs)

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

Zetesis has seven rooms, side by side, and one bar at the top that goes from one to the other.

![The Library room: every book on one wall of shelves, each topic with its name on the rail, and the bar of the seven rooms at the top](documents/screenshots/library.jpg)

| Room | Keys | What is in it |
|---|---|---|
| **Library** | ⌘1 | All of it at once: a wall of shelves without end |
| **Shelves** | ⌘2 | Your books from near, and what a search finds |
| **[Papers](#21-the-papers)** | ⌘3 | Your papers as courses: what to read first, and what comes next |
| **[Shop Window](#22-the-shop-window)** | ⌘4 | Books you do not have |
| **[Round Table](#13-the-round-table-and-the-galaxy)** | ⌘5 | One book and its company, or the whole library as a night sky |
| **[Sorting](#10-sorting)** | ⌘6 | Books that wait for your word. A dot on it says that there are some |
| **[Globe](#23-the-globe)** | ⌘7 | Your books on the countries that published them |

Each room is as you left it when you come back; only the shop window opens on the topic whose shelf you come from.

- **The library** is a wall of shelves, storey over storey, with every book of yours on it. A topic has as many bays side by
  side as its books need, and its name on the rail under them. Drag, scroll or use the arrow keys to walk along the wall; pinch, or press
  ⌘+ and ⌘−, to go nearer and farther, until you read the titles on the spines; ⌘0 shows the whole library again. Point at a book to read its title
  below. Click a book or a bay and you go to it: the same books grow to their places on the shelves. The name at the top left of
  the shelves takes you back. **New Topic**, at the bottom right, puts up an empty bay and opens [its shelf](#9-topics), with a cart of first books for it. The wall is that of a national
  library, of a university's reading room, or of steel stacks: choose in [Settings](#17-settings), under **The Library Room**.
- **From room to room** you walk: through a door to the one beside it, up over the roof when you left the round table at its galaxy, down a floor to
  Sorting. With **Reduce Motion** on in macOS the rooms only fade.
- **The labels of the topics** stand over the shelves: all the books, the recent ones, those sorted automatically, and each
  topic. A click goes to its shelf. The arrow at their end, or ⌘T, brings all of them out. During a search there are
  only the topics that have something of it, and the numbers count the books that match. ⌘] and ⌘[ go to the next and the previous topic.
- **By topic or by language.** The word before the labels, **Topics**, opens a small menu: choose **Books by Language** and the labels
  become the languages of your books, and in **All Books** the shelves stand language by language. Zetesis recognises the language from a few pages
  of each book, once, on your Mac; until it is done the labels say how far it is. Books with too few words to tell stand under **Unknown
  Language**. The same choice is in the **Go** menu. While you hold a book, the languages and the topics come out to drop it on.
- **Putting a book under another language.** Right-click it and choose **Move to Language**, click the language in its page, or, where the
  labels are languages, drop it on one. It works for many books at once, when they are selected. **Other Language** has those that no book of yours is in yet.
  Your word stays when the book is read again; **As It Was Recognised**, in the same menu, takes it back, and so does ⌘Z.
- **An author's books.** Click an author's name, in a book's page, in the list or in what a search found, and all of that person's books and papers
  stand on one shelf, however each file writes the name. On the shelves, right-click a book and choose **All Books by…**.
- **The right** shows the book, the paper or the finding you chose.
- **The foot** says when the index was last brought up to date, or what Zetesis is doing. Click it for more.
- **The button with the icon of [AnaZetesis](#14-anazetesis)**, before the … button, opens it from every room.
- **The … button** at the top right has the order of the books, search by meaning when it is ready,
  **Update Index** (⌘R), the [private collection](#24-the-private-collection) and **Settings…**.

## 3. Searching

Type in the search field. Results arrive while you type, from two letters on.

![Searching for "acanthus": the books that have the word, and the chosen book's matching pages](documents/screenshots/search.jpg)

| You type | You find |
|---|---|
| `acanthus scroll` | pages with both words |
| `"acanthus scroll"` | pages with the exact phrase |
| `geom*` | words that begin with *geom* |
| `mosaic OR tessera` | pages with either word |
| `mosaic -roman` | pages with the first word and without the second |

Accents and capitals make no difference: `μαιανδρος` finds *μαίανδρος*.

Books whose title, author, topic or tags match come first. Under them come the books that have the words
inside, each with the number of matching pages and its two best passages. Choose a topic's
label to see only its books; the search stays. **Passages** shows them one under the other with these passages, **On the
Shelves** shows them where they stand.

**Saving a search.** The **Export** menu above the results saves every book of the search, with its best passages,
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

Choose a book to see its cover, its topic, its language and its files. Click its author to see everything else by them. **Read** opens it in Zetesis, **Preview** in your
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

![The reading room: two facing pages of a book, a plate and its text, with a place out of focus round them](documents/screenshots/reading-room.jpg)

Click the margin, anywhere beside the pages, for the room's choices:

- **Pages**: one page at a time, two facing pages as the open book shows them (the cover stands alone), or
  all the pages scrolling in one column, as wide as the room.
- **Round the Book**: a library, a beach, a room by a window, an evening by lamplight, a garden, plain
  linen, or a picture of your own, which Zetesis only reads and shows out of focus.
- **Margin**: how much of the place shows round the pages.
- **Full Screen**, **Pages Found** to show or put away the list of matching pages, **Open in Acrobat** and
  **Show in Finder**.

The choices are kept for the next book. Click the margin again, or press Esc, to put the card away. With **Reduce Motion** on in
macOS the card, the lists beside the pages and the voice's bar appear without sliding.

![The room's choices, after a click on the margin: one page, two pages or scroll, the places round the book, and the width of the margin](documents/screenshots/reading-room-choices.jpg)

A book opens in the reading room from **Read** on its page, from a page number of a search, with a double
click on the shelves or in the [galaxy](#13-the-round-table-and-the-galaxy). It opens in a window of its own.

### Reading aloud

The headphones at the foot of the room (⌥⌘R) read the book to you, from the first page in view. To begin elsewhere,
choose some words and click the headphones that come up beside them. The sentence being said is lit on the page, its
word a little more, and the pages turn with the voice.

- The bar over the slip pauses the voice and goes on, steps to the sentence before or after, and changes the speed
  and the voice. While the voice is on, the space bar pauses it and goes on too.
- You can look at other pages while it reads: **Back to the Voice** returns to where it is.
- Running heads, page numbers and the numbers of footnotes are left out, and words cut at the end of a line are said
  whole. Each sentence is read in its own language.
- A scanned book is read as well as its text was recognised; one with no text in it cannot be read.

The voices are those of your Mac, or free ones from the Piper project that you download. Either way the book is read on this
computer alone. Choose them in [Settings](#17-settings), under **Language and Voices**. Piper's need a Mac with Apple silicon.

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

![Lines of another book marked in yellow, with the note about them on its slip: the words marked, the note, the colours, the bin and Done](documents/screenshots/note.jpg)

The notes are written **into the book's PDF**, as Acrobat writes them, so every other reader shows them too.
This is the one thing Zetesis ever writes in a book. It writes the new file beside the old one, reads it back,
and only then puts it in its place, a moment after you stop writing and again when the window closes. A file
that is protected, or that stands where nothing can be written, can only be read: the tools are dimmed.
When another program writes in the same file at that very moment, what both wrote is kept. Were Zetesis to end before it could tell, the
other program's file stands beside the book the next time, with a 2 after its name.

On the shelves a book with notes wears a slip of yellow paper on its cover, or a yellow tab on its spine,
whoever made the notes. The books are looked through as they come into view, so the slips appear a moment
after the covers.

![A book found on the shelves: it has notes, and wears a slip of yellow paper on its cover](documents/screenshots/note-shelf.jpg)

A note changes the book's file, so Zetesis tells its index that only notes were added: the book is not read
again, and what a search finds in it stays as it was.

## 8. The shelves

The books stand on shelves in the first room. One slider, at the bottom right, sets how far you stand from the books.

**Far away: the wall.** The whole library in small covers, topic by topic, in the order of the colours.

![The library as a wall of covers](documents/screenshots/shelves-wall.jpg)

**Nearer: the spines.** A book is as thick as it has pages, and takes its colour from its cover.

![Books on shelves, showing their spines](documents/screenshots/shelves.jpg)

**Nearest: the covers,** facing out, in proportion to the size of their pages.

![Books on shelves, showing their covers](documents/screenshots/shelves-covers.jpg)

**Searching on the shelves.** While you see spines, up to 24 books, those with the most matching pages, turn
to show their covers, with the number of pages on each. Other matches keep their colours; everything else
leaves only its shade on the wood, and on long shelves closes up to bring the matches together.

![A search on the shelves: matching books turn to show their covers](documents/screenshots/shelves-search.jpg)

With the books:

- **Point** at a book to see its title, author and topic in the bar below.
- **Click** to open it beside the shelves. ⌘-click to choose several.
- **Double-click** to read it.
- **Drag** across it, or press **Space**, to leaf through it (see below).
- **⌥-drag** it to file it: the labels of all the topics, and of the languages where the books stand by language, come out as you lift it, and you drop it on one.
- **Right-click** to read it, leaf through it, open it in Acrobat or move it to a topic, or to the [private collection](#24-the-private-collection).

**Leafing through.** In every room, the page of a chosen book has the button **Leaf Through**: the book opens there, and
you turn its pages with the arrows under it or by dragging across it. On the shelves it also opens where it stands: drag
sideways across a book, or press Space with the pointer on it, and turn its pages by hand or with the ← and → keys. They are taken from the whole book, from beginning to end; during
a search they are the pages that match. The bar below shows the page. The book stays open when you let go: drag
across it to go on, or click a page to read from there. Esc, or a click elsewhere, puts it back. Bring the
shelves nearer to see the pages larger.

**As a list.** The switch at the bottom right, or ⌘L, shows the same books one under the other instead, each with its
cover, title, author, topic and pages, and beside the switch the order they are in. Click, double-click and right-click work as on the
shelves. To file a book, drag it onto a topic's label over the list; the arrow at their end brings out the rest. Zetesis
remembers which of the two you left. A search has its own choice, above what it found.

In **All Books** the books stand by topic, or by language if you chose so. Order them by matches or by date added and they stand in one
line instead.

The first time you open the shelves, Zetesis makes the covers in the background, beginning with the books on
screen; the bar at the bottom counts them. They are made once. The cover is looked for in the first four
pages of the PDF. A bare binding gets its title stamped on it, and a book without a picture gets a cloth one.

## 9. Topics

A new book gets its topic from the other books in its folder, or from the books most like it, when they
clearly agree. Otherwise it stays unsorted and waits in [Sorting](#10-sorting). Topics given
automatically are marked ✨ until you confirm or change them. What you chose, or put in a folder with the topic's
name, teaches Zetesis what the topic is. Its own guesses do not, and it corrects them by itself when it learns better; it
never moves a book you placed.

| To | Do this |
|---|---|
| Make a topic | Press **New Topic** at the bottom right of the library (⌘1), and click the first three books on its cart |
| File books | ⌥-drag them off the shelf onto a topic's label, drag them there from the results or the list, or right-click them. ⌘-click chooses several |
| Ask only some books | Choose them and press **Ask These … Books** below them, or right-click a topic and press **Ask This Topic** ([AnaZetesis](#14-anazetesis)) |
| Change one book's topic | Click the topic in the book's page |
| Confirm an automatic topic | Click the topic, then **Correct, Keep It** |
| Rename, merge or remove a topic | Right-click its label or its bay in the library |

A book you filed yourself keeps its topic when its file is renamed or goes to another folder: Zetesis knows the file again by what it
holds. The language you chose for it goes along too, and so does what you said of a paper: how far you are with it, its corrections and its
place in the course. A file that was changed and moved between two updates is a new book for it.

Giving a topic the name of another one joins the two. Before a topic is removed you see where each of its
books would go. **⌘Z** undoes any of these. Your files stay where they are.

**A new shelf.** A new topic opens with three empty places, its sign, and a cart of books that may belong there, chosen by its
name. Click a book and it goes up to the shelf; **↩** sends back one that is not for it, and with it those like it. **Bring Others**
changes the books on the cart. If they are not what you mean, write it in **In other words…**, in any language, and press Return.
To choose books yourself, click one of the empty places, or **Find Books** on the cart: a window opens with your whole library,
or one topic's books, and a search by title, by author and by words in the pages.
Click as many as you want, also from one search after another, and then **Put … Books on the Shelf**; **⌘Z** takes them all back.
When you remember where books are and not what they are called, **From a Folder…** lets you point at a folder, or at the files, anywhere
on your Mac: you see the books in it. Files your library does not have yet stand under **Not in Your Library Yet**; those you choose are
copied into a folder of the library with the shelf's name, the originals stay where they are, and they come to the shelf once Zetesis
has read them. **⌘Z** does not take such a copy out of the library again. You can also drag files from the Finder onto the shelf of any
topic: they go there at once, copied in the same way where the library lacks them. Drag a folder, and a window shows what is in it, for you to choose.
When your library has little for the topic, **Books You Do Not Have** on the cart opens its [shop window](#22-the-shop-window). With the third book the sign lights up: the shelf knows what it is about, and the cart brings books like those on it. Books you
filed elsewhere yourself come too, with a pin; a click moves them here, and **⌘Z** puts them back.

**The cart.** Under a topic's books comes a cart, as a librarian leaves one by a shelf: on it wait the books
of other topics that are like this one's. Point at a book and press **+** to put it on the shelf, or **↩** when
it is not for this shelf; it is not brought again. The cart is as long as its books need. Point at its
handle, at the right end, and **Put All on the Shelf** comes out: it takes the whole cart, and those books
stay marked ✨. The same is in the cart's **…** menu. A click on a book shows it, and it can be dragged onto
any topic. The number with a small cart on a topic's label, and on its name in the library, says how many books wait on its cart.

![A topic's shelves with its cart at the foot of the window: the books of other topics that are like this one's, waiting to be put on the shelf](documents/screenshots/cart.jpg)

A topic is known by the books you filed under it yourself: the more of them, the better its cart. Only
unsorted books and books marked ✨ are brought. To see books you filed elsewhere as well, press **…** on the
cart and choose **Also Books I Filed Myself**; they carry a pin and are never moved with the rest. A cart
left empty rolls away; the same choice, and **Bring Back the Books I Sent Away**, are then in the
menu of the topic's label (right-click).

**Books like these.** Choose two or three books and a cart appears under them with the books most like them.
Press **+** on those that belong, or point at the cart's handle for **Select All**, then **Move to Topic**
and **New Topic…**: a topic gathered from a handful of books.

## 10. Sorting

The room for what Zetesis would change. Nothing happens until you say so. At its top left you choose between **Topics**,
**Copies** (see [Duplicates](#12-duplicates)) and, when there are any, **Other Formats**.

![Sorting: a book on the table beside the drawer it could go in, and under it the carts of the topics](documents/screenshots/sorting.jpg)

- **Which Topic?** One book at a time stands on the long table, beside the drawers it could go in. Click a drawer to file it there
  and the next book comes. **Keep in …** leaves it where it is, **Later** puts it behind the others, and **Move All** files at
  once all the books that go the same way. Click the book to see what is in it, double-click to read it.
- **On the Carts**: every topic's [cart](#9-topics) that holds books. Each works as it does under its shelf; a click on the
  topic's name goes there.
- **Could Be Topics**: books of one topic that belong together, with the words their titles share. Give them
  a **New Topic…**, or **Move to Topic**. The **…** button chooses the books, or drops the idea with
  **Not a Topic**.

A topic you chose or confirmed is never questioned. These suggestions and similar books need llama.cpp and the
bge-m3 model ([Searching by meaning](#4-searching-by-meaning)), but are ready in minutes, whether search by
meaning is on or off.

## 11. Not in the Library

In the **Shop Window**, choose **Not in the Library** at the top left: on the shelves, a card for each book that several of yours cite and
you do not have, the most cited first, with the number of books that cite it. Choose one to read the passages that
name it; the page number opens that page in the reader. **Copy Citation** puts the reference on the clipboard.

**Right-click** a card to look for the book: on the web, in Google Books, the Internet Archive or Open Library, or in
bookshops and libraries. The search opens in your browser.

**Find the Free Ones** asks the Internet Archive which of these books are old enough to be free. Those it has wear a green
mark, and **Only the Free Ones** shows just them. To bring one, right-click it and choose **Download the PDF…**, or press
the same button on its page; it is then no more among the free ones, and **Downloaded** at the top lists it. What is said of a download at the foot fades away by itself a little after it ends; keep the pointer
on it to hold it there. Most of what is cited is too new to be free.

Bibliographies are printed in many ways and scans are read with mistakes, so some entries are wrong. **I Have
It** and **Not Interested** hide an entry; ⌘Z or **Show Again** brings it back. The cards are made
again after each update that changed something.

The same reading serves two other places. The copies stand together on [the rack of duplicates](#12-duplicates),
where Zetesis says which to keep; and the books of yours that cite each other, or cite the same missing works,
are tied in [the galaxy](#13-the-round-table-and-the-galaxy).

## 12. Duplicates

**Copies**, in the room for [Sorting](#10-sorting), puts every book you have more than once on
shelves of their own, its copies together between two bookends, and on the edge of the shelf a card that says what they are to one another. Point at a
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

A book in two editions is two books, and does not come on the rack; one edition in two files does. To tell them apart
Zetesis reads both files, page against page. It calls them **the same edition** only when everything agrees: as many
pages, the same words on each, in the same order from cover to cover, and the same ISBN and edition in the imprint.
Another ISBN or edition number, or pages that say something else, make them two editions. When it cannot be certain, as with
books of plates, a file that lacks pages, or an imprint that says more in one file than in the other, the card says
**perhaps in different editions**, and you decide.

**Keep All Suggested…** under the rack keeps the copy with the green ribbon of every book at once, where the copies are the same
file or the same edition, and no others. It first reads the files that were not in view yet, then tells you how many copies stay,
how many go and how many groups are left for you: also those where a copy that would go has a PDF, an EPUB or a Markdown
version that the other lacks. Nothing moves before you say so. Just before the others go it looks once more
that the copy to keep is in its place. ⌘Z brings all of them back together.

**Not Duplicates** says that they are not copies of one book, or that you want them all: the group leaves the rack
and the books stand apart again. **Show Again**, at the top right, brings such groups back. The files
are read when a group comes into view, so the ribbons appear a moment after the books, and not at all while the
library's disk is away.

![The rack of duplicates: copies between bookends, a green ribbon on the one to keep, and a balloon comparing four scans of one book](documents/screenshots/duplicates.jpg)

On the ordinary shelves the copies of one book stand together with a band of white paper round them, which
carries their number; a copy whose others stand on another shelf wears a band alone. Point at the tape, or click
it, for the same balloon.

Nothing here deletes or moves a file. To remove a copy for good, **Finder** on the book's page shows the file,
and the Trash is yours to use.

## 13. The round table and the galaxy

**Round Table** (⌘5) shows what ties your books. At the top left, choose between the company of one book and the galaxy of
all of them; Zetesis remembers which you left.

### The company of a book

![The round table: one book in the middle, the books it cites at its left, those that cite it at its right, and those that speak of the same below it](documents/screenshots/round-table.jpg)

A book lies in the middle of the table, and round it those that have to do with it, each side for a reason of its own:

- at the left, **the books it cites**;
- at the right, **the books that cite it**;
- at the top, **others by the same author**;
- at the bottom, **those that speak of the same**, the nearest in meaning first.

A book sits once, on the first of these sides that suits it. **Click one and it takes the middle**, and its own company
comes round it: so you go from book to book by what ties them. Click the book in the middle to see more about it at the
side, and double-click to read it. Where a side has more books than places, **The Next Ones** changes them.

At the top right, the arrows (⌘[ and ⌘]) go back and forward through the books that were in the middle, **Find a Book**
puts there one of your choice, and **Surprise Me** one that has good company. From any other room, right-click a book
and choose **Put on the Round Table**, or press **Its Company** in the book's page. Each day another book waits for you there.

The citations need the reading of [the missing books](#11-not-in-the-library), and the likeness in meaning needs
[search by meaning](#4-searching-by-meaning); without them those sides stay empty.

### The galaxy

**Galaxy** shows the whole library as a night sky. Every book is a star, and it
stands by what it says: books that say nearly the same are neighbours, whatever their topic. A longer book is a
larger star, and a book that your other books cite has four rays, longer the more of them cite it. Each topic
lights the sky round its books in a colour of its own and is named there, so a topic is a cloud, and a book
filed far from its cloud is easy to see.

![The galaxy in 3D: every book of the library a star in its topic's colour, with the lines that tie them and the panel that names each kind](documents/screenshots/galaxy.jpg)

**What ties the books.** The lines are what ties one book to another. The panel at the bottom left names each kind, counts it, and
turns it on or off with a click:

- **Alike in meaning**: a faint thread from each book to the books most like it.
- **Same author**: a rose constellation through the books of an author who has two or more.
- **One cites the other**: a red streak that grows brighter towards the book cited.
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
as [the missing books](#11-not-in-the-library), so they appear after the first update that follows the first launch of this version.

## 14. AnaZetesis

[AnaZetesis](https://github.com/tsevis/AnaZetesis) is a second app, for questions that one search does not
answer. It reads the pages of this library that speak about a question and writes a report with the quotations,
the books and the pages. It reads the index of Zetesis and never changes it, or your books.

- The button with its icon, at the top of every room, opens it. During a search a button above the results reads **Ask AnaZetesis** and
  takes the words of the search there as a question; nothing is read until you start the research there.
- To ask only some books, choose them on the shelves or in the list with ⌘-click. The line under the shelves, and the menu of a
  right-click, read **Ask These … Books** and take them to the desk of AnaZetesis, where you write the question. The menu of a topic
  has **Ask This Topic**. While AnaZetesis is open, you can also drag books to its desk. This needs AnaZetesis 1.4 or later;
  with an older one the buttons are not shown.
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

**Books in other formats** (MOBI, PRC, AZW, FB2, CBZ, XPS) must become PDF first. When there are any,
the room for [Sorting](#10-sorting) shows them under **Other Formats**. **Convert to PDF with Biblioteca…** opens them in Biblioteca, which puts each PDF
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

Until then, scanned books with Greek titles wait, and Zetesis says how many: click the foot of the window.

Some pages look fine but carry text that cannot be searched: letters set apart, wrong letters from an old font, or an
old scan read badly. After the scanned books, Zetesis reads a few such pages of each book again, and the rest if that
helped. It keeps a new reading only when it has clearly more real words. This changes what search finds, never the
PDF, so copying from the PDF gives the old text. It needs a library large enough to know the words by, about 20,000 pages.

## 17. Settings

Choose **Settings…** in the **…** menu at the top right, or choose **Zetesis → Settings…** in the menu bar (⌘,). Settings take the main window: a card
catalogue, with a drawer for each page. Click a drawer and its card comes out. **Back to the Books** or Escape returns.

![Settings, open at the drawer of the updates and the safety copies](documents/screenshots/settings.jpg)

- **Library** shows the folders of the library. **Change…** opens another library; each keeps its own index.
  **Add Folder…** adds a folder to this one, and **Remove** takes an added folder's books out of it; the files stay
  where they are.
  **Shop window on the internet** lets [the shop window](#22-the-shop-window) ask for covers and free books, and lets
  Zetesis ask for the numbers librarians gave your own books, to file them better. **Find books and papers on the internet** switches **Find** there on or off.
- **The Library Room** changes the library your books stand in: **National Library**, **Reading Room** or **Steel Stacks**.
- **Updates**
  - **Update Now** looks for new books.
  - **Also update while Zetesis is closed** lets macOS start the update by itself. macOS lists it in System Settings, under
    Login Items & Extensions, and it works only while it is allowed there.
  - **Keep topic folders in the library** makes a folder of links, one subfolder per topic. Nothing is moved;
    switching it off leaves the folder as it is.
  - **Rebuild the Index from Scratch** is for when something looks wrong. Your topics are kept.
  - **Safety copies** of your topics and choices are made by themselves whenever they change. **Go Back to…** returns to one of them; what you have
    then is copied first. The private collection and its password are not changed by it, unless they were lost: then they come back.
    When some of your choices cannot be read, Zetesis says so when the library opens: nothing is deleted, and going back to a copy brings
    them back. If it is the list of the library's folders, the index is not updated until then, so that no book leaves it.
- **Search by Meaning**: see [Searching by meaning](#4-searching-by-meaning).
- **Language and Voices**
  - The language of the buttons: English, Greek, Italian, German, French, Spanish, Portuguese, Dutch or Ukrainian. It changes when Zetesis is opened again.
  - **Read books aloud** offers the [voice](#reading-aloud) in the reading room. Under it are its speed and the voice for each language, with a
    button to hear it. **More Voices…** has two kinds. Where Apple has a more natural voice, it names it and opens the page
    of System Settings to download it from, free; Zetesis finds it when it comes, and reads with it. Under it are the voices of
    Piper, with their size and licence: **Download** brings one from huggingface.co and reads with it, **Remove** takes it off the Mac.
- **Help** opens the guide and the log, which shows what the updates did, explains the [private collection](#24-the-private-collection) and changes its password.

## 18. Keyboard and pointer

| Keys | Action |
|---|---|
| ⌘1 to ⌘7 | Go to a room, also from Settings or the guide |
| ⌘F | Search the library |
| ⌘T | Bring out the labels of all the topics |
| ⌘] / ⌘[ | The next topic, the previous one |
| ⌘L | The books as a list, or on the shelves |
| ⇧⌘L | Open the private collection, or lock it |
| ⌘R | Look for new books now |
| ⌘E | Export the search as PDF |
| ⌘Z | Undo the last change of topics, or bring back the copies just set aside |
| ⌘, | Settings |

On the shelves:

| Keys | Action |
|---|---|
| ⌘+ / ⌘− or a pinch | Nearer, farther |
| Arrow keys | After clicking a book: the next one |
| Drag across a book, or Space with the pointer on it | Leaf through it |
| ← / → while it is open, Esc | Turn its pages, put it back |
| ⌥-drag a book | File it under a topic's label |

In the reading room:

| Keys | Action |
|---|---|
| ← → or Space | Turn the pages; while the voice reads, Space pauses it and goes on |
| ⌥⌘R | Read aloud, or stop |
| ⌥⌘G, or a click on the page number | Type a page and press Return to go to it |
| Click the margin | The room's choices; again, or Esc, to put them away |
| Choose words | The markers come up beside them |

At the round table, and in the shop window:

| Keys | Action |
|---|---|
| ⌘[ and ⌘] | At the table: the book before, the book after. In the window: the previous books, the next ones |
| Esc | Close the book at the side |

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
| A scanned book finds nothing | It may be waiting its turn; click the foot of the window to see how many are left. |
| Nothing to sort, no Similar Books | llama.cpp or the bge-m3 model is missing. Install both, then press **Look Again** in Settings. |
| A book on the shelves has a plain cloth cover | It has no PDF, or its first pages show no cover. |
| The markers in the reading room are dimmed | The file is protected, or stands where nothing can be written. It can be read, not written in. |
| The rack shows no green ribbons | The library's disk is away: the copies cannot be compared until it is connected. |
| The galaxy says the books stand by topic | llama.cpp or the bge-m3 model is missing ([Searching by meaning](#4-searching-by-meaning)). |
| The galaxy shows no citations between your books | They are read with the missing books, at the first update after this version is installed. Press ⌘R. |
| *The Mac's disk is full, and the update stopped* | Make room on it. Nothing was lost; the next update goes on from there, with the scans that were waiting too. |
| *Some of your choices for this library could not be read* | Nothing was deleted. Go back to a safety copy, in **Settings → Updates**. |
| Results look wrong or incomplete | **Settings → Updates → Rebuild the Index from Scratch**. |

## 20. Where things are kept

| Folder | What is in it |
|---|---|
| `~/Library/Application Support/Zetesis` | The index, your topics, the text of the books, the librarians' numbers, how many notes each book has, and the new papers of your courses |
| `~/Library/Caches/com.tsevis.zetesis` | The covers, and what the shop window was told; they are made again if deleted |
| `~/Library/Application Support/Zetesis/Voices` | The voices of Piper you downloaded |
| `~/Library/Logs/Zetesis.log` | The log |

Everything is done on your Mac. No book or note is sent anywhere, and no search among your books. The internet is asked only where you say so.
What you write in **Find**, in [the shop window](#22-the-shop-window), goes to Open Library and OpenAlex when you press Return, and Zetesis keeps no record of it. [The new papers of
your courses](#21-the-papers) come from OpenAlex, asked with the numbers of your papers, and the titles of those it does not find by a number. [The shop window](#22-the-shop-window)
asks with a topic's words and the titles and authors it shows. A [voice of Piper's](#reading-aloud) is fetched from huggingface.co when you press **Download**. And Zetesis asks Open Library with
the ISBNs, or the titles and authors, of your own books, to file them by the numbers librarians gave them. Your books are never moved or
deleted, and nothing is written in them but the notes you make in the reading room.

## 21. The papers

A paper is a short scholarly text: a journal article, a conference talk, a thesis. **Papers** (⌘3) holds yours, and makes of each
topic a course: what to read first, what came of it, and what is new.

![The Papers room: a topic as a course, with the paper to read next, the basics, what came next and what is new](documents/screenshots/papers.jpg)

Zetesis tells papers from books at each update, and they leave the book
shelves; a search still finds both. A topic's shelf says when it has papers too. To keep them with the books as well,
switch off **Keep Papers off the Book Shelves** in the menu at the top right. For one topic alone, press **Put Them on This Shelf** over its
shelf; **Keep Them off This Shelf** takes them away again. Papers you choose yourself for a [new shelf](#9-topics) stand on it from the start.

1. **Choose a course** at the left; in a narrow window the courses are in a menu at the top. The numbers say how many of its lessons you have read.
2. **Read Next**, the large one on the board, is the paper to read now. **Read** opens it.
3. **I Have Read It** puts it behind you, and the next one takes its place. On the ledges it gets a tick, and the next one a red frame.

**The course.** Every paper ends with a list of the works it cites. Zetesis reads these lists, finds in them the other papers you have, and
orders the course by them. **The Basics** are the papers that most of your others cite, the oldest first. **What Came Next** has
those cited less, none older than the first of the basics. **Today** has the papers of the last years that cite most of yours. Each part
stands on a ledge of its own. All the others are under **Further Reading**, which opens with a click below the ledges, like **Just Out** and
**Missing from the Course**. Under the paper to read now it says how many of your papers cite it, or how many of them it cites.
It is a guess made from your own library, not a judgement of what matters in a field. A topic with fewer than six
papers, or whose papers do not cite each other, only has them all on the board.

**Your own order.** Right-click a paper and choose **Place in the Course**: put it in another part, move it **Earlier** or **Later On**, or
take it out with **Not a Lesson**. **As Zetesis Placed It** takes your word back.

**One paper.** Click it, or go to it with the arrow keys, and at the right you see what it is about, in the words of its own abstract. Click the lines under
the buttons to see which of your papers cite it and which it cites, and to go to one. **Cite** copies the citation, or BibTeX
for your bibliography; the menu at the top right copies all that are in the course or the list.

**How far you are.** The button beside **Cite** says it: **Unread**, **For Later**, **Reading** or **Read Already**. A paper you are
**Reading** is the one the course goes on with. At the left, under the courses, you have the papers of each apart, and **All Papers**.
The field at the top finds a paper in any course by words of its title, its authors or its year.

**A wrong label.** Zetesis reads the title, the authors and the year from the paper's own pages, and sometimes reads them badly.
**Correct the Details…** under the title puts them right, in the citations as well. The file does not change, and
**As Zetesis Read It** takes your correction back. A paper without a year has no place in the order, and stands under **Further Reading**.

**Just Out.** In broken lines stand papers of this year and the three before it that cite two or more of yours and that you do not have.
What you marked with **I Want It** stays, however old it is.
Your library cannot know of them by itself: Zetesis asks [OpenAlex](https://openalex.org), an open catalogue of papers, and only after you
click **See What Has Just Come Out…** and **Turn On**. It sends the numbers (DOI) of your papers and the titles of those it does not find by a number; your files, notes and
searches stay on your Mac. Click a title to read what the paper is about, or the line under it to see which of yours it cites.
**Download the PDF…** brings it from arXiv, where it is free there, to the folder you choose; **To Its Page** opens it in your
browser. Zetesis asks again after thirty days, or when you choose **Look for New Papers Again** in the menu at the top right. **Ask OpenAlex** in
the same menu, or in Settings, switches it off, and what was found is forgotten. OpenAlex answers a certain number of
questions for free each day; when they are used up, try again the next day.

**Missing from the Course.** The works that three or more of your papers cite, some of them in this course, and you do not have. **Look for It**
opens Google Scholar in your browser with its title; nothing leaves your Mac until you click it.

**I Want It**, on a work you do not have, marks it and puts it first. **No** takes it away for good; ⌘Z brings it back.

**Paper or book?** When Zetesis is not sure, it asks you under **To Check**, at the left, where the papers without
authors or a year are too. **This Is a Book** and **This Is a Paper** in the menu of any item put it right at any time.

## 22. The shop window

**Shop Window** (⌘4) shows books you do not have, for one topic at a time. The topic changes every week, and
you can choose another: click its name at the top left. When you come from a topic’s shelf, the window opens on the same topic. The window follows the season, and is lit at night when macOS is in dark mode.

![The shop window in winter: books on typography that the library does not have, and a barrow of free ones on the snow](documents/screenshots/shop-window.jpg)

The topic's name is over the glass. Behind it, on the ledge, stand up to seven books, the best of them in the middle on a
block of stone; behind them is the shop itself.

A book stands there only if you do not have it, it belongs to the topic, and either your own books cite it or, once the
window may ask the internet, many university courses assign it. The letters under each say how many of your books cite
it, or how many courses assign it; those most cited, and most taught, come first. A topic with few such books has a small window, or an empty one, rather than guesses. Zetesis judges best with the model of
search by meaning on your Mac (section 4); without it the window shows less.

Click a book to see where yours name it, if they do, and to look for it on the web, or at AbeBooks, BookFinder, WorldCat or Politeia. A right-click on the
book has the same, and for a free one **Download the PDF…**. These links open your browser, and nothing is sent before you click. **Not Interested** takes a book out of the
window, and one that waits takes its place.

**When a book does not belong.** A topic's name can mean more than one thing: patterns that decorate are not the patterns
a computer recognises. Choose **Not About This Topic** beside the book, or in its right-click menu. The book leaves the window of this topic, and
so do those that say much the same of themselves; other topics may still show them. A line at the foot says how many left. ⌘Z
takes the lesson back. For a topic with many meanings, click its words at the top right and write what it is
about, as *ornament, textile design*. The same card lists the books you said no to, each with a button that takes it back. Zetesis remembers all this. Without the model of
search by meaning a "no" takes out that one book only.

**The next books.** Ring the bell on the wall, at the right under the window (or press ⌘]). The blind comes down, and
behind it you see the shadow of the shop assistant: she sets down a pile of books, waves to you, and pulls the cord that
raises it on the next ones as she leaves. Under the bell you read how many still wait. No book comes twice before every book of the topic has been in the window, not even when it is found under
another entry; then the bell says **From the beginning**. Books that arrive from the internet while you look take the free places or wait: those in
the window stay where they are. Zetesis remembers for each topic which you have seen, also after you quit. **Previous Books**, at the top right, brings back those that
were there before. With **Reduce Motion** on in macOS the books only change.

**The internet.** It is off until you press **Turn On** in the window, or switch it on in Settings, under Library. Zetesis then
asks Open Library and the Internet Archive with the topic's words, which you can see and change at the top, and with the titles and
authors of the books you lack. Your files, notes and searches stay on your Mac. In return come covers, more books on the
topic, and in the cart on the pavement, free scans of old books. These are shown only if your own books cite them.
It takes a while, as Open Library answers one question a second: a bar at the foot of the window says how far it is, and the
new books take their places when it is full.

With the internet on, Zetesis also asks Open Library about your own books, with their ISBNs or their titles and authors, and
files them better by the numbers librarians gave them. Papers are left out, and so are short documents without an ISBN. If your
internet was on before Zetesis did this, the window asks you first. **Better topics from the librarians**, in Settings under
Library, turns it off or on.

**Download the PDF…** asks where to keep one; put it in your library and the next update reads it. A book that has come leaves the
cart, and no other takes its place until you ring the bell. **Downloaded**, at the top right, says how many you have brought and opens their list,
with how many free ones are left for the topic. There you find each in the Finder, or put it back in the cart. Zetesis remembers them for each library. The scans are of books old enough to be free in the United States; the rules of your
country may differ.

**Find.** The third place at the top left looks for any book or paper, not only for those of a topic. The first time, press **Turn On**. Choose **Topic**, **Title** or
**Author**, write a few words and press Return. Books come from Open Library and OpenAlex, papers from OpenAlex. Under a title you read whether you have the work, with a
link to your copy, how many of your books cite it, where Zetesis knows that, and whether it is free to read somewhere. **To Its Page** opens
its page in your browser, and **Look for It** has the bookshops and libraries. When one catalogue does not answer, Zetesis says so and shows what the other found.
Open Library has few Greek books. OpenAlex answers a certain number of questions for free each day.

**Wanted.** The fourth place is your list of what you want: whatever you marked with **I Want It** in Find, in the menu of a book in the window or under
**Not in the Library**, in [the papers](#21-the-papers), or on the cart of a report of [AnaZetesis](#14-anazetesis). Write a note of your own under a title. When the work comes to your library, the list says
so with a link to it, and leaves it there until you take it off with **I Want It** or ⌘Z. **Copy the List** puts all of it on the clipboard, as text or as BibTeX.

## 23. The globe

**Globe** (⌘7) is a wooden globe on a bench, with your books on it, in piles, each on the country that published it. A name stands over each
country's piles, with how many books there are.

![The globe on its bench, with the countries and their books listed at the left](documents/screenshots/globe.jpg)

**Moving about.** Drag, or slide two fingers on the trackpad, to turn it; pinch or turn the wheel to come nearer. From near
one looks at the piles from their side. Click a country, or its name, to go to it. The buttons at
the bottom right do the same as the wheel, and the one between them shows the whole globe again.

**Taking a book.** Once the books are large enough to tell apart, the one under the pointer comes a little out of its pile and its title is
read at the top right. Click it to take it off the pile and open its page at the side, double-click it to read it, right-click it for more.
When you choose a country, a language or an author, all of its books also stand on a shelf before the globe, those too that lie deep in a
pile: scroll along it, and click a book to see where it lies.

At the top left you choose what the list beside the globe has:

- **Countries**: all of them, those with most books first.
- **Languages** and **Authors**: choose one, and only its books keep their colours, on top of their piles; the others are
  hinted at. They stay on the country that published them. Click it again and all the books are back.

**Show on the Shelves**, under the list, takes you to the shelf of what you chose.

**How the country is found.** From the book's own pages, on this Mac: its ISBN, and the towns and addresses on its title page and the
page behind it. Where a book was printed does not count. It is done once for each book, after the index is opened. It is a
guess, and it can be wrong, most of all for a publisher with offices in more than one country. The books whose
pages do not tell are not on the globe: the line under the list counts them and takes you to them. Papers are left out.

The map is made with [Natural Earth](https://www.naturalearthdata.com), which is in the public domain.

## 24. The private collection

For the books that others who use your Mac, your children for instance, should not come upon in Zetesis. The same is explained in the app:
**Help → Hiding Books with a Password**.

**Putting books in.** Right-click a book, or several chosen ones, and choose **Move to the Private Collection**. The first time, you make a
password of at least four characters. The books leave the shelves at once. Another copy with the same title and author goes with
them, and a book stays private when its file is moved or renamed: Zetesis knows the file again by what it holds. Only a file that was
changed, and moved or renamed before Zetesis saw the change, may come back to the shelves. ⌘Z does not bring books back: that
would need no password.

**Seeing them.** Choose **Private Collection…** in the **…** menu, or press ⇧⌘L, and give the password. While it is open its books stand on
all the shelves and are found by the search, they have a label of their own over the shelves, and the **…** button shows an open lock.
To take a book out for good, right-click it and choose **Take Out of the Private Collection**.

**Locking it.** Press ⇧⌘L again. It also locks when you quit Zetesis, when the screen sleeps or is locked, and when another user takes the Mac.
Reading windows with its books close. While it is locked its books are on no shelf, in no search and in no other room. The internet is
never asked about them, not even while it is open.

**The password.** **Settings → Help** changes it. If you forgot it, press **Forgot Password…** where it is asked for: with Touch ID or the
password of your Mac you set a new one. Whoever knows the password of your Mac can do that too.

**What it does not hide.** The collection hides books inside Zetesis; it does not encrypt them. The files stay in their folder,
where Finder and other apps open them, the topic folders link to them if you keep those, the index, the covers, the log, the settings
and the safety copies on the disk still have them. [AnaZetesis](#14-anazetesis) leaves them out of every new research since its version 1.4, unless you allow it in its own
settings; older versions still read them. For complete privacy, give your children their own user account on the Mac.

## 25. Zetesis in other programs

**Spotlight.** Press ⌘Space and type a title, an author, or words you wrote in a note of a book. The book opens in Zetesis. The pages
themselves are searched only in Zetesis. To keep the books out of Spotlight, switch off **Settings → Library → Books in Spotlight**. The books of the
[private collection](#24-the-private-collection) are never there, not even while it is open.

**Shortcuts and Siri.** The Shortcuts app has three actions: search the library, open a book, also at a page, and the newest books.

**Services.** Choose words in another program, right-click them and choose **Services → Search in Zetesis**.

**Links.** Right-click a book's cover in the right column and choose **Copy Link**, or right-click a page that was found and choose **Copy Link to This Page**. In the
reading room, click the margin and press the link button. Pasted in a note or a letter, the link opens the book at that page, on a Mac that has the
book in its library.

**Dragging out.** Drag a book's cover from the right column to the desktop or to another program: it gets a copy of the file, and the book
stays where it is.
