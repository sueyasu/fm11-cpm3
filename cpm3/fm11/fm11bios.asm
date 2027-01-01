; FM-11 CP/M 3 platform module.
        cseg
        public ?init,?ldccp,?rlccp,?time
        public ?ci,?co,?cist,?cost,?cinit,@ctbl
        public ?move,?xmove,?bank,@dtbl,?fmsync,?meminfo,?rawapi
        extrn @civec,@covec,@aivec,@aovec,@lovec
        extrn @adrv,@trk,@sect,@dma,@cnt,@dbnk,@cbnk
        extrn ?pmsg,?conin
        extrn @date,@hour,@min,@sec,@ccpdrv

dmabank equ 0fbf3h
bootdrv equ 0fbf4h
cmd     equ 0fbf6h
status  equ 0fbf7h
drive   equ 0fbf8h
data    equ 0fbf9h
trackh  equ 0fbfah
trackl  equ 0fbfbh
sectorh equ 0fbfch
sectorl equ 0fbfdh
dmah    equ 0fbfeh
dmal    equ 0fbffh
cpuctl  equ 0fd05h
bankreg equ 0fd2fh
; Nonbanked build keeps logical bank zero in the native fixed bank.
; Banked generation will change this to 1 (bank zero opposite fixed bank).
bankmode equ 0
dynhash equ 0

?init:  mvi a,0bh
        call iocall
        ora a
        jnz initbad
        lda data
        cpi 2
        jnc initbad
        sta fixedbank
        xri bankmode
        sta bankxor
        sta bankreg
        sta dmabank
        xra a
        sta @cbnk
        sta movepending
        if dynhash
        sta ccpcached
        endif
        sta 3
        lda bootdrv
        sta 4
        sta @ccpdrv
        lxi h,8000h
        shld @civec
        shld @covec
        lxi h,4000h
        shld @aivec
        shld @aovec
        shld @lovec
        if dynhash
        call hashinit
        endif
        call clockinit
        lxi h,signon
        jmp ?pmsg
initbad: di
        hlt
        jmp initbad
signon: db 13,10,'FM-11 CP/M 3 - nonbanked',13,10,0

; Load CCP from the boot drive on cold boot; reuse a pristine copy in
; extra RAM on warm boot if available.
; Restore the DMA and multi-sector count to their standard values;
; use user zero while reading the system CCP. Restore the previous user
; after loading; leave the BDOS default drive for CCP initialization.
?ldccp:
        lda bootdrv
        mov e,a
        mvi c,14
        call 5
?rlccp:
        call ?fmsync
        ora a
        lxi h,flusherr
        jnz ccpfatal
        if dynhash
        lda ccpcached
        ora a
        jnz ccprestore
        endif
        mvi c,32
        mvi e,0ffh
        call 5
        sta saveusr
        ; CCP FCB names the boot drive explicitly. BDOS keeps its
        ; default drive unchanged during those file calls. Do not log
        ; that drive in again: Function 13 may have reset it to A:,
        ; even when A: is empty and CCP was loaded from another drive.
        mvi c,32
        mvi e,0
        call 5
        mvi c,44
        mvi e,1
        call 5
        lda bootdrv
        inr a
        sta ccpfcb
        lxi h,ccpfcb+12
        mvi b,24
        xra a
clearf: mov m,a
        inx h
        dcr b
        jnz clearf
        ; Report CCP open/read errors here, rather than allowing the
        ; default BDOS physical-error handler to re-enter warm boot.
        mvi e,0ffh
        mvi c,45
        call 5
        lxi d,ccpfcb
        mvi c,15
        call 5
        cpi 0ffh
        jz ccpfail
        lxi h,0100h
        shld ccpload
        mvi a,25
        sta ccpleft
ccpread:
        lhld ccpload
        xchg
        mvi c,26
        call 5
        lxi d,ccpfcb
        mvi c,20
        call 5
        ora a
        jnz ccpfail
        lhld ccpload
        lxi d,128
        dad d
        shld ccpload
        lda ccpleft
        dcr a
        sta ccpleft
        jnz ccpread
        mvi c,16
        lxi d,ccpfcb
        call 5
        mvi e,0
        mvi c,45
        call 5
        lda saveusr
        mov e,a
        mvi c,32
        call 5
        if dynhash
        call ccpsave
        endif
ccpreset:
        lxi d,0080h
        mvi c,26
        call 5
        ret
        if dynhash
; CCP occupies 0100-0D7F, a fixed window. Bank 2 holds the pristine
; copy at 5800-647F, immediately above the directory hash tables.
; The code and stack are common; restore the selected execution bank.
ccpsave:
        lda 0fbf2h
        cpi 3
        rc
        mvi a,2
        sta bankreg
        lxi d,0100h
        lxi h,5800h
        lxi b,0c80h
        call movesame
        lda @cbnk
        call ?bank
        mvi a,1
        sta ccpcached
        ret
ccprestore:
        mvi a,2
        sta bankreg
        lxi d,5800h
        lxi h,0100h
        lxi b,0c80h
        call movesame
        lda @cbnk
        call ?bank
        mvi c,44
        mvi e,1
        call 5
        jmp ccpreset
ccpcached: db 0
        endif
ccpfail:
        lxi h,ccperr
ccpfatal:
        call ?pmsg
        di
ccphalt: hlt
        jmp ccphalt
flusherr: db 13,10,'BIOS: Cache flush error',13,10,0
ccperr: db 13,10,'BIOS: CCP.COM load error',13,10,0
ccpfcb: db 1,'CCP     COM'
        ds 24
ccpload: dw 0
ccpleft: db 0
saveusr: db 0

; FM-11 extension at BIOS base + 90 (first reserved vector).
; Signature at entry+3 permits detection without calling an old BIOS.
; Version 1 returns A=flags (bit 0 banked, bit 1 hash, bit 2 CCP),
; B=detected physical bank count (0 = not detected in nonbanked mode),
; C=fixed physical bank.
; No bank switching or disk I/O. Callable from the TPA.
?meminfo:
        jmp memquery
        db 'FM11MEM',2
memquery:
        mvi b,bankmode
        if dynhash
        lhld dpha+22
        mov a,h
        ana l
        inr a
        jz memnohash
        mov a,b
        ori 2
        mov b,a
memnohash:
        lda ccpcached
        ora a
        jz memnoccp
        mov a,b
        ori 4
        mov b,a
memnoccp:
        endif
        lda fixedbank
        mov c,a
        lda 0fbf2h
        mov d,b
        mov b,a
        lxi h,0
        if dynhash
        lda ramblocks
        mov l,a
        dad h
        endif
        mov a,d
        ret

; Raw API at BIOS base+93. The physical backend uses the fixed bank;
; in both BIOS modes the transient middle window is in that bank.
; Caller must have no pending BDOS writes and use a TPA-only buffer.
?rawapi:
        jmp rawentry
        db 'FM11RAW',2
rawentry:
        if dynhash
        cpi 0ch
        jnz rawnative
        lda drive
        cpi 9
        jnz rawbad
        jmp ramclear
rawnative:
        endif
        cpi 7
        jc rawbad
        cpi 0ch
        jnc rawbad
        jmp iocall
rawbad: mvi a,1
        ora a
        ret

; Native service preserves Z80 registers except A and flags.
iocall: sta cmd
        xra a
        sta cpuctl
        nop
        nop     ; shared 6809/8088 image: RUN85-compatible hand-off padding
        lda status
        ret
; CRT and TTY use fixed hardware settings. DEVICE must not advertise
; software-selectable baud rates. Reinitialization restores the fixed
; characteristics, without resetting an active serial connection.
?cinit: mov a,c
        cpi 2
        rnc
        ora a
        jnz cinittty
        mvi a,3
        sta @ctbl+6
        xra a
        sta @ctbl+7
        ret
cinittty:
        lda @ctbl+14
        ani 10h
        ori 0bh
        sta @ctbl+14
        mvi a,12
        sta @ctbl+15
        xra a
        ret
?ci:    mov a,b
        cpi 2
        jnc zero
        ora a
        mvi a,11h
        jz ci0
        mvi a,14h
ci0:    call iocall
        ora a
        jnz zero
        lda data
        ret
?cist:  mov a,b
        cpi 2
        jnc zero
        ora a
        mvi a,10h
        jz cist0
        mvi a,13h
cist0:  call iocall
        ora a
        jnz zero
        lda data
        ret
?co:    mov a,b
        cpi 2
        jnc zero
        mov a,c
        sta data
        mov a,b
        ora a
        mvi a,12h
        jz iocall
        mvi a,15h
        jmp iocall
?cost:  mov a,b
        cpi 2
        jnc zero
        ora a
        mvi a,0ffh
        rz
        mvi a,16h
        call iocall
        ora a
        jnz zero
        lda data
        ret
zero:   xra a
        ret
@ctbl:  db 'CRT   ',3,0
        db 'TTY   ',0bh,12
        db 0

; Both BDOS variants issue one READ/WRITE per physical record, even
; after MULTIO. Expose 128-byte records and retain native deblocking.
; MULTIO is a hint, not an instruction to transfer N records at once.
hddinit:
        call hddgeo
        rz
        ; No HDD at cold boot: remove I: from the live drive table.
        lxi h,0
        shld @dtbl+16
        ret
hddgeo:
        mvi a,6
        call iocall
        ora a
        rnz
        lda trackh
        mov h,a
        lda trackl
        mov l,a
        ; Maximum DSM is 4102 (M2243B); all supported models use words.
        mov a,h
        ora a
        jz geobad
        cpi 10h
        jc geook
        jnz geobad
        mov a,l
        cpi 7
        jnc geobad
geook:
        lda trackh
        mov h,a
        lda trackl
        mov l,a
        shld dpbhdd+5
        lda sectorh
        ora a
        jnz geobad
        lda sectorl
        ora a
        jz geobad
        cpi 12
        jnc geobad
        mov l,a
        mvi h,0
        shld dpbhdd+13
        xra a
        ret
geobad: mvi a,1
        ret
diskinit:
disklogin:
        xra a
        ret
diskread:
        mvi a,1
        jmp diskio
diskwrite:
        mov a,c
        sta data
        mvi a,2
diskio: push psw
        lda @dbnk
        call physbank
        sta dmabank
        lda @adrv
        sta drive
        lhld @trk
        mov a,h
        sta trackh
        mov a,l
        sta trackl
        lhld @sect
        mov a,h
        sta sectorh
        mov a,l
        sta sectorl
        lhld @dma
        mov a,h
        sta dmah
        mov a,l
        sta dmal
        pop psw
        jmp iocall
?fmsync:
        mvi a,4
        jmp iocall
; CP/M 3 TIME: C=0 read, C=FF set from SCB.
; Subsystem 32-bit downcounter ticks at 50 Hz. Sample deltas modulo
; 2^32, carry fractional seconds, and keep a binary calendar in common RAM.
; No interrupt delivery to Z80 is required. Preserve all caller registers.
clockinit:
        mvi a,19h
        call iocall
        ora a
        rnz
        mvi a,1
        sta clockvalid
        lxi h,1
        shld @date
        xra a
        sta @hour
        sta @min
        sta @sec
        mvi c,0ffh
        jmp ?time
?time:  push psw
        push b
        push d
        push h
        lda clockvalid
        ora a
        jz timeexit
        mov a,c
        cpi 0ffh
        jz timeset
        ora a
        jnz timeexit
        call clocksample
        jnz timeexit
        ; Difference old sample - new sample, little-endian.
        lxi h,clocknow
        lda clockprev
        sub m
        sta clockwork
        inx h
        lda clockprev+1
        sbb m
        sta clockwork+1
        inx h
        lda clockprev+2
        sbb m
        sta clockwork+2
        inx h
        lda clockprev+3
        sbb m
        sta clockwork+3
        call clockcopy
        lda clockfrac
        call clockadd
        mvi c,50
        call clockdiv
        sta clockfrac
        lda clocksec
        call clockadd
        mvi c,60
        call clockdiv
        sta clocksec
        lda clockmin
        call clockadd
        mvi c,60
        call clockdiv
        sta clockmin
        lda clockhour
        call clockadd
        mvi c,24
        call clockdiv
        sta clockhour
        lhld clockwork
        xchg
        lhld clockday
        dad d
        shld clockday
        shld @date
        lda clockhour
        call clockbcd
        sta @hour
        lda clockmin
        call clockbcd
        sta @min
        lda clocksec
        call clockbcd
        sta @sec
        jmp timeexit
timeset:
        call clocksample
        jnz timeexit
        call clockcopy
        lhld @date
        shld clockday
        lda @hour
        call clockbin
        sta clockhour
        lda @min
        call clockbin
        sta clockmin
        lda @sec
        call clockbin
        sta clocksec
        xra a
        sta clockfrac
timeexit:
        pop h
        pop d
        pop b
        pop psw
        ret
; Read snapshot from native mailbox (big-endian -> little-endian).
clocksample:
        mvi a,18h
        call iocall
        ora a
        rnz
        lda sectorl
        sta clocknow
        lda sectorh
        sta clocknow+1
        lda trackl
        sta clocknow+2
        lda trackh
        sta clocknow+3
        xra a
        ret
clockcopy:
        lxi h,clocknow
        lxi d,clockprev
        mvi b,4
clockcp:
        mov a,m
        stax d
        inx h
        inx d
        dcr b
        jnz clockcp
        ret
; Add unsigned A to a little-endian 32-bit integer.
clockadd:
        lxi h,clockwork
        add m
        mov m,a
        mvi b,3
clockcarry:
        inx h
        mov a,m
        aci 0
        mov m,a
        dcr b
        jnz clockcarry
        ret
; Unsigned 32-bit division in place by C (<=60), remainder A.
clockdiv:
        mvi b,32
        xra a
clockbit:
        lxi h,clockwork
        ora a
        mov d,a
        mov a,m
        ral
        mov m,a
        inx h
        mov a,m
        ral
        mov m,a
        inx h
        mov a,m
        ral
        mov m,a
        inx h
        mov a,m
        ral
        mov m,a
        mov a,d
        ral
        cmp c
        jc clocknext
        sub c
        lxi h,clockwork
        inr m
clocknext:
        dcr b
        jnz clockbit
        ret
clockbin:
        mov b,a
        ani 0fh
        mov c,a
        mov a,b
        rrc
        rrc
        rrc
        rrc
        ani 0fh
        mov b,a
        add a
        add a
        add b
        add a
        add c
        ret
clockbcd:
        mvi b,0
clockten:
        cpi 10
        jc clockdigit
        sui 10
        inr b
        jmp clockten
clockdigit:
        mov c,a
        mov a,b
        rlc
        rlc
        rlc
        rlc
        ora c
        ret
clockvalid: db 0
clockday: dw 1
clockhour: db 0
clockmin: db 0
clocksec: db 0
clockfrac: db 0
clockprev: ds 4
clocknow: ds 4
clockwork: ds 4


; Map CP/M logical bank to FD2F physical bank. Banks 2..15 are direct.
; Preserves BC, DE, HL; A is the bank number.
physbank:
        cpi 2
        rnc
        push b
        mov b,a
        lda bankxor
        xra b
        pop b
        ret
?bank:  call physbank
        sta bankreg
        ret

; XMOVE: B=destination bank, C=source bank, applies only to next MOVE.
; Code, variables and caller stack must be in common memory.
?xmove: mov a,b
        call physbank
        sta movedst
        mov a,c
        call physbank
        sta movesrc
        mvi a,1
        sta movepending
        ret

; MOVE: DE source, HL destination, BC count. Return advanced addresses.
; Fixed windows remain fixed regardless of FD2F; bytewise switching
; handles all window boundaries without relying on a banked scratch area.
?move:  lda movepending
        ora a
        jz movesame
        xra a
        sta movepending
        mov a,b
        ora c
        rz
        lda movesrc
        push b
        mov b,a
        lda movedst
        cmp b
        pop b
        jz movesingle
moveloop:
        lda movesrc
        sta bankreg
        ldax d
        push psw
        lda movedst
        sta bankreg
        pop psw
        mov m,a
        inx d
        inx h
        dcx b
        mov a,b
        ora c
        jnz moveloop
        jmp moverestore
movesingle:
        lda movesrc
        sta bankreg
        call movesame
moverestore:
        lda @cbnk
        jmp ?bank
movesame:
        mov a,b
        ora c
        rz
        db 0ebh,0edh,0b0h,0ebh
        ret
fixedbank: db 0
bankxor: db 0
movesrc: db 0
movedst: db 0
movepending: db 0

; Dynamic directory hashing for the universal banked system.
; GENCPM leaves all hash pointers disabled and allocates only bank 0.
; The loader has validated the number of independent physical banks.
; Each drive gets a private table (4 bytes per directory entry).
; A-H: 128 entries, I: 512 entries, total 1800h bytes.
; BDOS populates each table during first login and rebuilds on relogin.
; Do not switch banks here: DPHs and the boot code must remain accessible.
        if dynhash
hashinit:
        lda 0fbf2h
        cpi 3
        rc
        lxi h,hashtable
        lxi d,4000h
        mvi b,9
hashnext:
        mov c,m
        inx h
        mov a,m
        inx h
        push h
        mov h,a
        mov l,c
        mov m,e
        inx h
        mov m,d
        inx h
        mvi m,2
        ; Each floppy table consumes 0200h; HDD is last (0800h).
        inr d
        inr d
        pop h
        dcr b
        jnz hashnext
        ret
hashtable:
        dw dpha+22,dphb+22,dphc+22,dphd+22
        dw dphe+22,dphf+22,dphg+22,dphh+22,dphi+22
        endif

; J: uses eleven 2 KiB blocks at bank 2:6800-BFFF, then sixteen
; blocks per additional bank. GENCPM reserves metadata for max DSM=218.
; Only cold initialization or explicit FORMAT clears the directory.
        if dynhash
raminit:
        lda 0fbf2h
        cpi 3
        jc ramhide
        sui 3
        add a
        add a
        add a
        add a
        adi 11
        sta ramblocks
        dcr a
        sta dpbram+5
        jmp ramclear
ramhide:
        lxi h,0
        shld @dtbl+18
        ret
ramclear:
        lda ramblocks
        ora a
        jz rawbad
        mvi a,2
        sta bankreg
        lxi h,6800h
        mvi m,0e5h
        lxi d,6800h
        lxi h,6801h
        lxi b,07ffh
        call movesame
        lda @cbnk
        call ?bank
        xra a
        ret

ramread:
        xra a
        jmp ramio
ramwrite:
        mvi a,1
ramio:
        sta ramwr
        lhld @trk
        mov a,h
        ora a
        jnz rawbad
        lda ramblocks
        cmp l
        jz rawbad
        jc rawbad
        mov a,l
        cpi 11
        jc ramfirst
        sui 11
        mov b,a
        ani 0fh
        mov l,a
        mov a,b
        rrc
        rrc
        rrc
        rrc
        ani 0fh
        adi 3
        mov b,a
        mov a,l
        adi 8
        jmp ramaddr
ramfirst:
        mvi b,2
        adi 13
ramaddr:
        ; A = high address / 8 (08h..17h), B = RAM bank.
        sta ramhi
        mov a,b
        sta rambank
        lhld @sect
        mov a,h
        ora a
        jnz rawbad
        mov a,l
        cpi 16
        jnc rawbad
        ; sector*128: rotate bit 0 into low byte, add sector/2 to high.
        mov a,l
        rrc
        mov l,a
        ani 7fh
        mov h,a
        lda ramhi
        add a
        add a
        add a
        add h
        mov h,a
        mov a,l
        ani 80h
        mov l,a
        shld ramadr
        ; DMA and execution bank are separate. Stage through common RAM
        ; using LDIR, so even a record crossing a fixed/window boundary works.
        lhld @dma
        mov a,h
        cpi 0fbh
        jc ramdmaok
        jnz rawbad
        mov a,l
        cpi 74h
        jnc rawbad
ramdmaok:
        shld ramdadr
        lda @dbnk
        call physbank
        sta ramdma
        lda ramwr
        ora a
        jnz ramput
        lda rambank
        sta bankreg
        lhld ramadr
        xchg
        lxi h,rambuf
        lxi b,128
        call movesame
        lda ramdma
        sta bankreg
        lhld ramdadr
        lxi d,rambuf
        lxi b,128
        call movesame
        jmp ramdone
ramput:
        lda ramdma
        sta bankreg
        lhld ramdadr
        xchg
        lxi h,rambuf
        lxi b,128
        call movesame
        lda rambank
        sta bankreg
        lhld ramadr
        lxi d,rambuf
        lxi b,128
        call movesame
ramdone:
        lda @cbnk
        call ?bank
        xra a
        ret
ramblocks: db 0
ramwr: db 0
ramhi: db 0
rambank: db 0
ramdma: db 0
ramadr: dw 0
ramdadr: dw 0
rambuf: ds 128
        endif

; GENCPM fills the allocation/checksum vectors and buffer pointers.
; FFFFh explicitly disables hashing. Zero is a valid hash address,
; not a sentinel, and would allow the BDOS to overwrite page zero.
; XDPH prefix is write/read/login/init, relative drive, type.
@dtbl:  dw dpha,dphb,dphc,dphd,dphe,dphf,dphg,dphh
        if dynhash
        dw dphi,dphj,0,0,0,0,0,0
        else
        dw dphi,0,0,0,0,0,0,0
        endif
        dw diskwrite,diskread,disklogin,diskinit
        db 0,0
dpha:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpb,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 1,0
dphb:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpb,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 2,0
dphc:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpb,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 3,0
dphd:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpb,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 4,0
dphe:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhd,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 5,0
dphf:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhd,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 6,0
dphg:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhd,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,diskinit
        db 7,0
dphh:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhd,0fffeh,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        dw diskwrite,diskread,disklogin,hddinit
        db 8,0
dphi:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhdd,0,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
        if dynhash
        dw ramwrite,ramread,disklogin,raminit
        db 9,0
dphj:   dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbram,0,0fffeh,0fffeh,0fffeh,0ffffh
        db 0
dpbram: dw 16
        db 4,15,1
        dw 218,63
        db 80h,0
        dw 0,0
        db 0,0
        endif
dpbhdd: dw 64
        db 7,127,7
        dw 4102,511
        db 80h,0
        dw 0,4
        db 0,0
dpbhd:  dw 128
        db 5,31,1
        dw 299,127
        db 80h,0
        dw 32,2
        db 0,0
dpb:    dw 64
        db 4,15,1
        dw 151,127
        db 0c0h,0
        dw 32,2
        db 0,0
        end
