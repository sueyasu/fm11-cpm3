; FM-11 nonbanked CP/M 3 platform module.
        cseg
        public ?init,?ldccp,?rlccp,?time
        public ?ci,?co,?cist,?cost,?cinit,@ctbl
        public ?move,?xmove,?bank,@dtbl,?fmsync
        extrn @civec,@covec,@aivec,@aovec,@lovec
        extrn @adrv,@trk,@sect,@dma,@cnt
        extrn ?pmsg,?conin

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

?init:  mvi a,0bh
        call iocall
        ora a
        jnz initbad
        lda data
        cpi 2
        jnc initbad
        sta bankreg
        xra a
        sta 3
        lda bootdrv
        sta 4
        lxi h,8000h
        shld @civec
        shld @covec
        lxi h,4000h
        shld @aivec
        shld @aovec
        shld @lovec
        lxi h,signon
        jmp ?pmsg
initbad: di
        hlt
        jmp initbad
signon: db 13,10,'FM-11 CP/M 3 - nonbanked',13,10,0

; Reload the CCP from the boot drive on both cold and warm boot.
; Restore the DMA and multi-sector count to their standard values;
; use user zero while reading the system CCP. Restore the previous user/drive
; for the CCP after loading, preserving page zero's current drive byte.
?ldccp:
        lda bootdrv
        mov e,a
        mvi c,14
        call 5
?rlccp:
        call ?fmsync
        ora a
        jnz ccpfail
        mvi c,32
        mvi e,0ffh
        call 5
        sta saveusr
        mvi c,25
        call 5
        sta savedrv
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
        lda saveusr
        mov e,a
        mvi c,32
        call 5
        lda savedrv
        mov e,a
        mvi c,14
        call 5
        lxi d,0080h
        mvi c,26
        call 5
        ret
ccpfail:
        lxi h,ccperr
        call ?pmsg
        di
ccphalt: hlt
        jmp ccphalt
ccperr: db 13,10,'BIOS: CCP.COM load or flush error',13,10,0
ccpfcb: db 1,'CCP     COM'
        ds 24
ccpload: dw 0
ccpleft: db 0
saveusr: db 0
savedrv: db 0

; Native service preserves Z80 registers except A and flags.
iocall: sta cmd
        xra a
        sta cpuctl
        nop
        lda status
        ret
?cinit: ret
?ci:    mov a,b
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
        ora a
        mvi a,10h
        jz cist0
        mvi a,13h
cist0:  call iocall
        ora a
        jnz zero
        lda data
        ret
?co:    mov a,c
        sta data
        mov a,b
        ora a
        mvi a,12h
        jz iocall
        mvi a,15h
        jmp iocall
?cost:  mov a,b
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
        db 'TTY   ',7,12
        db 0

; Nonbanked 128-byte logical sector I/O. Native cache supplies the
; physical 256-byte deblocking. The nonbanked BDOS splits multi-record
; calls into individual logical records.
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
?time:
?xmove:
?bank:  ret
?move:  mov a,b
        ora c
        rz
        db 0ebh,0edh,0b0h,0ebh
        ret

; GENCPM fills the allocation/checksum vectors and buffer pointers.
; FFFFh explicitly disables hashing. Zero is a valid hash address,
; not a sentinel, and would allow the BDOS to overwrite page zero.
; XDPH prefix is write/read/login/init, relative drive, type.
@dtbl:  dw dpha,dphb,dphc,dphd,dphe,dphf,dphg,dphh
        dw dphi,0,0,0,0,0,0,0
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
dpbhdd: dw 64
        db 7,127,7
        dw 4102,511
        db 80h,0
        dw 0,4
        db 0,0
dpbhd:  dw 104
        db 5,31,3
        dw 242,127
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
