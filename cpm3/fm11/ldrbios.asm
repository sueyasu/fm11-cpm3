; FM-11 CP/M 3 loader BIOS, 6809/8088+Z80, 2D/2HD/HDD boot drive, presented to LDRBDOS as logical A.
; Link immediately after CPMLDR.REL at its page-aligned BIOS boundary.
        cseg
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

        jmp boot
        jmp stop
        jmp const
        jmp conin
        jmp conout
        jmp noop
        jmp noop
        jmp conin
        jmp home
        jmp seldsk
        jmp settrk
        jmp setsec
        jmp setdma
        jmp rdsec
        jmp fail
        jmp const
        jmp sectran
        jmp const
        jmp const
        jmp noop
        jmp noop
        jmp noop
        jmp noop
        jmp noop
        jmp noop
        jmp memmove
        jmp noop
        jmp osbank
        jmp noop
        jmp noop
        jmp checkram
        jmp noop
        jmp noop

boot:   di
        ; Native CPU query is safe before selecting the middle window:
        ; CPMLDR, BIOS and initial stack all reside below 4000h.
        mvi a,0bh
        call iocall
        ora a
        jnz stop
        lda data
        cpi 2
        jnc stop
        sta fixedbank
        sta bankreg
        sta dmabank
        ; Zero means capacity has not been detected.
        xra a
        sta ramcount
        sta 0fbf2h
        sta trackh
        sta trackl
        sta sectorh
        sta sectorl
        mvi a,80h
        sta dmal
        xra a
        sta dmah
        lda bootdrv
        sta drive
        ret
; Called only after reading a nonzero banked payload length.
osbank: lda fixedbank
        xri 1
        sta bankreg
        sta dmabank
        ret
fixedbank: db 0
; Probe each 64 KiB physical bank through the middle window.
; The loader, stack and mailbox are fixed. 4000/4001 are outside native
; server/cache storage. Keep distinct signatures in accepted banks so a
; mirrored candidate cannot masquerade as installed RAM. Restore in reverse
; order (including a failed candidate) before leaving the routine.
probebanks:
        mvi b,0
probeone:
        mov a,b
        sta bankreg
        mov l,b
        mvi h,0
        dad h
        lxi d,probesave
        dad d
        lda 4000h
        mov m,a
        inx h
        lda 4001h
        mov m,a
        mov a,b
        adi 40h
        sta 4000h
        cma
        sta 4001h
        ; Verify the candidate and every previously accepted bank.
        mvi c,0
probecheck:
        mov a,c
        sta bankreg
        adi 40h
        mov d,a
        lda 4000h
        cmp d
        jnz probefail
        mov a,d
        cma
        mov d,a
        lda 4001h
        cmp d
        jnz probefail
        mov a,c
        cmp b
        jz probeok
        inr c
        jmp probecheck
probeok:
        inr b
        mov a,b
        cpi 16
        jc probeone
        sta ramcount
        dcr b
        jmp proberestore
probefail:
        mov a,b
        sta ramcount
proberestore:
        mov a,b
        sta bankreg
        mov l,b
        mvi h,0
        dad h
        lxi d,probesave
        dad d
        mov a,m
        sta 4000h
        inx h
        mov a,m
        sta 4001h
        mov a,b
        ora a
        jz probedone
        dcr b
        jmp proberestore
probedone:
        lda fixedbank
        sta bankreg
        sta dmabank
        lda ramcount
        sta 0fbf2h
        cpi 2
        rc
        ret

; Loader header bytes 6..10 carry FM11 + required physical bank count.
; Called before any system payload is loaded, with header at 0080h.
checkram:
        lda 0083h
        ora a
        rz      ; nonbanked: no probe or RAM message
        lxi h,0086h
        lxi d,rammagic
        mvi b,4
checkmagic:
        ldax d
        cmp m
        jnz ramheaderbad
        inx d
        inx h
        dcr b
        jnz checkmagic
        mov a,m
        cpi 2
        jc ramheaderbad
        cpi 17
        jnc ramheaderbad
        ani 1
        jnz ramheaderbad
        mov a,m
        push psw
        call probebanks
        call showram
        pop psw
        mov b,a
        lda ramcount
        cmp b
        rnc
        lxi h,ramshortmsg
        jmp ramerror
ramheaderbad:
        lxi h,ramheadmsg
ramerror:
        mov a,m
        ora a
        jz stop
        mov c,a
        call conout
        inx h
        jmp ramerror
; Report the detected capacity after the CPMLDR sign-on (which scrolls
; the screen), before checking the system's minimum RAM requirement.
showram:
        lxi h,ramprefix
        call printz
        lda ramcount
        mov l,a
        mvi h,0
        dad h
        lxi d,ramtable
        dad d
        mov e,m
        inx h
        mov d,m
        xchg
        call printz
        lxi h,ramsuffix
printz:
        mov a,m
        ora a
        rz
        mov c,a
        call conout
        inx h
        jmp printz
ramprefix: db 13,10,'Detected RAM: ',0
ramsuffix: db ' KiB',13,10,0
ramtable:
        dw ram0,ram1,ram2,ram3,ram4,ram5,ram6,ram7
        dw ram8,ram9,ram10,ram11,ram12,ram13,ram14,ram15,ram16
ram0: db '0',0
ram1: db '64',0
ram2: db '128',0
ram3: db '192',0
ram4: db '256',0
ram5: db '320',0
ram6: db '384',0
ram7: db '448',0
ram8: db '512',0
ram9: db '576',0
ram10: db '640',0
ram11: db '704',0
ram12: db '768',0
ram13: db '832',0
ram14: db '896',0
ram15: db '960',0
ram16: db '1024',0

rammagic: db 'FM11'
ramshortmsg: db 13,10,'CPMLDR: insufficient RAM for CPM3.SYS',13,10,0
ramheadmsg: db 13,10,'CPMLDR: missing or invalid FM-11 RAM requirement',13,10,0
ramcount: db 0
probesave: ds 32

stop:   di
        hlt
        jmp stop
noop:   xra a
        ret
fail:   mvi a,1
        ret
; Preserve BC, DE, HL and stack across CPU handoff.
iocall: sta cmd
        xra a
        sta cpuctl
        nop
        nop     ; shared 6809/8088 image: RUN85-compatible hand-off padding
        lda status
        ret
const:  mvi a,10h
        call iocall
        ora a
        jnz noop
        lda data
        ret
conin:  mvi a,11h
        call iocall
        ora a
        jnz noop
        lda data
        ret
conout: mov a,c
        sta data
        mvi a,12h
        jmp iocall
home:   lxi b,0
settrk: mov a,b
        sta trackh
        mov a,c
        sta trackl
        ret
setsec: mov a,b
        sta sectorh
        mov a,c
        sta sectorl
        ret
setdma: mov a,b
        sta dmah
        mov a,c
        sta dmal
        ret
seldsk: lxi h,0
        mov a,c
        ora a
        rnz
        lda bootdrv
        sta drive
        cpi 4
        lxi h,dph
        rc
        cpi 8
        lxi h,dphhd
        rc
        call hddgeo
        lxi h,0
        rnz
        lxi h,dphhdd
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
sectran: mov h,b
        mov l,c
        ret
rdsec:  mvi a,1
        jmp iocall
; CP/M 3 MOVE: DE source, HL destination, BC byte count.
memmove: mov a,b
        ora c
        rz
        db 0ebh,0edh,0b0h,0ebh ; XCHG / LDIR / XCHG
        ret
; CP/M 3 DPH: 10 scratch/media bytes after XLT, then 6 pointers
; and hash bank. Explicit loader buffers; no GENCPM allocation.
dph:    dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpb,0,0,dirbcb,datbcb,0
        db 0
dpb:    dw 64
        db 4,15,1
        dw 151,127
        db 0c0h,0
        dw 0,2
        db 0,0
dphhd:  dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhd,0,0,dirbcb,datbcb,0
        db 0
dpbhd:  dw 104
        db 5,31,3
        dw 242,127
        db 80h,0
        dw 0,2
        db 0,0
dphhdd: dw 0
        db 0,0,0,0,0,0,0,0,0,0
        dw dpbhdd,0,0,dirbcb,datbcb,0
        db 0
dpbhdd: dw 64
        db 7,127,7
        dw 4102,511
        db 80h,0
        dw 0,4
        db 0,0
dirbcb: db 0ffh,0,0,0,0,0
        dw 0,0,dirbuf,0
datbcb: db 0ffh,0,0,0,0,0
        dw 0,0,datbuf,0
dirbuf: ds 128
datbuf: ds 128
        db 0
        end
