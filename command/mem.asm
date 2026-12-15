; MEM.COM - read-only FM-11 CP/M 3 memory report.
        org 0x100
        ld sp,stacktop
        ld c,12
        call 5
        ld a,l
        and 0xf0
        cp 0x30
        jp nz,unsupported
        ; Page zero WBOOT vector is BIOS base + 3.
        ld hl,(1)
        ld de,87
        add hl,de
        ld a,(hl)
        cp 0xc3
        jp nz,unsupported
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        or e
        jp z,unsupported
        ex de,hl
        ld (query+1),hl
        ld a,(hl)
        cp 0xc3
        jp nz,unsupported
        inc hl
        inc hl
        inc hl
        ld de,signature
        ld b,8
sigloop:
        ld a,(de)
        cp (hl)
        jp nz,unsupported
        inc de
        inc hl
        djnz sigloop
        call query
        ld (flags),a
        ld (ramkib),hl
        ld a,b
        or a
        jr nz,knownbanks
        ld a,(flags)
        and 1
        jp nz,unsupported
        xor a
        jr savebanks
knownbanks:
        cp 2
        jp c,unsupported
        cp 17
        jp nc,unsupported
savebanks:
        ld (banks),a
        ld a,c
        cp 2
        jp nc,unsupported
        ld (fixed),a
        ld de,rammsg
        call puts
        ld a,(banks)
        or a
        jr nz,printcapacity
        ld de,unknownram
        call puts
        jr capacitydone
printcapacity:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        call decimal
        ld de,kib
        call puts
capacitydone:
        ld de,sysmsg
        call puts
        ld a,(flags)
        and 1
        ld de,nonbank
        jr z,sysprint
        ld de,banked
sysprint:
        call puts
        ld de,tpamsg
        call puts
        ld hl,(6)
        ld de,0x100
        or a
        sbc hl,de
        push hl
        call decimal
        ld de,bytesmsg
        call puts
        pop hl
        ; KiB rounded down; exact byte count already printed.
        srl h
        rr l
        srl h
        rr l
        ld l,h
        ld h,0
        call decimal
        ld de,kibclose
        call puts
        ld de,hashmsg
        call puts
        ld a,(flags)
        and 2
        call enabled
        ld de,ccpmsg
        call puts
        ld a,(flags)
        and 4
        call enabled
        ld de,ramdiskmsg
        call puts
        ld hl,(ramkib)
        call decimal
        ld de,kib
        call puts
        ld de,fixedmsg
        call puts
        ld a,(fixed)
        ld l,a
        ld h,0
        call decimal
        ld de,nl
        call puts
        ld de,heading
        call puts
        ld a,(flags)
        and 1
        jp z,nonmap
        ld de,osmap
        call puts
        ld de,tpamap
        call puts
        ld a,(banks)
        cp 3
        jp c,done
        ld a,(flags)
        and 2
        jr z,nohashmap
        ld de,hashmap
        call puts
nohashmap:
        ld a,(flags)
        and 4
        jr z,noccpmap
        ld de,ccpmap
        call puts
noccpmap:
        ld hl,(ramkib)
        ld a,h
        or l
        jr z,norammap
        ld de,rammap
        call puts
        ld a,3
        jr extra
norammap:
        ld a,(flags)
        and 6
        ld de,freeall
        jr z,bank2free
        cp 6
        ld de,freeboth
        jr z,bank2free
        cp 2
        ld de,freehash
        jr z,bank2free
        ld de,freeccp
        call puts
        ld de,freeboth
bank2free:
        call puts
        ld a,3
        jr extra
nonmap:
        ld de,nonmap0
        call puts
        ld a,(banks)
        or a
        jp z,done             ; no inferred extra-bank allocation
        ld de,nonmap1
        call puts
        ld a,2
extra:
        ld (nextbank),a
exloop:
        ld a,(nextbank)
        ld b,a
        ld a,(banks)
        cp b
        jr z,done
        jr c,done
        ld l,b
        ld h,0
        call decimal
        ld de,extraentry
        ld hl,(ramkib)
        ld a,h
        or l
        jr z,extraout
        ld de,extraRAM
extraout:
        call puts
        ld hl,nextbank
        inc (hl)
        jr exloop
done:
        jp 0
unsupported:
        ld de,errmsg
        call puts
        jp 0
query:
        jp 0
enabled:
        ld de,offmsg
        jr z,puts
        ld de,onmsg
puts:
        ld c,9
        jp 5
; Print unsigned HL, using decimal divisors. No leading zeroes.
decimal:
        ld bc,10000
        xor a
        ld (started),a
        call digit
        ld bc,1000
        call digit
        ld bc,100
        call digit
        ld bc,10
        call digit
        ld a,l
        add a,'0'
        jp putc
digit:
        ld a,'0'
divloop:
        or a
        sbc hl,bc
        jr c,divdone
        inc a
        jr divloop
divdone:
        add hl,bc
        cp '0'
        jr nz,emit
        push af
        ld a,(started)
        or a
        jr nz,emitpop
        pop af
        ret
emitpop:
        pop af
emit:
        push af
        ld a,1
        ld (started),a
        pop af
putc:
        push hl
        push bc
        push de
        ld e,a
        ld c,2
        call 5
        pop de
        pop bc
        pop hl
        ret
signature: db "FM11MEM",2
ramkib: dw 0
ramdiskmsg: db "RAM disk J:    : $"
rammap: db "2     6480-67FF  Free",13,10,"2     6800-BFFF  RAM disk",13,10,"$"
extraRAM: db "     4000-BFFF  RAM disk",13,10,"$"
flags: db 0
banks: db 0
fixed: db 0
nextbank: db 0
started: db 0
rammsg: db 13,10,"Physical RAM   : $"
unknownram: db "Not detected",13,10,"$"
kib: db " KiB",13,10,"$"
sysmsg: db "System         : $"
banked: db "Banked CP/M 3",13,10,"$"
nonbank: db "Nonbanked CP/M 3",13,10,"$"
tpamsg: db "TPA            : $"
bytesmsg: db " bytes ($"
kibclose: db " KiB)",13,10,"$"
hashmsg: db "Directory hash : $"
ccpmsg: db "CCP cache      : $"
fixedmsg: db "Fixed phys bank: $"
nl: db 13,10,"$"
onmsg: db "Enabled",13,10,"$"
offmsg: db "Disabled",13,10,"$"
heading: db 13,10,"Logical bank / address / usage",13,10,"$"
osmap: db "0     4000-BFFF  System / buffers",13,10,"$"
tpamap: db "1     4000-BFFF  TPA",13,10,"$"
hashmap: db "2     4000-57FF  Directory hash",13,10,"$"
ccpmap: db "2     5800-647F  CCP cache",13,10,"$"
freeall: db "2     4000-BFFF  Free",13,10,"$"
freeboth: db "2     6480-BFFF  Free",13,10,"$"
freehash: db "2     5800-BFFF  Free",13,10,"$"
freeccp: db "2     4000-57FF  Free",13,10,"$"
nonmap0: db "0     4000-BFFF  TPA / system",13,10,"$"
nonmap1: db "1     4000-BFFF  Unallocated",13,10,"$"
extraentry: db "     4000-BFFF  Free",13,10,"$"
errmsg: db 13,10,"MEM requires an FM-11 CP/M 3 BIOS with memory query v2.",13,10,"$"
        ds 128
stacktop:
