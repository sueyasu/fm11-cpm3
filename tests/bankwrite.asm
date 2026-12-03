; BANKWRITE.COM -- nonbanked CP/M 3, >=256 KiB.
; Creates a unique temporary B3TEST.$$$ in current user/drive.
; Writes only its allocated first record, checked against a known pattern.
; Run on a disposable writable disk. Never overwrite an existing test file.
        org 0x100
        ld sp,stacktop
        ld c,25
        call 5
        ld (drive),a
        ld de,fcb
        ld c,15
        call 5
        inc a
        jp nz,exists
        call clearfcb
        ld de,fcb
        ld c,22
        call 5
        inc a
        jp z,fail
        ld hl,original
        ld b,128
        ld a,0x31
fill:   ld (hl),a
        inc a
        inc hl
        djnz fill
        ld de,original
        ld c,26
        call 5
        ld de,fcb
        ld c,21
        call 5
        or a
        jp nz,fail
        ld de,fcb
        ld c,16
        call 5
        inc a
        jp z,fail
        call clearfcb
        ld de,fcb
        ld c,15
        call 5
        inc a
        jp z,fail
        ; Obtain DPB and first allocation block. Only small first blocks
        ; are accepted to keep arithmetic within 16 bits.
        ld c,31
        call 5
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (spt),de
        inc hl
        ld a,(hl)
        ld (shift),a
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)        ; DSM high byte
        ld hl,(fcb+16)
        or a
        jr nz,wordblock
        ld h,0
wordblock:
        ld a,h
        or l
        jp z,fail
        ld a,(shift)
        ld b,a
multiply:
        add hl,hl
        jp c,fail
        djnz multiply
        ld de,(spt)
        ld bc,0
divide: or a
        sbc hl,de
        jr c,divdone
        inc bc
        jr divide
divdone:
        add hl,de
        ld (sector),hl
        ld hl,2
        ld a,(drive)
        cp 8
        jr nz,offset
        push bc
        ld c,31
        call 5
        ld de,13
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        pop bc
offset: add hl,bc
        ld (track),hl
        ; Close and flush before using the low-level interface.
        ld de,fcb
        ld c,16
        call 5
        inc a
        jp z,fail
        ld c,48
        call 5
        or a
        jp nz,fail
        di
        ld hl,(1)
        ld de,24
        add hl,de
        ld (seldsk+1),hl
        ld de,3
        add hl,de
        ld (settrk+1),hl
        add hl,de
        ld (setsec+1),hl
        add hl,de
        ld (setdma+1),hl
        add hl,de
        ld (read+1),hl
        add hl,de
        ld (write+1),hl
        ld de,30
        add hl,de
        ld (flush+1),hl
        ld de,9
        add hl,de
        ld (select+1),hl
        ld de,3
        add hl,de
        ld (setbnk+1),hl
        ld a,(drive)
        ld c,a
        ld e,0
        call seldsk
        ld a,h
        or l
        jp z,fail
        ld bc,(track)
        call settrk
        ld bc,(sector)
        call setsec
        ld bc,verify
        call setdma
        xor a
        call setbnk
        call read
        or a
        jp nz,fail
        ld hl,verify
        ld de,original
        ld b,128
        call compare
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
        ld a,2
        call select
        ld hl,(target)
        ld de,saved
        ld bc,128
        ldir
        ld hl,(target)
        ld de,original
        ld b,128
pattern:
        ld a,(de)
        cpl
        ld (hl),a
        inc hl
        inc de
        djnz pattern
        xor a
        call select
        ld bc,(target)
        call setdma
        ld a,2
        call setbnk
        ld c,0
        call write
        ld (result),a
        ; Restore RAM before testing status, even on error.
        ld a,2
        call select
        ld hl,saved
        ld de,(target)
        ld bc,128
        ldir
        xor a
        call select
        ld a,(result)
        or a
        jp nz,fail
        call flush
        or a
        jp nz,fail
        ; Invalidate native cache so readback reaches the medium.
        ld a,5
        ld (0xfbf6),a
        xor a
        ld (0xfd05),a
        nop
        ld a,(0xfbf7)
        or a
        jp nz,fail
        ld bc,verify
        call setdma
        xor a
        call setbnk
        call read
        or a
        jp nz,fail
        ld hl,verify
        ld de,original
        ld b,128
verifyloop:
        ld a,(de)
        cpl
        cp (hl)
        jp nz,fail
        inc hl
        inc de
        djnz verifyloop
        ; Restore original record, including on each successful iteration.
        ld bc,original
        call setdma
        xor a
        call setbnk
        ld c,0
        call write
        or a
        jp nz,fail
        call flush
        or a
        jp nz,fail
        ld hl,remaining
        dec (hl)
        jp nz,next
        ; Return via warm boot after removal of our temporary file.
        call clearfcb
        ld de,fcb
        ld c,19
        call 5
        inc a
        jp z,fail
        ld de,passmsg
        jr print
compare:
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz compare
        xor a
        ret
clearfcb:
        ld hl,fcb+12
        ld b,24
        xor a
clear:  ld (hl),a
        inc hl
        djnz clear
        ret
exists: ld de,existsmsg
        jr print
fail:   ld de,failmsg
print:  ld c,9
        call 5
        jp 0
seldsk: jp 0
settrk: jp 0
setsec: jp 0
setdma: jp 0
read:   jp 0
write:  jp 0
flush:  jp 0
select: jp 0
setbnk: jp 0
drive:  db 0
shift:  db 0
spt:    dw 0
track:  dw 0
sector: dw 0
target: dw 0
nextaddr: dw 0
remaining: db 0
result: db 0
addresses: dw 0x5001,0x3fc1,0x5fc1,0xbfc1
passmsg: db "BANKWRITE PASS",13,10,36
failmsg: db "BANKWRITE FAIL (check B3TEST.$$$)",13,10,36
existsmsg: db "B3TEST.$$$ already exists; not overwritten",13,10,36
fcb:    db 0,"B3TEST  $$$"
        ds 24
original: ds 128
verify: ds 128
saved: ds 128
        ds 256
stacktop:
