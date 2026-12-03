; BANKTEST.COM: read-only native DMA test, nonbanked CP/M 3, >=256 KiB.
; Run with a boot disk present. The current execution bank stays fixed
; during each mailbox request. Restore all touched memory before BDOS.
        org 0x100
start:  ld sp,stacktop
        di
        ld a,0x0b
        call iocall
        or a
        jp nz,fail
        ld a,(0xfbf9)
        cp 2
        jp nc,fail
        ld (fixed),a
        ld a,(0xfbf4)
        ld (0xfbf8),a
        xor a
        ld (0xfbfa),a
        ld (0xfbfc),a
        ld (0xfbfd),a
        inc a
        ld (0xfbfb),a
        ld a,(fixed)
        ld (0xfbf3),a
        ld hl,expected
        call readrec
        or a
        jp nz,fail
        ld hl,addresses
        ld (nextaddr),hl
        ld a,4
        ld (remaining),a
next:   ld hl,(nextaddr)
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (nextaddr),hl
        ex de,hl
        ld (target),hl
        ; Save the destination bytes (including any fixed portion).
        ld a,2
        ld (0xfd2f),a
        ld de,saved
        ld bc,128
        ldir
        ld hl,(target)
        ld de,expected
        ld b,128
poison: ld a,(de)
        cpl
        ld (hl),a
        inc hl
        inc de
        djnz poison
        ; Native transfer must target bank 2 while CPU selects fixed bank.
        ld a,(fixed)
        ld (0xfd2f),a
        ld a,2
        ld (0xfbf3),a
        ld hl,(target)
        call readrec
        ld (result),a
        ld a,2
        ld (0xfd2f),a
        ld hl,(target)
        ld de,expected
        ld b,128
compare:
        ld a,(de)
        cp (hl)
        jr nz,mismatch
        inc hl
        inc de
        djnz compare
        jr restore
mismatch:
        ld a,1
        ld (result),a
restore:
        ld hl,saved
        ld de,(target)
        ld bc,128
        ldir
        ld a,(fixed)
        ld (0xfd2f),a
        ld (0xfbf3),a
        ld a,(result)
        or a
        jr nz,fail
        ld hl,remaining
        dec (hl)
        jr nz,next
        ld de,passmsg
        jr print
fail:   ld de,failmsg
print:  ld c,9
        call 5
        jp 0
readrec:
        ld a,h
        ld (0xfbfe),a
        ld a,l
        ld (0xfbff),a
        ld a,1
iocall: ld (0xfbf6),a
        xor a
        ld (0xfd05),a
        nop
        ld a,(0xfbf7)
        ret
addresses:
        dw 0x5001,0x3fc1,0x5fc1,0xbfc1
fixed:  db 0
remaining: db 0
result: db 0
nextaddr: dw 0
target: dw 0
passmsg: db "BANKTEST PASS",13,10,36
failmsg: db "BANKTEST FAIL",13,10,36
expected: ds 128
saved: ds 128
        ds 128
stacktop:
