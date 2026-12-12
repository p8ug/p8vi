;
; the colours of syntax highlighting on the screen (docs/HIGHLIGHT.md): the
; C64's colour RAM, the X16's VERA colour bytes.  The view uses these only
; when a highlighter is enabled (highlight.ENABLED), so builds without one
; have none of it.  On other targets they do nothing.  (Prog8 with the
; machines' addresses, not assembler: every target compiles this module)
;
hlscreen {
    %option ignore_unused

    ubyte plain     ; the screen's text colour (0-15): rows and columns without text
    ubyte bg        ; (the X16) the background colour, in the high nibble

    ; the C64's colour RAM: the same place wherever the screen is
    const uword C64_COLOURS = $d800
    const ubyte C64_COLUMNS = 40
    ; the X16's VERA: its registers, and the text screen at $1b000 in its
    ; memory, 256 bytes a row, each character followed by its colour byte
    const uword VERA_ADDR_L = $9f20
    const uword VERA_ADDR_M = $9f21
    const uword VERA_ADDR_H = $9f22
    const uword VERA_DATA0 = $9f23
    const uword VERA_DATA1 = $9f24
    const uword VERA_CTRL = $9f25
    const ubyte X16_SCREEN_M = $b0      ; $1b000's middle byte
    const ubyte X16_SCREEN_H = $01      ; and its bank
    const ubyte VERA_STEP_2 = $20       ; (ADDR_H) the address goes up by 2

    ; remember the screen's colours (when it shows nothing coloured yet)
    sub init() {
        if sys.target == 64 {
            plain = @($0286) & 15       ; the KERNAL's text colour
        } else if sys.target == 16 {
            ; the colour byte of the top left character
            vera_row(0, 0)
            ubyte attr = @(VERA_DATA0)
            plain = attr & 15
            bg = attr & $f0
        }
    }

    ; the colours of screen row r: n colours from colours, from column col,
    ; and the plain colour before col and after them
    sub put_colours(ubyte r, ubyte col, pointer colours, ubyte n) {
        ubyte i
        ubyte c
        ubyte end = col + n
        uword at
        if sys.target == 64 {
            at = C64_COLOURS + (r as uword) * C64_COLUMNS
            for i in 0 to main.SCREEN_WIDTH - 1 {
                c = plain
                if i >= col and i < end
                    c = colours[i - col]
                @(at + i) = c
            }
        } else if sys.target == 16 {
            vera_row(0, r)
            for i in 0 to main.SCREEN_WIDTH - 1 {
                c = plain
                if i >= col and i < end
                    c = colours[i - col] & 15
                @(VERA_DATA0) = c | bg
            }
        }
    }

    ; move the colours of screen rows as platform.scroll_rows moves their
    ; characters (up: row first+count to first ... last to last-count;
    ; down: first to first+count ... last-count to last)
    sub scroll_colours(ubyte first, ubyte last, ubyte count, bool up) {
        ubyte r
        if up {
            for r in first to last - count
                copy_row(r + count, r)
        } else {
            for r in last downto first + count
                copy_row(r - count, r)
        }
    }

    ; the colours of screen row source to row dest
    sub copy_row(ubyte source, ubyte dest) {
        ubyte i
        if sys.target == 64 {
            sys.memcopy(C64_COLOURS + (source as uword) * C64_COLUMNS,
                        C64_COLOURS + (dest as uword) * C64_COLUMNS, C64_COLUMNS)
        } else if sys.target == 16 {
            ; port 0 reads row source's colour bytes, port 1 writes row dest's
            vera_row(1, dest)
            vera_row(0, source)
            repeat main.SCREEN_WIDTH
                @(VERA_DATA1) = @(VERA_DATA0)
        }
    }

    ; (the X16) VERA's data port port at the first colour byte of row r,
    ; going up by 2: the row's colour bytes.  leaves port 0 chosen
    sub vera_row(ubyte port, ubyte r) {
        @(VERA_CTRL) = port
        @(VERA_ADDR_H) = X16_SCREEN_H | VERA_STEP_2
        @(VERA_ADDR_M) = X16_SCREEN_M + r
        @(VERA_ADDR_L) = 1
        @(VERA_CTRL) = 0
    }
}
