;
; a highlighter for the tests of the editor's hook (docs/HIGHLIGHT.md), in
; the test builds p8vi-lite64 and p8vi-lite16 (-srcdirs puts this directory
; in front of src, whose highlight.p8 does nothing).  Not a language: rules
; that try the hook's states, with characters that are the same in PETSCII
; and ISO.  tests/vice/edtest.py has the same rules (highlight_row()).
;
;   [ ... ]   a comment, nested: the state keeps the depth
;   " ... "   a string, to the end of the line
;   ;         a comment to the end of the line
;   0-9       a digit (outside the three above)
;
; A string or a ; comment ends with its line, not with its row: on a long
; line they go on on the next row.  A [ comment goes on to its ].
;
highlight {
    %option ignore_unused

    const bool ENABLED = true

    ; the colours (the C64's and the X16's palette); hlscreen.plain for the rest
    const ubyte DIGIT = 8       ; orange (not a usual text colour: white, yellow, light blue)
    const ubyte STRING = 5      ; green
    const ubyte LINE = 3        ; cyan
    const ubyte BLOCK = 10      ; light red

    ; the state: the depth of [ comments in bits 0-5, and
    const ubyte IN_LINE = $40       ; in a ; comment
    const ubyte IN_STRING = $80     ; in a string
    const ubyte DEPTH = $3f

    uword calls     ; how many rows were given colours (the tests read it)

    sub row(ubyte state, pointer text, ubyte n, bool line_end, pointer colours) -> ubyte {
        ubyte i
        calls++
        if n != 0 {
            for i in 0 to n - 1 {
                state = step(state, text[i])
                colours[i] = colour
            }
        }
        if line_end
            state &= DEPTH
        return state
    }

    ; the whole text up to position, a piece at a time
    sub sync(uword position) -> ubyte {
        ubyte[64] piece
        uword at = 0
        ubyte state = 0
        ubyte count
        ubyte i
        while at < position {
            count = 64
            if position - at < 64
                count = lsb(position - at)
            void buffer.copy_out(at, count, &piece)
            for i in 0 to count - 1 {
                if piece[i] == buffer.eol
                    state &= DEPTH
                else
                    state = step(state, piece[i])
            }
            at += count
        }
        return state
    }

    ubyte colour    ; step()'s colour for the character

    ; the state after character c, and its colour in colour
    sub step(ubyte state, ubyte c) -> ubyte {
        if state & IN_LINE != 0 {
            colour = LINE
        } else if state & IN_STRING != 0 {
            colour = STRING
            if c == '"'
                state = 0
        } else if state != 0 {
            colour = BLOCK
            if c == '[' and state < DEPTH
                state++
            else if c == ']'
                state--
        } else if c == '[' {
            colour = BLOCK
            state = 1
        } else if c == '"' {
            colour = STRING
            state = IN_STRING
        } else if c == ';' {
            colour = LINE
            state = IN_LINE
        } else if c >= '0' and c <= '9' {
            colour = DIGIT
        } else {
            colour = hlscreen.plain
        }
        return state
    }
}
