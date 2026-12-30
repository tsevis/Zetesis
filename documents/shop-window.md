# How the shop window chooses a book

The first version asked Open Library with a topic's words, sorted the answer by editions, and showed what came.
Under *Classical Mosaics* that meant plant viruses, novels and books of Moses. This note says what replaced it and why.

## What others found

- Citations and text together place a work better than either alone (Boyack and Klavans, 2010; Sjögårde, 2024).
- Libraries find their gaps by checking lists: bibliographies, core lists, and the citations of the books they have.
- A classifier that sees only the title is right about half the time; with subject headings it does clearly better.
- Sorting by popularity favours what is popular everywhere, not what a collection lacks.

## The rule

The internet only proposes. A book is shown when three things are so.

1. **It is not in the library.** By title and author, forgiving a wrong letter, a volume number or a missing author; and
   by ISBN, read from the first and last pages of the library's own books. When one entry of a work is owned, all are.
2. **It matters.** At least one book of the library names it, title and author together (`Engine/vouch.py`), or at least
   50 university courses assign it and it is of the topic's own heading (below).
   A title of one or two words must stand as a title right after its author, with a year: otherwise every book printed
   in London vouches for *Photography* by Barbara London.
3. **It belongs to the topic.** Its 15 nearest books in meaning vote (weight 0.7), and so do the topics of the books that
   cite it (0.3). A title with the word that makes a topic, as *mosaic* makes one, needs less of a vote. Or it is of the topic's own heading.

## The topic's own heading

The vote alone failed small topics. Architecture has 23 books among 2305: with 15 neighbours voting, Frampton's *Modern
Architecture* had 0.22 of the votes, and its window showed one book. So a topic is also known by its name:

- `SubjectHeadings` holds a list of librarians' headings, in English. The topic's name, in any language, is compared
  with them by meaning; it takes the nearest when it is close enough, or well ahead of the next. *Αρχιτεκτονική* is
  *architecture*. Wide ones, such as *design*, are known but never asked about: they brought books on research design.
- Open Library is asked for the books most assigned under that heading, by its name or by its Dewey numbers. The numbers are
  in `SubjectHeadings.dewey`; each was asked for on 29 December 2026 and its answers read.
- Where a heading is known, the words of the shelf's titles are not asked. They are as good as the shelf: Human Machine
  Interface held books on type by mistake, and asked for *annual* and *typography*.
- A book is of the heading when its own subjects have the heading's words, or its number is the heading's, and its title and subjects together are
  nearer to it than to the other headings. That keeps *Computer architecture* out.

- A heading's word can have other senses. *Patterns* took the heading *pattern*, and its window held *Statistical Pattern
  Recognition* and a book of dress patterns. `SubjectHeadings.otherSenses` names the words that give a subject such a sense; those subjects do
  not count. They were read from Open Library's own subjects, for *pattern*, *architecture* and *mosaics* only.

With it, on 29 December 2026, Architecture showed 162 books and 30 free scans. The windows of Industrial Design,
Photography, Mosaics, Textiles and Islamic Art were read by eye as well.

Order: how many of the library's books cite it, then how many university courses assign it (Open Syllabus, through
Open Library), times how surely it belongs. The numbers are in `WindowJudge`.

A topic that nothing vouches for has an empty window. That is meant.

## The free books

- The Internet Archive is asked about every word by itself. It gives 600 books at most, by downloads: asked for *typography*,
  *type* and *lettering* together, it gave shipping registers and left typography out.
- Only what libraries scanned is taken. A translation of Tschichold's *New Typography* that a person had put there said it was of 1928.
- There are fewer of them than of the others, so their round begins again by itself. Before, the cart of a topic stayed empty
  from the second ring until every other book had been seen.

## What the person teaches

**Not About This Topic** on a book keeps it out of that topic's window, with every book whose own description is 0.75 or more like
its own (`RefusedBooks`). The words to ask with, and the refusals, are kept for each topic (`TopicLessons`, `LessonStore`).

On 30 December 2026 one book was refused among the books Open Library lists for a heading with 50 courses or more. The senses were told apart by
words in the books' titles and subjects.

| Refused | Of the same sense, taken at 0.70 / 0.75 / 0.80 | Others, taken at 0.70 / 0.75 / 0.80 |
| --- | --- | --- |
| Statistical pattern recognition | 16 / 12 / 10 of 18 | 9 / 0 / 0 of 51 |
| Design Patterns (software) | 11 / 6 / 2 of 14 | 2 / 0 / 0 of 55 |
| Metric pattern cutting | 23 / 23 / 15 of 26 | 3 / 0 / 0 of 43 |
| Advanced Computer Architecture | 23 / 12 / 7 of 38 | 6 / 1 / 0 of 364 |
| Residential landscape architecture | 12 / 8 / 4 of 12 | 24 / 5 / 2 of 390 |

What was tried and left out: asking that a book be nearly as close to the topic's own books as to any other of the library. At
a difference of 0.12 it kept pattern recognition out, but left Weaving 2 of its 7 books and Industrial Design 64 of 84.

## How it was measured

On the library Zetesis was made for, with books sorted by hand: each was taken out, placed by the method, and compared
with the topic it has.

| Method | Books placed | Right |
| --- | --- | --- |
| Nearest books, always answering | 1080 | 80% |
| Nearest books, vote 0.6 or more | 752 | 92% |
| Topics of the citing books alone | 129 | 58–66% |
| Both together, 0.45 or more | 107 | 96% |
| Both together, 0.6 or more | 82 | 98% |
| No model: citing books and title words agree | 68 of 130 | 87% |

The books are the library's own, not suggestions, and the thresholds were chosen on the same library, so another one
may do worse. The windows of thirteen topics were also read by eye.

## What is still weak

- Without the bge-m3 model the window is less sure and shows less.
- Open Syllabus counts mostly English-language courses, so the lists of the headings lean to them too.
- A small topic whose name is like no heading of the list still gets few books.
- A word with a sense that `otherSenses` does not list still brings the wrong books, until the person says so.
- A name printed wrongly in both the library and the catalogue can still hide that a book is owned.
