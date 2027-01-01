# The first three books of a new shelf

A topic's cart gathers books like those on its shelf, and asks for three of them (`BookCarts.fewestSeeds`). A new topic has
none, so it had no help at all. Until it has three, its name speaks for it (`TopicStart`).

## The rule

- **The name is read in up to three ways**: the words the person adds (**In other words…**), the name itself, and the
  librarians' heading for each (`SubjectHeadings`), which is how a Greek name finds English books. Each way ranks the books
  by meaning, and a title with the name's words counts for a little more. The cart takes the first of each, then the second of each.
- **A heading is asked only where the name is near no book**, under 0.65. *Pattern and texture algorithms* took the
  heading of *pattern*, and half its cart was books on ornament.
- **One or two books on the shelf** are one more way, beside the name. **Three** take its place.
- **Not for This Shelf** takes the book away, and puts those like it further back: 0.2 of their likeness to it is taken off.
- **Books filed by hand elsewhere are offered**, with their pin: a new shelf is most often made out of others. They move one by one, by a click.
- **A shelf begun while Zetesis is open keeps this cart until it has twelve books**; then the usual one comes.
- **Papers are not offered to a shelf with fewer than three books**, while there are enough books: they would go to their own room and leave it empty.
- **The person can choose any book**: an empty place and the cart's **Find a Book** open the library (`LibraryFinder`). Title and
  author are looked through first (`BookFinder`, the round table's search too); below come the books that have the words in their
  pages, from the same index as the search of the shelves, which stays as it was.
- **Without the model** only the words of the titles answer.

## How it was measured

On 1 January 2027, on the library Zetesis was made for. Each topic was taken for a new one, and the first 12 books its name
alone brought were compared with those its owner has in it.

| Topic | Of 12 |
| --- | --- |
| Ισλαμική Τέχνη; Steve Jobs & Apple | 12 |
| Υφάσματα; Τυπογραφία; Μαθηματικά | 10 |
| Cinema | 8 |
| Φωτογραφία; Χρώμα | 7 |
| Εικονογράφηση & Κόμικς | 2 |
| Αρχιτεκτονική; Ασιατική Τέχνη & Design | 1 |
| CLASSICAL MOSAICS | 0 |

A book counts as wrong when it stands under another topic, even where it would fit: *Architectural geometry* is under digital art.

The worth of a refusal was chosen with three books of a topic taken by chance, 20 times for each of ten topics, and the first
wrong book refused each time. The share of right books among the first 12:

| Refused | Only taken away | 0.2 taken off | 0.35 | 0.5 |
| --- | --- | --- | --- | --- |
| 1 | 69% | 71% | 69% | 63% |
| 2 | 71% | 74% | 73% | 68% |
| 4 | 75% | 79% | 77% | 74% |

## What is still weak

- A name that is near no book of the library still brings its nearest ones, if they are at 0.5 or more.
- The thresholds were chosen on this one library.
