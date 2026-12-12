# Syntax highlighting: the editor's hook for a highlighter

p8vi's editor can colour the text it shows, with a highlighter that the
program brings.  p8vi itself doesn't highlight: its own highlighter
(`src/highlight.p8`) does nothing, and no build of p8vi has any of the
code below in it.  A program that uses p8vi's editor, for example an IDE,
puts its own `highlight.p8` in front of that one, and the editor colours
each row as it draws it.

It works on the C64 (the colour RAM) and the Commander X16 (VERA's colour
bytes).  It needs room, so it is meant for the builds with the most:

- **the C64** with an REU, the text on p8c's xmem and the code in
  overlays, with the OSCII font (`p8vi-ovlfont`, `src/p8vi_c64ovlfont.p8`);
- **the X16** in ISO mode with the page store and overlays
  (`p8vi-cx16isoovl`, `src/p8vi_cx16isoovl.p8`).

Not the builds that keep the text in a gap buffer in main RAM.

## What the highlighter is given

The editor draws the text a screen row at a time.  A long line wraps
onto more rows.  For each row it draws, it calls:

```
sub row(ubyte state, pointer text, ubyte n, bool line_end, pointer colours) -> ubyte
```

- `text`, `n`: the row's characters, as they are in the text (PETSCII,
  or ISO on the X16's ISO build), without the line ending.
- `colours`: where the highlighter puts one colour (0-15, the C64's and
  the X16's palette) for each of the `n` characters.  The rest of the row
  is the screen's plain colour.
- `state`: what the row starts in the middle of.  This is one byte that
  the highlighter chooses the meaning of, 0 for nothing: inside a
  comment, inside a string.  Something can begin on one row and go on onto
  the next ones.  The row then can't be coloured from its own characters
  alone, and the state says what came before.
- `line_end`: true if the row ends its line (or the text), false if the
  line goes on on the next row.  A string or a comment that ends with
  its line ends here; on a wrapped row it goes on.
- It returns the state the row ends in.  The editor passes it to the
  next row.

Most rows start and end in state 0.  The state matters only where
something crosses the end of a row.

The editor also asks, now and then:

```
sub sync(uword position) -> ubyte
```

This returns the state at `position`, the start of a screen row, from the
text before it.  It is used for the top row of the screen when nothing
above it has been drawn: when the screen is drawn again (a jump, a
search, a new file, Ctrl-L) or scrolls down a row.  The highlighter reads
the text with `buffer.get()` and `buffer.copy_out()`.  The simplest
version goes over the text from position 0.  A faster one keeps the
state at some positions it has seen.  It has to give the same state
that `row()` would reach, row after row from the start.

And a constant:

```
const bool ENABLED = true
```

## What the editor does with the states

It keeps the state each screen row starts and ends in, and the states the
rows on the screen were drawn with.  After an edit, a row whose
text didn't change is drawn again only if it now starts in another
state.  So typing `/*` colours the rows below it as a comment, and
deleting it colours them back.  A row of text moves on the screen
with its colours when the screen scrolls; only the rows that come in
are coloured.  When the screen scrolls down (rows come in at the top),
the rows below are drawn again only if the new rows end in another
state than the old top row started in.

Typing on a row colours that row (and the ones after it, if its end
state changes).  It does not colour the whole screen.

## Writing a highlighter

- **Colour a row from its characters and its state only.**  The same
  text must get the same colours however it is cut into rows.  A word
  cut by the edge of the screen is the end of one row and the start of
  the next: if it must be coloured as one word, keep what is needed in
  the state.
- **Nested comments** (Prog8's `/* */` nest) keep their depth in the
  state.
- **Two-character marks** (`/*`, `*/`) can be cut by the edge of a row
  too: keep "the last character was `/`" in the state, or accept that
  such a mark at the edge isn't seen.
- **Speed:** `row()` is called for every row drawn, up to 25 rows (60 on
  the X16) when the screen is drawn again.  On the C64 a row of 40
  characters should take well under a millisecond.  `sync()` runs before
  a whole screen is drawn, so a long text wants the faster kind.
- **Room:** the editor's part is about 1.3 KB of code on the C64 (980
  bytes more in `view`, `src/editor.p8`, and 320 in `src/hlscreen.p8`)
  and 140 bytes of data.
  In the overlay builds it is in overlay 1 with the rest of `view`; the
  highlighter can be there too if it fits, or in main RAM.  It must not
  be in another overlay: it is called for every row.

## Putting it in a program

- A program with its own copy of p8vi's editor (as uilib has) copies
  `src/editor.p8` with `src/highlight.p8` (the one that does nothing:
  the editor imports it, and the program's own goes in front of it) and
  `src/hlscreen.p8`.  The text store's files are in `docs/TEXT-STORE.md`.
  A wide build (32-bit positions, `src/postype.p8`) also needs
  `highlight` in the modules it copies wide (the Makefile's `WIDEMODS`).
- Your `highlight.p8` goes in a source directory before p8vi's `src`
  (`-srcdirs "mine:src:src/c64xmem:src/c64"`).  It has the block
  `highlight` with `ENABLED`, `row()` and `sync()`.
- In an overlay build, add `hlscreen` (and your `highlight`, if it fits)
  to the overlay that has `view`:
  `%overlay 1, view, hlscreen`.
- The colours are written by `src/hlscreen.p8` (`init`, `put_colours`,
  `scroll_colours`).  It reads the screen's plain colour when the screen
  is first drawn (`hlscreen.plain`; your highlighter can use it for plain
  text).
- On the X16's ISO build the program is compiled from ISO copies
  (`tools/encode_copy.py`): copy your directory too, as
  `build/p8vi-lite16.prg` does in the Makefile.

## The tests

`tests/highlight/highlight.p8` is a highlighter with a few rules that try
the states: `[ ]` comments that nest, `"` strings and `;` comments that end
with their line, and digits.  It is in two test builds, not in the
release:

- **p8vi-lite64**: `p8vi-ovlfont` with it (`tests/highlight/p8vi_lite64.p8`).
  `make test-lite64` runs `tests/vice/hltest.py`: each suite types its
  keys, reads the colour RAM and the editor's rows (where each screen
  row's text is), saves the text, and works out with the same rules in
  Python what colour each character should have.  Edits, undo, joins,
  jumps into a comment, scrolling a row at a time both ways, and how many
  rows typing colours.  Then `p8vi-ovlfont`'s editing suites on the same
  build.
- **p8vi-lite16**: `p8vi-cx16isoovl` with it (`tests/highlight/p8vi_lite16.p8`).
  There is no X16 harness yet: it was tried by hand in x16emu (colours,
  a `[` typed at the top, scrolling).

Every other build is the same, byte for byte, as without the hook.
