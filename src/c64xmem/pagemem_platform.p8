%import xpages

;
; pagemem for the xmem test build (p8vi-c64xmem): the C64 REU build's page
; store (src/c64reu/pagemem_platform.p8) on the library's xmem and xpages
; (p8c's lib/docs/xmem.md).  The two header slots and the pages are in a
; kept region "p8vi": other programs that use xmem (overlays, a library's
; saved screens) share the REU with it, and the text is found again after a
; reset, also by the host's tools/reucat.py (reucat.py reu.img p8vi).
; xpages copies a page into one of up to SLOTS cache slots in main RAM to be
; used, the least recently used written back first if it was changed.  Only
; the last page mapped is sure to stay in its slot.  It needs an REU (with
; so little main RAM free, pages there would give only 2 KB of text).
;
; The library costs about 4.5 KB more than p8vi's own reu and slot code, so
; there is room for fewer slots: as many as fit, up to SLOTS.
;
pagemem {
    const uword NO_PAGE = $ffff
    ; bytes per page
    const uword PAGE_SIZE = 1024
    ; changed pages are copies that have to be written back
    const bool WRITE_BACK = true
    ; (a page can't fail to be written here: see src/diskpage)
    const bool CAN_FAIL = false
    const bool failed = false
    sub retry() -> bool {
        return true
    }
    ; most pages the page store has room for
    const ubyte MAX_PAGES = 255
    ; SCRATCH_SIZE bytes for the page store's buffers
    const uword SCRATCH_SIZE = 768
    uword scratch = memory("pagescratch", SCRATCH_SIZE, 0) as uword
    const ubyte SLOTS = 4
    const uword HEADER_SIZE = 1024
    ; the region's pages before page id 0: the two header slots
    const uword HEADER_PAGES = 2 * HEADER_SIZE / PAGE_SIZE

    ubyte[xpages.STATE] pages   ; xpages's state
    long region                 ; the kept region: headers, then the pages
    ; (always: edtest.py's reu-in-use check reads it)
    bool in_reu
    ; the pages survive a reset: there are headers
    const bool persistent = true

    ; find the memory for the pages: a kept region in the REU, with up to
    ; SLOTS pages of main RAM from start for the slots.  returns how many
    ; pages there are (at most max_pages).  without an REU, or without
    ; room in it, xmem says what is needed and p8vi ends.
    ; (nothing is written to the REU before the store has looked for a text
    ; to recover: init() and keep() of a region that is there write nothing)
    sub init(uword start, uword top, uword page_size, ubyte max_pages) -> uword {
        uword n = max_pages
        ubyte slots = SLOTS
        if (top - start) / page_size < SLOTS
            slots = lsb((top - start) / page_size)
        if xmem.init() {
            ; as many pages as there is room for, less the headers
            long room = xmem.free() / page_size
            if room < n + HEADER_PAGES and room > HEADER_PAGES
                n = lsw(room) - HEADER_PAGES
        }
        region = xmem.keep("p8vi", (n + HEADER_PAGES) as long * page_size)
        if region == 0 {
            txt.print("p8vi needs an reu with room\n")
            sys.exit(1)
        }
        if xmem.found {
            ; (an earlier run's: its size, which may differ)
            n = lsw(xmem.region_size / page_size) - HEADER_PAGES
        } else {
            ; new: old bytes there must not look like a header
            xmem.fill(region, 2 * HEADER_SIZE, 0)
        }
        if n > max_pages
            n = max_pages
        xpages.make(&pages, region + 2 * HEADER_SIZE, n, page_size, start, slots)
        in_reu = true
        return n
    }

    ; the address of page id until the next map()
    uword last_id = NO_PAGE     ; the page mapped last
    uword last_addr             ; its address
    sub map(ubyte id) -> uword {
        if id != last_id {
            last_id = id
            last_addr = xpages.map(&pages, id)
        }
        return last_addr
    }

    ; copy count bytes from src to header slot h at offset, or (get) from
    ; there to dest
    sub header_put(ubyte h, uword offset, uword src, uword count) {
        if count != 0
            xmem.stash(src, region + h * HEADER_SIZE + offset, count)
    }

    sub header_get(ubyte h, uword offset, uword dest, uword count) {
        if count != 0
            xmem.fetch(dest, region + h * HEADER_SIZE + offset, count)
    }

    ; the page mapped last was written to
    sub changed() {
        xpages.changed(&pages)
    }

    ; write changed pages back to the REU
    sub sync() {
        xpages.sync(&pages)
    }
}
