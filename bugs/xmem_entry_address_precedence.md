# xmem: catalog entries at $0800, over overlay 1

Fixed in p8c on 2026-12-08 (make test-c64ovl passes with the installed library).

p8c (p8p8 0.11.2-dev, 2026-12-08), library `common/shared_xmem.p8`, line 376:

```prog8
sub entry_address(ubyte slot) -> long {
    return catalog_at(base_page, ENTRIES_AT + slot as uword * ENTRY_SIZE)
}
```

`as` has a lower precedence than `+` and `*`, so this is
`(ENTRIES_AT + slot) as uword * ENTRY_SIZE` = `$0800 + slot * 32`, not
`$0040 + slot * 32`.  The catalog's 126 entries are at area + $0800 to
$17bf, not $0040 to $0fff.

Seen in an REU image of p8vi-c64ovl (a 512 KB REU, area at 0): the "P8VI"
entry (slot 1) at $0820, and `ensure()`'s clearing of the entries wrote
4032 zeros from $0800 to $17bf.  Overlay 1 is at $1000: its first 1984
bytes were zeroed after the loader had put it there.  The program ran
while overlay 1 stayed in the window (it was brought in before the
catalog was made) and hit a BRK at $c00b (view.refresh) the first time
overlay 1 was brought back from the REU after another overlay.

Programs without overlays don't notice: every program computes the same
wrong address.  tools/reucat.py reading entries at $0040 would not find
them.

The fix:

```prog8
    return catalog_at(base_page, ENTRIES_AT + (slot as uword) * ENTRY_SIZE)
```

With it (a copy of shared_xmem.p8 in front of the library in -srcdirs),
p8vi-c64ovl passes its suites (files 28/29, read-dir only differs in the
directory it reads in: the .non; recovery 2/2; screen 18/18).

Also an existing REU catalog made by the old code has its entries at
$0800: after the fix they are not found (checksums of free slots), so
kept regions of earlier runs are lost once.
