# How Zetesis files a book by itself

On 29 December 2026 the shelf *Human Machine Interface* of the library Zetesis was made for held 244 entries, nearly
all on type, newspapers and graphic design. Nobody had put them there. A few books had come with a folder of that name;
the rest were voted in by the books nearest to them, which had been voted in themselves. Without the votes of guesses,
none of the 181 loose books was clearly of that shelf.

## The rule

- **A guess does not vouch for the next guess.** A person's word is a topic chosen in the app, or a folder with the
  topic's name. Where a topic has three such books, only they speak for it. Where it has fewer, its guesses speak too,
  at half the weight: a new library has nothing else.
- **The witnesses are heard together.** The text: the topics of the 15 nearest books. The name: how near the topic's own
  name is. The librarians' number of the book, where it is known (below). The shares are multiplied, each to the power of its weight.
- **A new book is filed when they are sure**, 0.7 or more, and the nearest book is close enough, 0.65.
- **An older guess is judged again, once for each version of the rule.** It moves where they are sure; or to the likeliest
  topic, when almost nothing (0.1 or less) speaks for where it is. The topic it had stays in `topics.json` under `was`.
- What a person placed is never moved. A guess that a person moved or accepted in bulk is not judged again by the same rule,
  and the only book of a topic is not taken from it: nothing else can speak for that topic.

The code is in `EngineSwift/Witnesses.swift` and `EngineSwift/TopicGuess.swift`. The app's suggestions vote by the same text rule
(`TopicAdvisor`), without the names.

## How it was measured

Every book sorted by hand was taken out and filed from the others.

| Rule | Books filed | Right |
| --- | --- | --- |
| Before: guesses vote too, share 0.6, closeness 0.7 | 57% | 93.6% |
| Now: text and name, 0.7 sure, closeness 0.65 | 75% | 92.5% |
| The same with closeness 0.7 | 58% | 94.0% |

On a copy of the library's topics, 842 guesses were judged and 300 moved. Human Machine Interface went from 244 entries to
64: 40 from its folder, and 24 guesses. When hand-sorted books were taken for guesses, 7.7% of them would have been moved
from the topic their owner chose.

The thresholds were chosen on this one library, so another may do worse.

## The third witness: the librarians

Dewey and Library of Congress numbers, from Open Library (`Engine/catalogue.py`). Books that were given the same or a near
number speak for their topics; each further sign of the class in common counts three times as much, and a class of few books more than one
of many. The weight is 0.5. Measured as above, on the 481 hand-sorted books whose number was known:

| Heard | Books filed | Right |
| --- | --- | --- |
| Text and name | 70.9% | 91.8% |
| Text, name and number | 78.2% | 92.6% |

Weights from 0.35 to 0.9 did about as well; from 1.2 up, more books were filed wrongly.

- **What goes out.** The ISBNs a book prints of itself; if those are not known, its main title and its author's surname. Papers
  are not asked about, nor, without an ISBN, what has no author or fewer than 49 pages: that is a letter or a contract as often as a
  book. The engine writes the questions and never uses the internet; the app asks
  them through `OpenWeb`, when the person has the shop window's internet on.
- **Who had it on before** agreed only to questions about books they lack, so they are asked once, in the shop window
  (`WindowDesk.asksAboutOwnBooks`), and nothing goes out until they answer.
- **What is kept** is in `<library>.catalogue.json` beside the index: the numbers, and which books have none. No book is asked
  about again unless its title or author changes.
- **When they are used.** Once 95% of the books have been asked about. A question that fails is put again another day, and its
  books are not taken for unknown. Then each guess is judged once more, with its number. Books
  added later are filed by text and name, and judged again when their number comes.

The app's suggestions (`TopicAdvisor`) do not hear this witness.
