; p8vi - a vi for 8-bit computers, written in Prog8.
; the C64 overlay font test build (p8vi-ovlfont): the overlay test build
; (p8vi-c64ovl, src/p8vi_c64ovl.p8) with the font build's font and features
; (p8vi-c64font).  The overlays' window at $c000-$cfdf leaves the font no
; room in VIC-II bank 3, so with overlays src/c64/font.p8 puts the font at
; $b000 and its screen at $b800, in bank 2, and the program, its data and
; the page slots end below $b000.  More of the code is in overlays than in
; p8vi-c64ovl, for room for 3 page slots.  It needs an REU.  p8c writes
; p8vi-ovlfont.prg and p8vi-ovlfont.non (a name that fits a CBM disk's 16
; characters): both go on the disk, with oscii.fnt.  Not in the release.

%import editor
%zeropage basicsafe

; The overlays: as in p8vi-c64ovl, with the font's start and stop (1), the
; drive's commands (2) and the normal mode commands used less often (3:
; g, %, ~, J, > <, r): each of those switches overlays, about 4 ms.
%overlay 1, view, platform.load_overlays, font
%overlay 2, main.load_file, main.translate_text, main.save_file, main.write_text, main.dir_cmd
%overlay 2, main.edit_cmd, main.write_cmd, main.recover_cmd, main.read_cmd
%overlay 2, main.dos_command, main.read_disk_status, main.dos_cmd
%overlay 3, main.execute, main.subst_cmd, main.lines_range, main.set_cmd, main.read_address
%overlay 3, main.g_command, main.match_bracket, main.toggle_case, main.join_lines, main.shift_lines, main.replace_chars

; which optional features the build has (code for the ones that are off
; is left out of the program)
features {
    const bool SPLASH = true    ; the start screen
    const bool ASCII = true     ; ASCII files translated to PETSCII and back, :set ascii
    const bool CRLF = true      ; CR LF line endings, :set crlf
    const bool SUBST = true     ; :s/old/new/ and line ranges (:%, :1,5, :$)
    const bool REPEAT_SUBST = true    ; & and :s on its own repeat the last :s (needs SUBST)
    const bool DOS = true       ; :@ sends a command to the drive (:@s:name deletes a file)
    const bool FINAL_EOL = true  ; a line ending at the end of a file ends the last line (no empty line after it)
    const bool SCROLL = true     ; scroll the screen one row when the cursor goes just off it (not draw it all again)
    const bool DIR = true       ; :@$ shows the disk directory
    const bool FONT = true      ; the C64 font build: oscii.fnt shows the ASCII characters (src/c64/font.p8)
    const bool ISO = false     ; (the X16) ISO mode: the text, keys and screen in ISO-8859-15, not PETSCII (p8vi-cx16iso)
    const bool NUMBER = false   ; :set number: line numbers in front of the lines (about 750 bytes; off: the REU page slots would not fit)
    const bool LINE_CMDS = false    ; :[range]d and :[range]y, with SUBST's ranges (about 180 bytes; off: the REU page slots would not fit)
    const bool SWITCH = false    ; (the C128) the 40/80 DISPLAY key switches the screen while p8vi runs
    const bool PREFIX = true     ; :w keeps a drive or path prefix (0:name, //dir/:name) for the safe save (164 bytes)
    const bool CTRL_AT = false    ; @ then a letter is Ctrl + the letter in normal mode (for keyboards without Ctrl)
    const bool MARKS = false     ; ma, 'a, `a: vi's marks a-z (28 buffer marks instead of 2; off: as in the font build)
    const bool Z_VIEW = false    ; zt zz zb: the cursor row at the top, middle or bottom of the screen (off: as in the font build)
}

; features.FONT again, for the assembler (charset.p8's tables).  In main:
; Prog8 leaves the features block out, asm and all (bugs/block_asm_dropped.p8)
main {
    %option merge
    %asm {{
FONT = 1
    }}
}
