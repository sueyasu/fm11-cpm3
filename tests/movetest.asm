; MOVETEST.COM -- nonbanked CP/M 3, 256 KiB or more.
; Code and stack remain below 4000h; bank 2/3 are not allocated by BDOS.
        org 0x100
        ld sp,stacktop
        di
        ld hl,(1)
        ld de,72
        add hl,de
        ld (move+1),hl
        ld de,6
        add hl,de
        ld (select+1),hl
        ld de,6
        add hl,de
        ld (xmove+1),hl
        ; Save the two independent middle-window buffers.
        ld a,2
        call select
        ld hl,0x5000
        ld de,save2
        ld bc,256
        ldir
        ld a,3
        call select
        ld hl,0x5000
        ld de,save3
        ld bc,256
        ldir
        xor a
        call select
        ld hl,0x5000
        ld de,save0
        ld bc,256
        ldir
        ; Different sentinels distinguish all three physical banks.
        ld a,0x19
        ld (0x5000),a
        ld a,2
        call select
        ld hl,0x5000
        ld b,128
        ld a,0x35
fill2:  ld (hl),a
        inc hl
        inc a
        djnz fill2
        ld a,3
        call select
        ld hl,0x5000
        ld b,128
        ld a,0xcc
fill3:  ld (hl),a
        inc hl
        djnz fill3
        xor a
        call select
        ld a,(0x5000)
        cp 0x19
        jp nz,bad
        ; Source bank 2 -> destination bank 3, execution bank 0.
        ld bc,0x0302
        call xmove
        ld de,0x5000
        ld hl,0x5000
        ld bc,128
        call move
        ld a,b
        or c
        jp nz,bad
        ld a,d
        cp 0x50
        jp nz,bad
        ld a,e
        cp 0x80
        jp nz,bad
        ld a,h
        cp 0x50
        jp nz,bad
        ld a,l
        cp 0x80
        jp nz,bad
        ld a,(0x5000)
        cp 0x19
        jp nz,bad
        ld a,3
        call select
        ld hl,0x5000
        ld b,128
        ld a,0x35
check3: cp (hl)
        jp nz,bad
        inc a
        inc hl
        djnz check3
        ; Next MOVE must be local to bank 3 (XMOVE consumed).
        ld de,0x5000
        ld hl,0x5080
        ld bc,128
        call move
        ld hl,0x5080
        ld b,128
        ld a,0x35
checklocal:
        cp (hl)
        jp nz,bad
        inc a
        inc hl
        djnz checklocal
        ; Same-bank XMOVE must restore execution bank 0.
        xor a
        call select
        ld bc,0x0202
        call xmove
        ld de,0x5000
        ld hl,0x5080
        ld bc,128
        call move
        ld a,(0x5000)
        cp 0x19
        jp nz,bad
        ld a,2
        call select
        ld hl,0x5080
        ld b,128
        ld a,0x35
check2: cp (hl)
        jp nz,bad
        inc a
        inc hl
        djnz check2
        ; Zero-length MOVE also consumes pending XMOVE.
        xor a
        call select
        ld bc,0x0302
        call xmove
        ld bc,0
        call move
        ld de,0x5000
        ld hl,0x5001
        ld bc,1
        call move
        ld a,(0x5001)
        cp 0x19
        jp nz,bad
        xor a
        jr cleanup
bad:    ld a,1
cleanup:
        ld (result),a
        ld a,2
        call select
        ld hl,save2
        ld de,0x5000
        ld bc,256
        ldir
        ld a,3
        call select
        ld hl,save3
        ld de,0x5000
        ld bc,256
        ldir
        xor a
        call select
        ld hl,save0
        ld de,0x5000
        ld bc,256
        ldir
        ld de,passmsg
        ld a,(result)
        or a
        jr z,print
        ld de,failmsg
print:  ld c,9
        call 5
        jp 0
move:   jp 0
select: jp 0
xmove:  jp 0
result: db 0
passmsg: db "MOVETEST PASS",13,10,36
failmsg: db "MOVETEST FAIL",13,10,36
save0:  ds 256
save2:  ds 256
save3:  ds 256
        ds 128
stacktop:
