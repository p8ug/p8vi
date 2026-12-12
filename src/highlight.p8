;
; syntax highlighting: the editor's hook for a highlighter (docs/HIGHLIGHT.md).
; This one does nothing: ENABLED is false, and no code for highlighting is
; in the program.  A program that highlights puts its own highlight.p8 in
; front of this one with -srcdirs (as the tests do, tests/highlight), with
; ENABLED true and the same subroutines.
;
highlight {
    %option ignore_unused

    ; whether the editor colours the text
    const bool ENABLED = false

    ; give the n characters of a screen row at text their colours (0-15,
    ; one per character, to colours), starting in state: what the row
    ; starts in the middle of (a comment, a string; 0: nothing).  line_end
    ; is true if the row ends its line (or the text), false if the line
    ; goes on on the next row.  returns the state the row ends in.
    sub row(ubyte state, pointer text, ubyte n, bool line_end, pointer colours) -> ubyte {
        return state
    }

    ; the state the screen row that starts at position starts in, from the
    ; text before it (buffer.get(), buffer.copy_out()).  (in a wide build,
    ; src/postype.p8, positions are long: Makefile's WIDEMODS copies this)
    sub sync(uword position) -> ubyte {
        return 0
    }
}
