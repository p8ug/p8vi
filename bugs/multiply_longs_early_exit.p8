; p8c (p8p8 0.11.2-dev, 2026-12-08), 6502 targets (seen on c64 in x64sc): a
; long multiplied by a multiplier whose low byte of each word is 0 after the
; first shift right (512, 1024, $20000 ... but not 256) gives 0.
;
;   p8c -target c64 -o build/mul.prg bugs/multiply_longs_early_exit.p8
;   x64sc -autostartprgmode 1 -autostart build/mul.prg
;
; expected:  257 * 1024 = 00040400
;              3 * 256  = 00000300
; actual:    00000000, and 00000300 (right: 256's bit is in the low byte
;            after one shift)
;
; prog8lib/math.asm, multiply_longs: the early exit after the multiplier's
; shift tests only the low byte of each word of the multiplier:
;
;       lda  P8ZP_SCRATCH_W1
;       ora  P8ZP_SCRATCH_W2
;       beq  _signfix
;
; with 1024 ($0400) both low bytes are 0 after the first shift, so the loop
; stops before the bit in W1+1 is reached.  It needs W1+1 and W2+1 too
; (ora P8ZP_SCRATCH_W1+1 / ora P8ZP_SCRATCH_W2+1).
;
; Fixed in p8c on 2026-12-08 (prints 00040400 now).
;
; Found in p8vi-c64xmem: xmem.keep("p8vi", (n + 2) as long * page_size) got a
; size of 0 (src/c64xmem/pagemem_platform.p8).

%import textio
%zeropage basicsafe

main {
    sub start() {
        uword @shared a = 257
        uword @shared b = 1024
        ubyte @shared c = 3
        uword @shared d = 256
        txt.print_ulhex(a as long * b, false)
        txt.nl()
        txt.print_ulhex(c as long * d, false)
        txt.nl()
    }
}
