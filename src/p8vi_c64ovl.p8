; p8vi - a vi for 8-bit computers, written in Prog8.
; the C64 overlay test build (p8vi-c64ovl): the xmem test build
; (p8vi-c64xmem: the page store on p8c's xmem and xpages, src/c64xmem) with
; part of its code in overlays (p8p8's %overlay, docs/OVERLAYS.md there).
; Both need an REU.  p8c writes p8vi-c64ovl.prg and p8vi-c64ovl.non: both go
; on the disk.  The first run after the machine is switched on reads the
; .non into the REU (platform.init says "loading"); later runs find the
; overlays there.  Not in the release.

%import editor
%zeropage basicsafe

; The overlays: their code is in the REU and is copied into the window at
; $c000-$cfdf (4 KB) while it runs, so the program, its data and the page
; slots end below $c000 (src/c64/platform.p8).  Switching to another
; overlay copies 4 KB (about 4 ms).  Normal editing only draws (overlay 1);
; the : commands (3) and the file commands (2) switch.  (Unlike the X16's,
; load_file can be here: the pages are in slots in main RAM, not the window)
%overlay 1, view, platform.load_overlays
%overlay 2, main.load_file, main.translate_text, main.save_file, main.write_text, main.dir_cmd
%overlay 2, main.edit_cmd, main.write_cmd, main.recover_cmd, main.read_cmd
%overlay 3, main.execute, main.subst_cmd, main.lines_range, main.set_cmd, main.read_address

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
    const bool FONT = false     ; the C64 font build: oscii.fnt shows the ASCII characters (src/c64/font.p8)
    const bool ISO = false     ; (the X16) ISO mode: the text, keys and screen in ISO-8859-15, not PETSCII (p8vi-cx16iso)
    const bool NUMBER = false   ; :set number: line numbers in front of the lines (about 750 bytes; off: without an REU the text had 1 KB)
    const bool LINE_CMDS = true    ; :[range]d and :[range]y, with SUBST's ranges (about 180 bytes)
    const bool SWITCH = false    ; (the C128) the 40/80 DISPLAY key switches the screen while p8vi runs
    const bool PREFIX = true     ; :w keeps a drive or path prefix (0:name, //dir/:name) for the safe save (164 bytes)
    const bool CTRL_AT = false    ; @ then a letter is Ctrl + the letter in normal mode (for keyboards without Ctrl)
    const bool MARKS = true     ; ma, 'a, `a: vi's marks a-z (28 buffer marks instead of 2)
    const bool Z_VIEW = true    ; zt zz zb: the cursor row at the top, middle or bottom of the screen
}

; features.FONT again, for the assembler (charset.p8's tables).  In main:
; Prog8 leaves the features block out, asm and all (bugs/block_asm_dropped.p8)
main {
    %option merge
    %asm {{
FONT = 0
    }}
}
