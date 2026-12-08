; SPDX-License-Identifier: Apache-2.0
; Copyright 2026 Johannes Möller, Syhra
; GeoArrows for the Ensemble 1.2 / GeoWorks 1.28 profile.
; Language: lang.inc is empty for German and holds "%define LANG_EN 1" for
; an English edition; build.sh writes it.
;
; Rules: the board is full of arrows. Every arrow is a bent line with a head.
; Clicked, it slides head first along its own path and leaves the board in
; the direction of its head - unless another arrow lies in that straight
; line. Then it bumps into it, slides back and costs one of three hearts.
; Goal: send every arrow off the board. Puzzles are generated so that they
; can always be solved (see generate).
;
; Built on Net 1.3 (JMGeithain/geoworks-1-net-game): info dialog, help
; window, menus and toolbar come from there (tools/postbuild.pl).
;
; UNVERIFIED ASSUMPTIONS (not covered by the SDK's ABI inventory):
;  * TimerSleep (kernel 184, AX = ticks) is in the SDK inventory; it is used
;    between the frames of the arrow animation inside the click handler.
;  * Progress file: register sequences copied from Schnecke (kernel 76 with
;    AX=0, FileSetCurrentPath "STATE", FileOpen/Create/Read/Write/Close),
;    which keeps STATE\SCHNECKE.SCO on GeoWorks 1.28.
;  * As in Snake and Net, the code resource is writable and stays resident,
;    so the game state lives in CS-relative variables at the end of the file.
%include "ensemble12.inc"
%include "lang.inc"
%define PROCESS_CLASS 0x40
%define FONT_TITLE 0x0202           ; Berkeley
%define FONT_UI    0x0A00           ; Bison
%define OX 16                       ; board area
%define OY 44
%define BAW 360
%define BAH 300
%define PX 392                      ; side panel
%define VIEW_W 640                  ; build.sh, project.json
%define VIEW_H 360
%define MAXR 24
%define MAXC 32
%define MAXN MAXR*MAXC
%define MAXA 250                    ; owner[] holds arrow number + 1 in a byte
%define MAXP 128
%define MAXLEN 40                   ; longest arrow after the tails grew
%define MAXW 24
%define MAXLEVEL 999
%define BAR_W 160
%define ANIM_TICKS 2                ; 60 ticks per second

; Colours (GEOS default palette)
%define C_BLACK  0
%define C_GREEN  2
%define C_RED    4
%define C_LGREY  7
%define C_DGREY  8
%define C_LBLUE  9
%define C_LRED   12
%define C_WHITE  15
%define C_ARROW  C_BLACK
%define C_MOVE   C_LBLUE
%define C_HIT    C_LRED
%define C_HINT   C_GREEN

; Process data, same layout as the SDK application template / Net.
%define V_WIN     0xAE
%define V_ODS     0xC0
%define V_OSI     0xC2
%define VIS_CLASS 0x100
%define V_FW   0xC4
%define V_FH   0xC6
%define V_WTAB 0xC8
%define V_INFO 0xCA
%define UI_RES   3
%define D_DLG    0xac          ; GenSummons "Info ueber GeoArrows" (postbuild.pl)
%define INFO_W   300
%define INFO_H   262
%define FONT_BERK 0x0202
%define C_DLG    7
%define VIS_RES   11
%define VIS_CHUNK 0x22

%macro VIS_ENTER 0
 mov [es:V_ODS],ds
 mov [es:V_OSI],si
 push es
 pop ds
%endmacro

%macro FILL 4
 mov ax,%1
 mov bx,%2
 mov cx,%3
 mov dx,%4
 call fill_rect
%endmacro

G1_METHOD 0x0a01, app_open
G1_METHOD 0x0a03, app_close
G1_METHOD 0x0004, meta_attach
G1_METHOD 0x0057, view_closed
G1_METHOD 0x0049, info_exposed
G1_METHOD 0x007b, info_kbd
G1_METHOD 0x0c03, info_menu
G1_METHOD 0x0c04, info_ok
vis_class_table:
 db 'G1VISCLS'
 dw 11
 dw 0x2071,0x0049,0x007b,0x00c3
 dw 0x0c10,0x0c11,0x0c12,0x0c13
 dw 0x0c20,0x0c21,0x0c22
 dw vis_draw,vis_exposed,vis_kbd_char,vis_start_select
 dw m_first,m_prev,m_next,m_max
 dw m_restart,m_grid,m_hint

app_open:
 push es
 pop ds
 mov word [V_WIN],0
 mov di,PROCESS_CLASS
 KCALL 489
 retf

app_close:
 xor cx,cx
 retf

meta_attach:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

view_closed:
 cmp word [V_INFO],0
 je .main
 mov word [V_INFO],0
 jmp .super
.main:
 mov word [V_WIN],0
.super:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

; ---------------------------------------------------------------- info dialog
; Taken over unchanged from Net 1.3 (BeispielApp 2.4 / Rechner 1.1).
info_menu:
 mov word [V_INFO],1
 mov ax,0x4197                    ; MSG_GEN_INTERACTION_INITIATE
 mov si,D_DLG
 call info_ui_call
 retf

info_ok:
 retf

info_kbd:
 test dl,0x81
 jnz .pass
 cmp cl,0x1b                      ; ESC
 jne .pass
 cmp word [V_INFO],1
 jne .pass
 mov ax,0x419a                    ; MSG_GEN_INTERACTION_DISMISS
 mov si,D_DLG
 call info_ui_call
 retf
.pass:
 mov di,PROCESS_CLASS
 KCALL 489
 retf

info_ui_call:
 push bx
 push di
 push ax
 mov bx,UI_RES
 KCALL 150                        ; GeodeGetResourceHandle
 pop ax
 mov di,0x80c0
 KCALL 169                        ; ObjMessage (call)
 pop di
 pop bx
 ret

info_exposed:
 mov di,cx
 KCALL 211                        ; GrCreateState
 KCALL 446                        ; GrBeginUpdate
 call info_bounds
 call info_paint
 KCALL 447                        ; GrEndUpdate
 KCALL 212                        ; GrDestroyState
 retf

info_bounds:
 push di
 KCALL 440                        ; GrGetWinBounds
 pop di
 push ax
 push bx
 push cx
 push dx
 mov si,ax
 or si,bx
 jz .not
 mov dx,ax
 xor cx,cx
 xor ax,ax
 push di
 KCALL 310                        ; GrApplyTranslation
 pop di
.not:
 pop dx
 pop cx
 pop bx
 pop ax
 sub cx,ax
 sub dx,bx
 inc cx
 inc dx
 mov [V_FW],cx
 mov [V_FH],dx
 ret

info_paint:
 mov al,C_DLG
 push di
 xor ah,ah
 KCALL 355                        ; GrSetAreaColor
 pop di
 xor ax,ax
 xor bx,bx
 mov cx,[V_FW]
 mov dx,[V_FH]
 push di
 KCALL 336                        ; GrFillRect
 pop di
 mov al,0
 push di
 xor ah,ah
 KCALL 359                        ; GrSetTextColor
 pop di
 mov si,info_tab
.l:
 mov al,[cs:si]
 or al,al
 jz .d
 mov bx,[cs:si+1]
 add si,3
 cmp al,1
 je .logo
 xor ah,ah
 push si
 push bx
 call info_font
 pop bx
 pop si
 call info_center
.skip:
 mov al,[cs:si]
 inc si
 or al,al
 jnz .skip
 jmp .l
.logo:
 push si
 mov ax,[V_FW]
 sub ax,72
 sar ax,1
 push di
 push ds
 push cs
 pop ds
 mov si,logo_bmp
 xor dx,dx
 xor cx,cx
 KCALL 326                        ; GrDrawBitmap
 pop ds
 pop di
 pop si
 jmp .l
.d:
 ret

info_font:
 push di
 mov bx,bw10
 cmp ax,12
 jb .t
 mov bx,bw12
.t:
 mov [V_WTAB],bx
 mov dx,ax
 mov cx,FONT_BERK
 xor ah,ah
 KCALL 366                        ; GrSetFont
 pop di
 push di
 xor al,al
 mov ah,0xff
 KCALL 362                        ; GrSetTextStyle
 pop di
 ret

info_center:
 push bx
 xor dx,dx
 push si
.w:
 mov al,[cs:si]
 or al,al
 jz .e
 inc si
 sub al,0x20
 jb .w
 xor ah,ah
 mov bx,ax
 add bx,[V_WTAB]
 mov al,[cs:bx]
 add dx,ax
 jmp .w
.e:
 pop si
 pop bx
 mov ax,[V_FW]
 sub ax,dx
 sar ax,1
 jns .x
 xor ax,ax
.x:
 push di
 push si
 push ds
 push cs
 pop ds
 xor cx,cx
 KCALL 330                        ; GrDrawText
 pop ds
 pop si
 pop di
 ret

; size, y, text (GEOS charset: 0x9A o-umlaut, 0x9F u-umlaut, 0xA9 copyright,
; 0x8A a-umlaut, 0xA7 sz)
info_tab:
 db 12
 dw 6
 db 'GeoArrows',0
 db 12
 dw 24
 db 'Version 1.2',0
 db 1
 dw 46
%ifdef LANG_EN
 db 10
 dw 126
 db 'Puzzle game: send every arrow',0
 db 10
 dw 140
 db 'off the board without a crash',0
 db 10
 dw 154
 db 'Own implementation in 8086 assembler',0
 db 10
 dw 168
 db 'for GeoWorks 1.*',0
%else
 db 10
 dw 126
 db 'Denkspiel: alle Pfeile vom Spielfeld',0
 db 10
 dw 140
 db 'schicken, ohne anzusto',0xA7,'en',0
 db 10
 dw 154
 db 'Eigene Umsetzung in 8086-Assembler',0
 db 10
 dw 168
 db 'f',0x9F,'r GeoWorks 1.*',0
%endif
 db 12
 dw 190
 db '2026 ',0xA9,' by M',0x9A,'llerjaner',0
 db 12
 dw 208
 db 'Johannes M',0x9A,'ller, Syhra',0
%ifdef LANG_EN
 db 10
 dw 228
 db 'Apache License 2.0',0
%else
 db 10
 dw 228
 db 'Apache-Lizenz 2.0',0
%endif
 db 10
 dw 242
 db 'Build: 20261209-GARR4',0
 db 0

; ---------------------------------------------------------------- menus
m_first:
 VIS_ENTER
 mov word [cs:level],1
 jmp m_level_set
m_prev:
 VIS_ENTER
 cmp word [cs:level],1
 jbe m_done
 dec word [cs:level]
 jmp m_level_set
m_next:
 VIS_ENTER
 call can_next
 jc m_done
 inc word [cs:level]
 jmp m_level_set
m_max:
 VIS_ENTER
 mov ax,[cs:maxlevel]
 mov [cs:level],ax
m_level_set:
 call save_progress
m_restart_body:
 call start_level
 call redraw
m_done:
 jmp vis_ret
m_restart:
 VIS_ENTER
 jmp m_restart_body
m_hint:
 VIS_ENTER
 call show_hint
 jmp vis_ret
m_grid:
 VIS_ENTER
 xor byte [cs:grid],1
 call redraw
 jmp vis_ret

; CF = 0 when the next level is unlocked
can_next:
 mov ax,[cs:level]
 cmp ax,[cs:maxlevel]
 jae .no
 clc
 ret
.no:
 stc
 ret

; ---------------------------------------------------------------- vis
vis_draw:
 VIS_ENTER
 mov word [V_WIN],1
 mov di,bp
 cmp byte [cs:inited],0
 jne .paint
 push di
 call load_progress
 call start_level
 pop di
.paint:
 call paint
 jmp vis_ret

vis_exposed:
 VIS_ENTER
 mov word [V_WIN],1
 mov ax,0x0049
 jmp vis_super

vis_ret:
 mov si,[V_OSI]
 mov ds,[V_ODS]
 retf

vis_super:
 push ds
 pop es
 mov si,[V_OSI]
 mov ds,[V_ODS]
 mov di,VIS_CLASS
 KCALL 489
 retf

vis_kbd_char:
 VIS_ENTER
 test dl,0x81                    ; ignore key releases (see Snake)
 jnz .pass
 cmp ch,0xff
 jne .ascii
 cmp cl,0x90
 je .up
 cmp cl,0x91
 je .down
 cmp cl,0x92
 je .right
 cmp cl,0x93
 je .left
 jmp .pass
.ascii:
 mov al,cl
 cmp al,' '
 je .fire
 cmp al,13
 je .fire
 or al,0x20
 cmp al,'r'
 je .restart
 cmp al,'n'
 je .next
 cmp al,'p'
 je .prev
 cmp al,'g'
 je .grid
 cmp al,'t'
 je .hint
 jmp .pass
.hint:
 call show_hint
 jmp .eaten
.up:
 cmp byte [cs:curvis],0
 je .show
 cmp byte [cs:cur_r],0
 je .show
 dec byte [cs:cur_r]
 jmp .show
.down:
 cmp byte [cs:curvis],0
 je .show
 mov al,[cs:cur_r]
 inc al
 cmp al,[cs:rows]
 jae .show
 mov [cs:cur_r],al
 jmp .show
.left:
 cmp byte [cs:curvis],0
 je .show
 cmp byte [cs:cur_c],0
 je .show
 dec byte [cs:cur_c]
 jmp .show
.right:
 cmp byte [cs:curvis],0
 je .show
 mov al,[cs:cur_c]
 inc al
 cmp al,[cs:cols]
 jae .show
 mov [cs:cur_c],al
.show:
 call cursor_move
 jmp .eaten
.fire:
 mov byte [cs:curvis],1
 mov al,[cs:cur_r]
 mov ah,[cs:cur_c]
 call click_cell
 jmp .eaten
.restart:
 call start_level
 jmp .redraw
.next:
 call can_next
 jc .eaten
 inc word [cs:level]
 jmp .newlevel
.prev:
 cmp word [cs:level],1
 jbe .eaten
 dec word [cs:level]
.newlevel:
 call save_progress
 call start_level
 jmp .redraw
.grid:
 xor byte [cs:grid],1
.redraw:
 call redraw
.eaten:
 mov ax,0x8000
 jmp vis_ret
.pass:
 mov ax,0x007b
 jmp vis_super

; Left button: the arrow under the pointer starts.
vis_start_select:
 VIS_ENTER
 mov byte [cs:curvis],0
 cmp byte [cs:won],0
 jne .anywhere
 cmp byte [cs:lost],0
 jne .anywhere
 sub cx,[cs:bx0]
 jl .done
 sub dx,[cs:by0]
 jl .done
 mov bx,[cs:pitch]
 mov ax,dx
 xor dx,dx
 div bx                          ; AX = row
 cmp ax,MAXR
 jae .done
 mov [cs:tmp_r],al
 mov ax,cx
 xor dx,dx
 div bx                          ; AX = column
 cmp ax,MAXC
 jae .done
 mov ah,al
 mov al,[cs:tmp_r]
 call onboard
 jc .done
 call click_cell
 jmp .done
.anywhere:
 mov al,0
 mov ah,0
 call click_cell                 ; solved/lost: any click goes on
.done:
 mov ax,0x8000
 jmp vis_ret

; AL = row, AH = column (on the board). Starts the arrow there; after a
; solved level it opens the next one, after a lost level it restarts.
click_cell:
 cmp byte [cs:won],0
 je .notwon
 call can_next
 jc .restart
 inc word [cs:level]
 call save_progress
.restart:
 call start_level
 call redraw
 ret
.notwon:
 cmp byte [cs:lost],0
 jne .restart
 call idx_of
 mov al,[cs:owner+bx]
 or al,al
 jz .none
 dec al
 mov [cs:aid],al
 call fire
 ret
.none:
 cmp byte [cs:curvis],0
 je .ret
 call cursor_move                ; keyboard: just show the frame again
.ret:
 ret

; Show the keyboard frame: repaint the old and the new cursor cell.
cursor_move:
 mov byte [cs:curvis],1
 call gs_begin
 jc .out
 mov al,[cs:old_r]
 mov ah,[cs:old_c]
 call draw_cell_rc
 mov al,[cs:cur_r]
 mov ah,[cs:cur_c]
 call draw_cell_rc
 call gs_end
.out:
 mov al,[cs:cur_r]
 mov [cs:old_r],al
 mov al,[cs:cur_c]
 mov [cs:old_c],al
 ret

redraw:
 cmp word [V_WIN],0
 je .done
 push word [V_ODS]
 push word [V_OSI]
 call begin_direct
 jc .restore
 ; Draw through MSG_VIS_DRAW, like Net and ZGTAB, so GEOS keeps the clipping.
 push di
 push bp
 mov bp,di
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2071
 xor cx,cx
 mov di,0x8080
 KCALL 169
 pop bp
 pop di
 KCALL 212
.restore:
 pop word [V_OSI]
 pop word [V_ODS]
.done:
 ret

begin_direct:
 push si
 push bp
 mov bx,VIS_RES
 KCALL 150
 mov si,VIS_CHUNK
 mov ax,0x2063                   ; MSG_VIS_VUP_CREATE_GSTATE
 mov di,0x8080
 KCALL 169
 mov di,bp
 pop bp
 pop si
 or di,di
 jz .no
 clc
 ret
.no:
 stc
 ret

; GState for drawing outside MSG_VIS_DRAW (animation frames). DI = GState,
; CF = 1 when there is no window. gs_end releases it.
gs_begin:
 cmp word [V_WIN],0
 je .no
 mov ax,[V_ODS]
 mov [cs:sv_ods],ax
 mov ax,[V_OSI]
 mov [cs:sv_osi],ax
 call begin_direct
 jc .back
 mov [cs:gstate],di
 ret
.back:
 call gs_restore
.no:
 stc
 ret

gs_end:
 mov di,[cs:gstate]
 KCALL 212                       ; GrDestroyState
gs_restore:
 mov ax,[cs:sv_ods]
 mov [V_ODS],ax
 mov ax,[cs:sv_osi]
 mov [V_OSI],ax
 ret

sleep:
 mov ax,ANIM_TICKS
 cmp word [cs:pitch],16
 jae sleep_ax
 dec ax                          ; small cells: one tick per step
sleep_ax:
 KCALL 184                       ; TimerSleep
 ret

; ---------------------------------------------------------------- helpers
; Random numbers: 16-bit xorshift (7, 9, 8). Returns AX; destroys CL, DX.
rand:
 mov ax,[cs:seed]
 mov dx,ax
 mov cl,7
 shl dx,cl
 xor ax,dx
 mov dx,ax
 mov cl,9
 shr dx,cl
 xor ax,dx
 mov dx,ax
 mov cl,8
 shl dx,cl
 xor ax,dx
 mov [cs:seed],ax
 ret

; AX = random number below BX (BX > 0); destroys CX, DX
rand_below:
 push bx
 call rand
 pop bx
 xor dx,dx
 div bx
 mov ax,dx
 ret

; AL = row, AH = column -> BX = cell index. Destroys AX.
idx_of:
 mov bl,ah
 xor bh,bh
 mul byte [cs:cols]
 add bx,ax
 ret

; AL = row, AH = column (signed bytes). CF = 1 when off the board.
onboard:
 cmp al,[cs:rows]
 jae .off
 cmp ah,[cs:cols]
 jae .off
 clc
 ret
.off:
 stc
 ret

; AL/AH one step in direction DL (0 right, 1 up, 2 left, 3 down)
step:
 push bx
 mov bl,dl
 xor bh,bh
 add al,[cs:tdr+bx]
 add ah,[cs:tdc+bx]
 pop bx
 ret

; Direction from cell (AL,AH) to the neighbouring cell (DL,DH) -> AL
dir_to:
 sub dl,al                       ; row difference
 sub dh,ah                       ; column difference
 mov al,1
 cmp dl,0xff
 je .r
 mov al,3
 cmp dl,1
 je .r
 mov al,0
 cmp dh,1
 je .r
 mov al,2
.r:
 ret

; ---------------------------------------------------------------- levels
; Level 1 has 5 x 4 cells, the board grows to 16 x 12 (level 25) and from
; level 30 on further to 32 x 24 (level 102); arrows get longer.
set_level_geometry:
 mov ax,[cs:level]
 dec ax
 mov bx,ax
 shr ax,1
 add ax,5
 cmp ax,16
 jbe .c
 mov ax,16
.c:
 mov [cs:cols],al
 mov ax,bx
 mov cl,3
 xor dx,dx
 mov cx,3
 div cx
 add ax,4
 cmp ax,12
 jbe .r
 mov ax,12
.r:
 mov [cs:rows],al
 ; from level 30 on the board keeps growing: one column per 4 levels, one
 ; row per 6 levels, up to 32 x 24 (level 102)
 mov ax,[cs:level]
 sub ax,30
 jb .small
 push ax
 shr ax,1
 shr ax,1
 add ax,16
 cmp ax,MAXC
 jbe .c2
 mov ax,MAXC
.c2:
 mov [cs:cols],al
 pop ax
 xor dx,dx
 mov cx,6
 div cx
 add ax,12
 cmp ax,MAXR
 jbe .r2
 mov ax,MAXR
.r2:
 mov [cs:rows],al
.small:
 mov ax,[cs:level]
 xor dx,dx
 mov cx,3
 div cx
 add ax,4
 cmp ax,12
 jbe .w
 mov ax,12
.w:
 mov [cs:maxlen],al
 ; from level 30 on: longer arrows, more bends, heads pointing further
 ; into the board (so later arrows block them)
 mov byte [cs:turnp],2           ; up to level 29: 2 in 5 (as in 1.0)
 mov byte [cs:turnmod],5
 mov byte [cs:minray],0
 mov byte [cs:minlen],2
 mov ax,[cs:level]
 sub ax,30
 jb .easy
 push ax
 mov cl,3
 shr ax,cl                       ; +1 per 8 levels
 add ax,12
 cmp ax,MAXW-4
 jbe .w2
 mov ax,MAXW-4
.w2:
 mov [cs:maxlen],al
 pop ax
 push ax
 xor dx,dx
 mov cx,20
 div cx
 add ax,4                        ; minimum length 4 ... 8
 cmp ax,8
 jbe .l3
 mov ax,8
.l3:
 mov [cs:minlen],al
 pop ax
 push ax
 xor dx,dx
 mov cx,15
 div cx
 add ax,5                        ; turn chance 5/10 ... 7/10
 cmp ax,7
 jbe .t3
 mov ax,7
.t3:
 mov [cs:turnp],al
 mov byte [cs:turnmod],10
 pop ax
 xor dx,dx
 mov cx,30
 div cx
 add ax,3                        ; free cells in front of the head 3 ... 6
 cmp ax,6
 jbe .m3
 mov ax,6
.m3:
 mov [cs:minray],al
.easy:
 mov al,[cs:rows]
 mul byte [cs:cols]
 mov [cs:nn],ax
 ; pitch = min(BAW / cols, BAH / rows, 40)
 mov ax,BAW
 xor dx,dx
 mov bl,[cs:cols]
 xor bh,bh
 div bx
 mov cx,ax
 mov ax,BAH
 xor dx,dx
 mov bl,[cs:rows]
 div bx
 cmp ax,cx
 jbe .p1
 mov ax,cx
.p1:
 cmp ax,48
 jbe .p2
 mov ax,48
.p2:
 mov [cs:pitch],ax
 ; line thickness = pitch / 8, 2..5
 mov bx,ax
 mov cl,3
 shr ax,cl
 cmp ax,2
 jae .t1
 mov ax,2
.t1:
 cmp ax,5
 jbe .t2
 mov ax,5
.t2:
 mov [cs:thick],ax
 shr ax,1
 mov [cs:hth],ax
 ; arrow head length = pitch / 2 - 2
 mov ax,bx
 shr ax,1
 sub ax,2
 mov [cs:headlen],ax
 ; board centred in the board area
 mov al,[cs:cols]
 xor ah,ah
 mul bx
 mov [cs:boardw],ax
 mov dx,BAW
 sub dx,ax
 shr dx,1
 add dx,OX
 mov [cs:bx0],dx
 mov al,[cs:rows]
 xor ah,ah
 mul bx
 mov [cs:boardh],ax
 mov dx,BAH
 sub dx,ax
 shr dx,1
 add dx,OY
 mov [cs:by0],dx
 ret

; New game in the current level: same puzzle again, three hearts.
start_level:
 call set_level_geometry
 mov ax,[cs:level]
 mov dx,0x9e37
 mul dx
 add ax,0x2b5d
 or ax,ax
 jnz .s
 inc ax
.s:
 mov [cs:seed],ax
 call generate
 mov byte [cs:hearts],3
 mov byte [cs:won],0
 mov byte [cs:lost],0
 mov byte [cs:hint],0
 mov byte [cs:curvis],0
 mov byte [cs:anim],0
 mov al,[cs:rows]
 shr al,1
 mov [cs:cur_r],al
 mov [cs:old_r],al
 mov al,[cs:cols]
 shr al,1
 mov [cs:cur_c],al
 mov [cs:old_c],al
 mov byte [cs:inited],1
 ret

; Puzzle generator. Arrows are laid out in the reverse order of a solution:
; a new arrow is kept only if the straight line from its head to the edge
; is free of all arrows already on the board (and of itself). It can then
; leave after all later arrows have gone, while the earlier ones are still
; there - so the whole board can always be cleared. The walk is tried from
; both ends.
generate:
 xor bx,bx
.clr:
 mov byte [cs:owner+bx],0
 mov byte [cs:cinfo+bx],0
 inc bx
 cmp bx,MAXN
 jb .clr
 mov byte [cs:narrows],0
 mov word [cs:poolpos],0
 mov word [cs:total],0
 mov ax,[cs:nn]
 mov cl,5
 shl ax,cl                       ; 32 attempts per cell
 mov [cs:tries],ax
.loop:
 dec word [cs:tries]
 jz .done
 cmp byte [cs:narrows],MAXA
 jae .done
 mov bx,[cs:nn]
 call rand_below
 mov bx,ax
 cmp byte [cs:owner+bx],0
 jne .loop
 div byte [cs:cols]              ; AL = row, AH = column
 mov [cs:wr],al
 mov [cs:wc],ah
 mov byte [cs:owner+bx],0xff     ; mark the walk
 mov byte [cs:wlen],1
 mov bl,[cs:maxlen]
 sub bl,[cs:minlen]
 inc bl
 xor bh,bh
 call rand_below
 add al,[cs:minlen]
 mov [cs:wtarget],al
 call rand
 and ah,3
 mov [cs:wdir],ah
.grow:
 mov al,[cs:wlen]
 cmp al,[cs:wtarget]
 jae .walked
 mov bl,[cs:turnmod]
 xor bh,bh
 call rand_below                 ; turn with chance turnp / turnmod
 cmp al,[cs:turnp]
 jae .straight
 call rand
 mov al,1
 test ah,1
 jz .turn
 mov al,3
.turn:
 add [cs:wdir],al
 and byte [cs:wdir],3
.straight:
 mov byte [cs:wk],0
.try:
 xor bh,bh
 mov bl,[cs:wk]
 mov dl,[cs:wdir]
 add dl,[cs:tturn+bx]
 and dl,3
 mov [cs:wnd],dl
 mov bl,[cs:wlen]
 dec bl
 mov al,[cs:wr+bx]
 mov ah,[cs:wc+bx]
 call step
 call onboard
 jc .next_try
 mov [cs:tmp_r],al
 mov [cs:tmp_c],ah
 call idx_of
 cmp byte [cs:owner+bx],0
 jne .next_try
 mov byte [cs:owner+bx],0xff
 mov bl,[cs:wlen]
 xor bh,bh
 mov al,[cs:tmp_r]
 mov [cs:wr+bx],al
 mov al,[cs:tmp_c]
 mov [cs:wc+bx],al
 inc byte [cs:wlen]
 mov al,[cs:wnd]
 mov [cs:wdir],al
 jmp .grow
.next_try:
 inc byte [cs:wk]
 cmp byte [cs:wk],3
 jb .try
.walked:
 cmp byte [cs:wlen],2
 jb .reject
 ; level 30 and up: during the first three quarters of the attempts only
 ; walks of at least minlen cells
 mov ax,[cs:nn]
 mov cl,3
 shl ax,cl
 cmp [cs:tries],ax
 jb .longenough
 mov al,[cs:wlen]
 cmp al,[cs:minlen]
 jb .reject
.longenough:
 ; head = last cell
 mov bl,[cs:wlen]
 xor bh,bh
 mov al,[cs:wr+bx-2]
 mov ah,[cs:wc+bx-2]
 mov dl,[cs:wr+bx-1]
 mov dh,[cs:wc+bx-1]
 call dir_to
 mov dl,al
 mov bl,[cs:wlen]
 xor bh,bh
 mov al,[cs:wr+bx-1]
 mov ah,[cs:wc+bx-1]
 call ray_free
 jnc .commit
 ; head = first cell: reverse the walk
 mov al,[cs:wr+1]
 mov ah,[cs:wc+1]
 mov dl,[cs:wr]
 mov dh,[cs:wc]
 call dir_to
 mov dl,al
 mov al,[cs:wr]
 mov ah,[cs:wc]
 call ray_free
 jc .reject
 call reverse_walk
.commit:
 call commit_walk
 jmp .loop
.reject:
 xor bx,bx
.unmark:
 push bx
 mov al,[cs:wr+bx]
 mov ah,[cs:wc+bx]
 call idx_of
 mov byte [cs:owner+bx],0
 pop bx
 inc bx
 cmp bl,[cs:wlen]
 jb .unmark
 jmp .loop
.done:
 cmp word [cs:level],30
 jb .counted
 call extend_tails
 call fill_gaps
 call extend_tails
.counted:
 mov al,[cs:narrows]
 mov [cs:alive],al
 mov word [cs:removed],0
 ret

; Level 30 and up: close the gaps left by the random walks with arrows of
; two cells - or of one cell, just a head - wherever the line in front of
; the head is free. Laid last, they
; can go first - but they stand in the way of the arrows laid earlier.
fill_gaps:
 mov word [cs:fidx],0
.cell:
 mov bx,[cs:fidx]
 cmp bx,[cs:nn]
 jae .ret
 cmp byte [cs:narrows],MAXA
 jae .ret
 cmp byte [cs:owner+bx],0
 jne .next
 mov ax,bx
 div byte [cs:cols]
 mov [cs:fr],al
 mov [cs:fc],ah
 mov byte [cs:fd],0
.dir:
 mov al,[cs:fr]
 mov ah,[cs:fc]
 mov dl,[cs:fd]
 call step
 call onboard
 jc .nextdir
 mov [cs:tmp_r],al
 mov [cs:tmp_c],ah
 call idx_of
 cmp byte [cs:owner+bx],0
 jne .nextdir
 mov al,[cs:tmp_r]               ; tail = this cell, head = neighbour
 mov ah,[cs:tmp_c]
 mov dl,[cs:fd]
 call ray_free
 jnc .take1
 mov al,[cs:fr]                  ; tail = neighbour, head = this cell
 mov ah,[cs:fc]
 mov dl,[cs:fd]
 add dl,2
 and dl,3
 call ray_free
 jnc .take2
.nextdir:
 inc byte [cs:fd]
 cmp byte [cs:fd],4
 jb .dir
 ; no pair fits: an arrow of one cell (just the head)
 mov byte [cs:fd],0
.single:
 mov al,[cs:fr]
 mov ah,[cs:fc]
 mov dl,[cs:fd]
 call ray_free
 jnc .take0
 inc byte [cs:fd]
 cmp byte [cs:fd],4
 jb .single
.next:
 inc word [cs:fidx]
 jmp .cell
.take0:
 mov al,[cs:fr]
 mov [cs:wr],al
 mov al,[cs:fc]
 mov [cs:wc],al
 mov al,[cs:fd]
 mov [cs:wsdir],al
 mov byte [cs:wlen],1
 call commit_walk
 jmp .next
.take1:
 mov al,[cs:fr]
 mov [cs:wr],al
 mov al,[cs:fc]
 mov [cs:wc],al
 mov al,[cs:tmp_r]
 mov [cs:wr+1],al
 mov al,[cs:tmp_c]
 mov [cs:wc+1],al
 jmp .commit
.take2:
 mov al,[cs:tmp_r]
 mov [cs:wr],al
 mov al,[cs:tmp_c]
 mov [cs:wc],al
 mov al,[cs:fr]
 mov [cs:wr+1],al
 mov al,[cs:fc]
 mov [cs:wc+1],al
.commit:
 mov byte [cs:wlen],2
 call commit_walk
 jmp .next
.ret:
 ret

; Level 30 and up: an empty cell next to the tail of an arrow becomes its
; new tail - if no arrow laid after it (or the arrow itself) points its head
; at that cell. Arrows laid later leave earlier, while this one is still
; there, so their lines must stay clear; earlier ones leave after it.
; Repeats until nothing changes.
extend_tails:
.pass:
 mov byte [cs:fchg],0
 mov word [cs:fidx],0
.cell:
 mov bx,[cs:fidx]
 cmp bx,[cs:nn]
 jae .endpass
 cmp byte [cs:owner+bx],0
 jne .next
 mov ax,bx
 div byte [cs:cols]
 mov [cs:fr],al
 mov [cs:fc],ah
 call heads_at
 mov byte [cs:fd],0
.nb:
 mov al,[cs:fr]
 mov ah,[cs:fc]
 mov dl,[cs:fd]
 call step
 call onboard
 jc .nbn
 call idx_of
 mov al,[cs:owner+bx]
 or al,al
 jz .nbn
 cmp al,[cs:fmax]
 jbe .nbn
 mov [cs:nbidx],bx
 dec al
 mov [cs:fid],al
 call arrow_load
 cmp byte [cs:plen],MAXLEN
 jae .nbn
 mov byte [cs:wk],0
 call pool_cell
 cmp bx,[cs:nbidx]               ; is the neighbour its tail?
 jne .nbn
 call insert_tail
 mov byte [cs:fchg],1
 jmp .next
.nbn:
 inc byte [cs:fd]
 cmp byte [cs:fd],4
 jb .nb
.next:
 inc word [cs:fidx]
 jmp .cell
.endpass:
 cmp byte [cs:fchg],0
 jne .pass
 ret

; fmax = highest owner value (arrow number + 1) of the heads that point at
; cell fr/fc from any distance, 0 if none
heads_at:
 mov byte [cs:fmax],0
 mov byte [cs:fk],0
.dir:
 mov al,[cs:fr]
 mov ah,[cs:fc]
.walk:
 mov dl,[cs:fk]
 call step
 call onboard
 jc .ndir
 push ax
 call idx_of
 pop ax
 mov dl,[cs:cinfo+bx]
 test dl,0x40
 jz .walk
 mov cl,3
 shr dl,cl
 and dl,7
 dec dl                          ; head direction
 mov cl,[cs:fk]
 add cl,2
 and cl,3                        ; pointing back at the cell?
 cmp dl,cl
 jne .walk
 mov dl,[cs:owner+bx]
 cmp dl,[cs:fmax]
 jbe .walk
 mov [cs:fmax],dl
 jmp .walk
.ndir:
 inc byte [cs:fk]
 cmp byte [cs:fk],4
 jb .dir
 ret

; Make cell fidx the new tail of arrow fid (old tail nbidx, direction fd
; from the new to the old tail): open a slot at the start of its block in
; pool[], shift the blocks of the later arrows.
insert_tail:
 mov si,[cs:poolpos]
 shl si,1
 mov di,[cs:pstart]
 shl di,1
.shift:
 cmp si,di
 jbe .slot
 mov ax,[cs:pool+si-2]
 mov [cs:pool+si],ax
 sub si,2
 jmp .shift
.slot:
 mov ax,[cs:fidx]
 mov [cs:pool+di],ax
 inc word [cs:poolpos]
 inc word [cs:total]
 mov bl,[cs:fid]
 xor bh,bh
 inc byte [cs:alen+bx]
.later:
 inc bx
 cmp bl,[cs:narrows]
 jae .cells
 shl bx,1
 inc word [cs:astart+bx]
 shr bx,1
 jmp .later
.cells:
 mov bx,[cs:fidx]
 mov al,[cs:fid]
 inc al
 mov [cs:owner+bx],al
 mov al,[cs:fd]                  ; new tail: next cell in direction fd
 inc al
 mov cl,3
 shl al,cl
 mov [cs:cinfo+bx],al
 mov bx,[cs:nbidx]               ; old tail: previous cell opposite to fd
 mov al,[cs:fd]
 add al,2
 and al,3
 inc al
 or [cs:cinfo+bx],al
 ret

; AL/AH = head, DL = direction. CF = 1 when a cell up to the edge is taken.
ray_free:
 mov word [cs:raylen],0
.l:
 call step
 call onboard
 jc .free
 push ax
 push dx
 call idx_of
 pop dx
 pop ax
 cmp byte [cs:owner+bx],0
 jne .blocked
 inc word [cs:raylen]
 jmp .l
.free:
 ; during the first three quarters of the attempts the head must see at
 ; least minray free cells (level 30 and up), so that it points deep into
 ; the board and arrows laid later stand in its way
 mov ax,[cs:nn]
 mov cl,3
 shl ax,cl
 cmp [cs:tries],ax
 jb .ok
 mov al,[cs:minray]
 xor ah,ah
 cmp [cs:raylen],ax
 jb .blocked
.ok:
 clc
 ret
.blocked:
 stc
 ret

reverse_walk:
 xor si,si
 mov bl,[cs:wlen]
 xor bh,bh
 dec bx
.l:
 cmp si,bx
 jae .d
 mov al,[cs:wr+si]
 xchg al,[cs:wr+bx]
 mov [cs:wr+si],al
 mov al,[cs:wc+si]
 xchg al,[cs:wc+bx]
 mov [cs:wc+si],al
 inc si
 dec bx
 jmp .l
.d:
 ret

; Store the walk (tail ... head) as arrow number narrows.
commit_walk:
 mov bl,[cs:narrows]
 xor bh,bh
 mov ax,[cs:poolpos]
 shl bx,1
 mov [cs:astart+bx],ax
 shr bx,1
 mov al,[cs:wlen]
 mov [cs:alen+bx],al
 xor ah,ah
 add [cs:total],ax
 mov byte [cs:wk],0
.cell:
 mov bl,[cs:wk]
 xor bh,bh
 ; info byte: bits 0-2 = direction to the previous cell + 1,
 ; bits 3-5 = direction to the next cell + 1, bit 6 = head
 mov byte [cs:winfo],0
 or bl,bl
 jz .noprev
 mov al,[cs:wr+bx]
 mov ah,[cs:wc+bx]
 mov dl,[cs:wr+bx-1]
 mov dh,[cs:wc+bx-1]
 call dir_to
 inc al
 mov [cs:winfo],al
 mov bl,[cs:wk]
 xor bh,bh
.noprev:
 inc bl
 cmp bl,[cs:wlen]
 jae .head
 mov al,[cs:wr+bx-1]
 mov ah,[cs:wc+bx-1]
 mov dl,[cs:wr+bx]
 mov dh,[cs:wc+bx]
 call dir_to
 jmp .setnext
.head:
 mov al,[cs:wsdir]               ; arrow of one cell: direction given
 cmp byte [cs:wlen],1
 je .onecell
 mov al,[cs:wr+bx-2]
 mov ah,[cs:wc+bx-2]
 mov dl,[cs:wr+bx-1]
 mov dh,[cs:wc+bx-1]
 call dir_to
.onecell:
 or byte [cs:winfo],0x40
.setnext:
 inc al
 mov cl,3
 shl al,cl
 or [cs:winfo],al
 mov bl,[cs:wk]
 xor bh,bh
 mov al,[cs:wr+bx]
 mov ah,[cs:wc+bx]
 call idx_of
 mov al,[cs:narrows]
 inc al
 mov [cs:owner+bx],al
 mov al,[cs:winfo]
 mov [cs:cinfo+bx],al
 mov si,[cs:poolpos]
 shl si,1
 mov [cs:pool+si],bx
 inc word [cs:poolpos]
 inc byte [cs:wk]
 mov al,[cs:wk]
 cmp al,[cs:wlen]
 jb .cell
 inc byte [cs:narrows]
 ret

; ---------------------------------------------------------------- moving
; Arrow aid starts. path[] holds its cells (tail ... head) followed by the
; cells in front of its head; the arrow always covers path[lo .. lo+len-1].
fire:
 call hint_off
 mov bl,[cs:aid]
 xor bh,bh
 mov al,[cs:alen+bx]
 mov [cs:plen],al
 shl bx,1
 mov ax,[cs:astart+bx]
 mov [cs:pstart],ax
 mov byte [cs:wk],0
.cells:
 call pool_cell
 mov ax,bx
 div byte [cs:cols]
 mov dl,[cs:cinfo+bx]
 mov bl,[cs:wk]
 xor bh,bh
 mov [cs:pr+bx],al
 mov [cs:pc+bx],ah
 mov [cs:hinfo],dl
 inc byte [cs:wk]
 mov al,[cs:wk]
 cmp al,[cs:plen]
 jb .cells
 ; head direction from the info byte of the last cell
 mov dl,[cs:hinfo]
 mov cl,3
 shr dl,cl
 and dl,7
 dec dl
 mov [cs:hdir],dl
 ; cells in front of the head up to an arrow or the edge
 mov bl,[cs:plen]
 xor bh,bh
 mov [cs:ptot],bl
 mov byte [cs:blocked],0
 mov al,[cs:pr+bx-1]
 mov ah,[cs:pc+bx-1]
.ray:
 mov dl,[cs:hdir]
 call step
 call onboard
 jc .edge
 push ax
 call idx_of
 pop ax
 cmp byte [cs:owner+bx],0
 jne .hit
 call path_add
 jmp .ray
.hit:
 mov byte [cs:blocked],1
 jmp .laid
.edge:
 ; free: len more cells beyond the edge, so the tail leaves too
 mov cl,[cs:plen]
.out:
 push cx
 call path_add
 mov dl,[cs:hdir]
 call step
 pop cx
 dec cl
 jnz .out
.laid:
 mov al,[cs:ptot]
 sub al,[cs:plen]
 mov [cs:steps],al
 call set_owner_zero
 mov byte [cs:anim],1
 mov byte [cs:lo],0
 mov byte [cs:acol],C_MOVE
 call frame_all
 cmp byte [cs:blocked],0
 jne .bump
 ; ---- the arrow leaves the board
.go:
 mov al,[cs:lo]
 cmp al,[cs:steps]
 jae .gone
 call sleep
 call frame_fwd
 jmp .go
.gone:
 mov byte [cs:anim],0
 mov al,[cs:plen]
 xor ah,ah
 add [cs:removed],ax
 dec byte [cs:alive]
 jnz .panel
 mov byte [cs:won],1
 mov ax,[cs:level]
 inc ax
 cmp ax,MAXLEVEL
 jbe .ml
 mov ax,MAXLEVEL
.ml:
 cmp ax,[cs:maxlevel]
 jbe .panel_save
 mov [cs:maxlevel],ax
.panel_save:
 call save_progress
.panel:
 call panel_now
 ret
 ; ---- the arrow bumps into another one and slides back
.bump:
.fw:
 mov al,[cs:lo]
 cmp al,[cs:steps]
 jae .flash
 call sleep
 call frame_fwd
 jmp .fw
.flash:
 call sleep
 mov byte [cs:acol],C_HIT
 call frame_all
 mov ax,15
 call sleep_ax
 mov byte [cs:acol],C_MOVE
 call frame_all
.bw:
 cmp byte [cs:lo],0
 je .home
 call sleep
 call frame_back
 jmp .bw
.home:
 call sleep
 call set_owner_back
 mov byte [cs:anim],0
 call frame_all
 dec byte [cs:hearts]
 jnz .panel
 mov byte [cs:lost],1
 jmp .panel

; append AL/AH to the path
path_add:
 mov bl,[cs:ptot]
 xor bh,bh
 cmp bl,MAXP
 jae .full
 mov [cs:pr+bx],al
 mov [cs:pc+bx],ah
 inc byte [cs:ptot]
.full:
 ret

; ---------------------------------------------------------------- hint
; Shows (green) the first arrow that can leave the board right now.
show_hint:
 cmp byte [cs:won],0
 jne .ret
 cmp byte [cs:lost],0
 jne .ret
 call hint_off
 mov byte [cs:haid],0
.l:
 mov al,[cs:haid]
 cmp al,[cs:narrows]
 jae .ret
 call arrow_load
 mov byte [cs:wk],0
 call pool_cell
 mov al,[cs:haid]
 inc al
 cmp [cs:owner+bx],al            ; still on the board?
 jne .next
 mov al,[cs:plen]
 dec al
 mov [cs:wk],al
 call pool_cell                  ; head
 mov dl,[cs:cinfo+bx]
 mov cl,3
 shr dl,cl
 and dl,7
 dec dl
 mov ax,bx
 div byte [cs:cols]
 call ray_free
 jc .next
 mov al,[cs:haid]
 inc al
 mov [cs:hint],al
 jmp draw_arrow_cells
.next:
 inc byte [cs:haid]
 jmp .l
.ret:
 ret

; Takes the green colour off the hinted arrow again.
hint_off:
 mov al,[cs:hint]
 or al,al
 jz .ret
 mov byte [cs:hint],0
 dec al
 call arrow_load
 jmp draw_arrow_cells
.ret:
 ret

; AL = arrow number -> pstart, plen
arrow_load:
 mov bl,al
 xor bh,bh
 mov al,[cs:alen+bx]
 mov [cs:plen],al
 shl bx,1
 mov ax,[cs:astart+bx]
 mov [cs:pstart],ax
 ret

; repaint the cells of the arrow at pool[pstart], plen cells
draw_arrow_cells:
 call gs_begin
 jc .ret
 mov byte [cs:wk],0
.l:
 call pool_cell
 mov ax,bx
 div byte [cs:cols]
 call draw_cell_rc
 inc byte [cs:wk]
 mov al,[cs:wk]
 cmp al,[cs:plen]
 jb .l
 call gs_end
.ret:
 ret

; BX = cell index of cell wk of the arrow starting at pool[pstart]
pool_cell:
 mov bl,[cs:wk]
 xor bh,bh
 add bx,[cs:pstart]
 shl bx,1
 mov bx,[cs:pool+bx]
 ret

; free the cells of arrow aid / give them back
set_owner_zero:
 mov byte [cs:tmp_r],0
 jmp set_owner
set_owner_back:
 mov al,[cs:aid]
 inc al
 mov [cs:tmp_r],al
set_owner:
 mov byte [cs:wk],0
.l:
 call pool_cell
 mov al,[cs:tmp_r]
 mov [cs:owner+bx],al
 inc byte [cs:wk]
 mov al,[cs:wk]
 cmp al,[cs:plen]
 jb .l
 ret

; repaint path[lo .. lo+len-1]
frame_all:
 call gs_begin
 jc .out
 mov al,[cs:lo]
 mov [cs:pj],al
.l:
 mov al,[cs:pj]
 call draw_path_cell
 inc byte [cs:pj]
 mov al,[cs:pj]
 sub al,[cs:lo]
 cmp al,[cs:plen]
 jb .l
 call gs_end
.out:
 ret

; one step forward / back: only four cells change (old and new tail,
; old and new head)
frame_fwd:
 mov al,[cs:lo]
 mov [cs:pbase],al
 inc byte [cs:lo]
 jmp frame_step
frame_back:
 dec byte [cs:lo]
 mov al,[cs:lo]
 mov [cs:pbase],al
frame_step:
 call gs_begin
 jc .out
 mov al,[cs:pbase]
 call draw_path_cell
 mov al,[cs:pbase]
 inc al
 call draw_path_cell
 mov al,[cs:pbase]
 add al,[cs:plen]
 dec al
 call draw_path_cell
 mov al,[cs:pbase]
 add al,[cs:plen]
 call draw_path_cell
 call gs_end
.out:
 ret

; AL = path index. Draws that cell (DI = GState).
draw_path_cell:
 mov [cs:pk],al
 cmp al,[cs:ptot]
 jae .out
 xor bh,bh
 mov bl,al
 mov al,[cs:pr+bx]
 mov ah,[cs:pc+bx]
 call onboard
 jc .out
 mov [cs:tmp_r],al
 mov [cs:tmp_c],ah
 ; inside the moving arrow?
 cmp byte [cs:anim],0
 je .static
 mov al,[cs:pk]
 sub al,[cs:lo]
 jb .static
 cmp al,[cs:plen]
 jae .static
 mov byte [cs:pinfo],0
 or al,al
 jz .noprev
 xor bh,bh
 mov bl,[cs:pk]
 mov al,[cs:pr+bx]
 mov ah,[cs:pc+bx]
 mov dl,[cs:pr+bx-1]
 mov dh,[cs:pc+bx-1]
 call dir_to
 inc al
 mov [cs:pinfo],al
.noprev:
 mov al,[cs:pk]
 sub al,[cs:lo]
 inc al
 cmp al,[cs:plen]
 jae .ishead
 xor bh,bh
 mov bl,[cs:pk]
 mov al,[cs:pr+bx]
 mov ah,[cs:pc+bx]
 mov dl,[cs:pr+bx+1]
 mov dh,[cs:pc+bx+1]
 call dir_to
 jmp .next
.ishead:
 mov al,[cs:hdir]                ; the head always moves straight on
 or byte [cs:pinfo],0x40
.next:
 inc al
 mov cl,3
 shl al,cl
 or [cs:pinfo],al
 mov al,[cs:tmp_r]
 mov ah,[cs:tmp_c]
 call cell_geometry
 call erase_cell
 mov al,[cs:acol]
 mov [cs:pcol],al
 call draw_piece
 call draw_cursor
.out:
 ret
.static:
 mov al,[cs:tmp_r]
 mov ah,[cs:tmp_c]
 jmp draw_cell_rc

; ---------------------------------------------------------------- drawing
draw_text:
 push ds
 push cs
 pop ds
 push di
 KCALL 330                       ; GrDrawText
 pop di
 pop ds
 ret

set_area:
 push di
 KCALL 355                       ; GrSetAreaColor
 pop di
 ret

set_text_color:
 push di
 KCALL 359                       ; GrSetTextColor
 pop di
 ret

set_font:
 push di
 KCALL 366                       ; GrSetFont
 pop di
 ret

fill_rect:
 push di
 KCALL 336                       ; GrFillRect
 pop di
 ret

ui_font:
 mov cx,FONT_UI
 mov dx,10
 mov ax,10
 jmp set_font

big_font:
 mov cx,FONT_TITLE
 mov dx,18
 mov ax,18
 jmp set_font

; AL = row, AH = column -> gx, gy (cell corner), lx, ly (line corner)
cell_geometry:
 push ax
 mov al,ah
 xor ah,ah
 mul word [cs:pitch]
 add ax,[cs:bx0]
 mov [cs:gx],ax
 pop ax
 xor ah,ah
 mul word [cs:pitch]
 add ax,[cs:by0]
 mov [cs:gy],ax
 mov ax,[cs:pitch]
 shr ax,1
 sub ax,[cs:hth]
 mov bx,ax
 add ax,[cs:gx]
 mov [cs:lx],ax
 add bx,[cs:gy]
 mov [cs:ly],bx
 ret

erase_cell:
 mov ax,C_WHITE
 call set_area
 mov ax,[cs:gx]
 mov bx,[cs:gy]
 mov cx,ax
 add cx,[cs:pitch]
 mov dx,bx
 add dx,[cs:pitch]
 jmp fill_rect

; AL = row, AH = column: the cell as it is now (arrow piece or dot)
draw_cell_rc:
 push ax
 call cell_geometry
 call erase_cell
 pop ax
 call idx_of
 cmp byte [cs:owner+bx],0
 je .empty
 mov al,[cs:cinfo+bx]
 mov [cs:pinfo],al
 mov byte [cs:pcol],C_ARROW
 mov al,[cs:owner+bx]
 cmp al,[cs:hint]
 jne .colour
 mov byte [cs:pcol],C_HINT
.colour:
 call draw_piece
 jmp draw_cursor
.empty:
 cmp byte [cs:grid],0
 je .nodot
 mov ax,C_LGREY
 call set_area
 mov ax,[cs:pitch]
 shr ax,1
 add ax,[cs:gx]
 dec ax
 mov bx,[cs:pitch]
 shr bx,1
 add bx,[cs:gy]
 dec bx
 mov cx,ax
 add cx,3
 mov dx,bx
 add dx,3
 call fill_rect
.nodot:
 jmp draw_cursor

; Red frame around the keyboard cell when the current cell (gx/gy) is it.
draw_cursor:
 cmp byte [cs:curvis],0
 je .no
 mov al,[cs:cur_c]
 xor ah,ah
 mul word [cs:pitch]
 add ax,[cs:bx0]
 cmp ax,[cs:gx]
 jne .no
 mov al,[cs:cur_r]
 xor ah,ah
 mul word [cs:pitch]
 add ax,[cs:by0]
 cmp ax,[cs:gy]
 jne .no
 mov ax,C_RED
 call set_area
 mov ax,[cs:gx]
 mov bx,[cs:gy]
 mov cx,ax
 add cx,[cs:pitch]
 mov dx,bx
 add dx,2
 call fill_rect                  ; top
 mov ax,[cs:gx]
 mov dx,[cs:gy]
 add dx,[cs:pitch]
 mov bx,dx
 sub bx,2
 mov cx,ax
 add cx,[cs:pitch]
 call fill_rect                  ; bottom
 mov ax,[cs:gx]
 mov bx,[cs:gy]
 mov cx,ax
 add cx,2
 mov dx,bx
 add dx,[cs:pitch]
 call fill_rect                  ; left
 mov cx,[cs:gx]
 add cx,[cs:pitch]
 mov ax,cx
 sub ax,2
 mov bx,[cs:gy]
 mov dx,bx
 add dx,[cs:pitch]
 call fill_rect                  ; right
.no:
 ret

; Piece of an arrow in the current cell: pinfo (see commit_walk), pcol.
draw_piece:
 mov al,[cs:pcol]
 xor ah,ah
 call set_area
 mov ax,[cs:lx]                  ; centre square
 mov bx,[cs:ly]
 mov cx,ax
 add cx,[cs:thick]
 mov dx,bx
 add dx,[cs:thick]
 call fill_rect
 mov al,[cs:pinfo]
 and al,7
 jz .noprev
 dec al
 call half_line
.noprev:
 mov al,[cs:pinfo]
 mov cl,3
 shr al,cl
 and al,7
 jz .done
 dec al
 test byte [cs:pinfo],0x40
 jnz head_tri
 jmp half_line
.done:
 ret

; AL = direction: line from the centre to the cell edge
half_line:
 mov bx,[cs:ly]
 mov dx,bx
 add dx,[cs:thick]
 mov si,[cs:lx]
 mov cx,si
 add cx,[cs:thick]
 cmp al,0
 jne .u
 mov ax,si                       ; right
 mov cx,[cs:gx]
 add cx,[cs:pitch]
 jmp fill_rect
.u:
 cmp al,1
 jne .l
 mov ax,si                       ; up
 mov bx,[cs:gy]
 jmp fill_rect
.l:
 cmp al,2
 jne .d
 mov ax,[cs:gx]                  ; left
 jmp fill_rect
.d:
 mov ax,si                       ; down
 mov dx,[cs:gy]
 add dx,[cs:pitch]
 jmp fill_rect

; AL = direction: arrow head (triangle from columns/rows of one pixel)
head_tri:
 mov [cs:tdir],al
 mov word [cs:tt],0
.l:
 mov ax,[cs:tt]
 cmp ax,[cs:headlen]
 jae .done
 cmp word [cs:pitch],20
 jb .steep                       ; small cells: 45 degree head
 shr ax,1
.steep:
 mov [cs:thalf],ax
 mov al,[cs:tdir]
 cmp al,0
 je .r
 cmp al,2
 je .left
 ; vertical: rows
 mov ax,[cs:lx]
 sub ax,[cs:thalf]
 mov cx,[cs:lx]
 add cx,[cs:thick]
 add cx,[cs:thalf]
 cmp byte [cs:tdir],1
 jne .down
 mov bx,[cs:gy]                  ; up: tip at the top
 inc bx
 add bx,[cs:tt]
 jmp .row
.down:
 mov bx,[cs:gy]
 add bx,[cs:pitch]
 sub bx,2
 sub bx,[cs:tt]
.row:
 mov dx,bx
 inc dx
 call fill_rect
 jmp .n
.r:
 mov ax,[cs:gx]
 add ax,[cs:pitch]
 sub ax,2
 sub ax,[cs:tt]
 jmp .col
.left:
 mov ax,[cs:gx]
 inc ax
 add ax,[cs:tt]
.col:
 mov cx,ax
 inc cx
 mov bx,[cs:ly]
 sub bx,[cs:thalf]
 mov dx,[cs:ly]
 add dx,[cs:thick]
 add dx,[cs:thalf]
 call fill_rect
.n:
 inc word [cs:tt]
 jmp .l
.done:
 ret

paint:
 mov ax,C_WHITE
 call set_area
 FILL 0,0,VIEW_W,VIEW_H
 mov ax,C_BLACK
 call set_text_color
 call big_font
 mov ax,OX
 mov bx,10
 mov si,title
 mov cx,title_end-title
 call draw_text
 ; faint frame around the board
 mov ax,C_LGREY
 call set_area
 mov ax,[cs:bx0]
 sub ax,4
 mov bx,[cs:by0]
 sub bx,4
 mov cx,[cs:bx0]
 add cx,[cs:boardw]
 add cx,4
 mov dx,[cs:by0]
 add dx,[cs:boardh]
 add dx,4
 call fill_rect
 mov ax,C_WHITE
 call set_area
 mov ax,[cs:bx0]
 sub ax,3
 mov bx,[cs:by0]
 sub bx,3
 mov cx,[cs:bx0]
 add cx,[cs:boardw]
 add cx,3
 mov dx,[cs:by0]
 add dx,[cs:boardh]
 add dx,3
 call fill_rect
 mov byte [cs:tmp_r],0
.row:
 mov byte [cs:tmp_c],0
.col:
 mov al,[cs:tmp_r]
 mov ah,[cs:tmp_c]
 call draw_cell_rc
 inc byte [cs:tmp_c]
 mov al,[cs:tmp_c]
 cmp al,[cs:cols]
 jb .col
 inc byte [cs:tmp_r]
 mov al,[cs:tmp_r]
 cmp al,[cs:rows]
 jb .row
 jmp paint_panel

; Repaint just the side panel (after an arrow has moved).
panel_now:
 call gs_begin
 jc .out
 mov ax,C_WHITE
 call set_area
 FILL PX,OY-4,VIEW_W,VIEW_H
 call paint_panel
 call gs_end
.out:
 ret

; ---- text buffer helpers
buf_reset:
 mov word [cs:blen],0
 ret

buf_str:
 jcxz .done
 mov al,[cs:si]
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 inc si
 dec cx
 jmp buf_str
.done:
 ret

buf_num:
 xor cx,cx
 mov bx,10
.div:
 xor dx,dx
 div bx
 push dx
 inc cx
 or ax,ax
 jnz .div
.out:
 pop ax
 add al,'0'
 mov bx,[cs:blen]
 mov [cs:buf+bx],al
 inc word [cs:blen]
 loop .out
 ret

buf_draw:
 mov si,buf
 mov cx,[cs:blen]
 jmp draw_text

; heart number AX (0..2), colour BX
draw_heart:
 push bx
 mov cx,26
 mul cx
 add ax,PX
 mov [cs:hx],ax
 pop ax
 call set_area
 mov si,heart_rects
.l:
 mov al,[cs:si]
 cmp al,0xff
 je .d
 push si
 xor ah,ah
 shl ax,1
 add ax,[cs:hx]
 push ax
 mov al,[cs:si+1]
 xor ah,ah
 shl ax,1
 add ax,OY+30
 mov bx,ax
 mov al,[cs:si+2]
 xor ah,ah
 shl ax,1
 add ax,[cs:hx]
 mov cx,ax
 mov al,[cs:si+3]
 xor ah,ah
 shl ax,1
 add ax,OY+30
 mov dx,ax
 pop ax
 call fill_rect
 pop si
 add si,4
 jmp .l
.d:
 ret

paint_panel:
 mov ax,C_BLACK
 call set_text_color
 call big_font
 call buf_reset
 mov si,s_level
 mov cx,s_level_end-s_level
 call buf_str
 mov ax,[cs:level]
 call buf_num
 mov ax,PX
 mov bx,OY-4
 call buf_draw
 ; hearts
 mov word [cs:hi],0
.heart:
 mov bx,C_LRED
 mov al,[cs:hearts]
 xor ah,ah
 cmp [cs:hi],ax
 jb .hc
 mov bx,C_LGREY
.hc:
 mov ax,[cs:hi]
 call draw_heart
 inc word [cs:hi]
 cmp word [cs:hi],3
 jb .heart
 ; Pfeile: a von b
 mov ax,C_BLACK
 call set_text_color
 call ui_font
 call buf_reset
 mov si,s_arrows
 mov cx,s_arrows_end-s_arrows
 call buf_str
 mov al,[cs:alive]
 xor ah,ah
 call buf_num
 mov si,s_of
 mov cx,s_of_end-s_of
 call buf_str
 mov al,[cs:narrows]
 xor ah,ah
 call buf_num
 mov ax,PX
 mov bx,OY+56
 call buf_draw
 ; progress bar
 mov ax,C_DGREY
 call set_area
 FILL PX,OY+74,PX+BAR_W,OY+84
 mov ax,C_WHITE
 call set_area
 FILL PX+1,OY+75,PX+BAR_W-1,OY+83
 mov ax,[cs:removed]
 mov cx,BAR_W-2
 mul cx
 mov cx,[cs:total]
 or cx,cx
 jz .nobar
 div cx
 or ax,ax
 jz .nobar
 add ax,PX+1
 push ax
 mov ax,C_LBLUE
 call set_area
 pop cx
 mov ax,PX+1
 mov bx,OY+75
 mov dx,OY+83
 call fill_rect
.nobar:
 ; status
 cmp byte [cs:won],0
 jne .won
 cmp byte [cs:lost],0
 je .hints
 mov ax,C_RED
 call set_text_color
 call big_font
 mov ax,PX
 mov bx,OY+94
 mov si,s_lost
 mov cx,s_lost_end-s_lost
 call draw_text
 mov si,s_lost2
 mov cx,s_lost2_end-s_lost2
 jmp .sub
.won:
 mov ax,C_GREEN
 call set_text_color
 call big_font
 mov ax,PX
 mov bx,OY+94
 mov si,s_won
 mov cx,s_won_end-s_won
 call draw_text
 mov si,s_won2
 mov cx,s_won2_end-s_won2
 call can_next
 jnc .sub
 mov si,s_last
 mov cx,s_last_end-s_last
.sub:
 push si
 push cx
 mov ax,C_BLACK
 call set_text_color
 call ui_font
 pop cx
 pop si
 mov ax,PX
 mov bx,OY+118
 call draw_text
.hints:
 mov ax,C_DGREY
 call set_text_color
 call ui_font
 mov bx,OY+150
 mov si,hints
.hint:
 xor cx,cx
 mov cl,[cs:si]
 jcxz .hints_done
 inc si
 mov ax,PX
 push si
 push cx
 push bx
 call draw_text
 pop bx
 pop cx
 pop si
 add si,cx
 add bx,16
 jmp .hint
.hints_done:
 ret

; ---------------------------------------------------------------- progress
; STATE\GEOARROW.SAV: 'G','A', highest unlocked level, current level.
goto_state:
 mov ax,0
 KCALL 76
 mov bx,0
 mov dx,statedir
 KCALL 51                        ; FileSetCurrentPath
 ret

load_progress:
 push ds
 push cs
 pop ds
 mov word [savebuf],0
 call goto_state
 mov al,0xc0
 mov dx,savename
 KCALL 52                        ; FileOpen
 jc .out
 push ax
 mov bx,ax
 mov al,0
 mov cx,6
 mov dx,savebuf
 KCALL 58                        ; FileRead
 pop bx
 mov ax,0
 KCALL 54                        ; FileClose
 cmp word [savebuf],'GA'
 jne .out
 mov ax,[savebuf+2]
 cmp ax,1
 jb .out
 cmp ax,MAXLEVEL
 ja .out
 mov [maxlevel],ax
 mov bx,[savebuf+4]
 cmp bx,1
 jb .out
 cmp bx,ax
 ja .out
 mov [level],bx
.out:
 pop ds
 ret

save_progress:
 push ds
 push cs
 pop ds
 call goto_state
 mov word [savebuf],'GA'
 mov ax,[maxlevel]
 mov [savebuf+2],ax
 mov ax,[level]
 mov [savebuf+4],ax
 mov ah,1
 mov al,0xc1
 mov cx,0
 mov dx,savename
 KCALL 53                        ; FileCreate
 jc .out
 push ax
 mov bx,ax
 mov cx,6
 mov ax,0
 mov dx,savebuf
 KCALL 59                        ; FileWrite
 pop bx
 mov ax,0
 KCALL 54                        ; FileClose
.out:
 pop ds
 ret

; ---------------------------------------------------------------- data
%macro LINE 1+
 db %%e-%%s
%%s: db %1
%%e:
%endmacro

title: db 'GeoArrows'
title_end:
%ifdef LANG_EN
s_level: db 'Level '
s_level_end:
s_arrows: db 'Arrows left: '
s_arrows_end:
s_of: db ' of '
s_of_end:
s_won: db 'Well done!'
s_won_end:
s_won2: db 'Click or N: next level'
s_won2_end:
s_last: db 'Click: play again'
s_last_end:
s_lost: db 'No hearts left'
s_lost_end:
s_lost2: db 'Click or R: try again'
s_lost2_end:
hints:
 LINE 'Click an arrow: it flies'
 LINE 'off past its head.'
 LINE 'Arrow keys: choose a cell'
 LINE 'Space: send the arrow'
 LINE 'R: restart G: dots T: hint'
 LINE 'N / P: next / prev. level'
 LINE 'A crash costs one heart.'
 LINE 'Goal: clear the board.'
 db 0
%else
s_level: db 'Level '
s_level_end:
s_arrows: db 'Pfeile: '
s_arrows_end:
s_of: db ' von '
s_of_end:
s_won: db 'Geschafft!'
s_won_end:
s_won2: db 'Klick oder N: n',0x8A,'chstes Level'
s_won2_end:
s_last: db 'Klick: noch einmal'
s_last_end:
s_lost: db 'Keine Herzen mehr'
s_lost_end:
s_lost2: db 'Klick oder R: noch einmal'
s_lost2_end:
hints:
 LINE 'Klick auf einen Pfeil:'
 LINE 'er fliegt zur Spitze hinaus.'
 LINE 'Pfeiltasten: Feld w',0x8A,'hlen'
 LINE 'Leertaste: losschicken'
 LINE 'R: neu  G: Raster  T: Tipp'
 LINE 'N / P: Level vor / zur',0x9F,'ck'
 LINE 'Ansto',0xA7,'en kostet ein Herz.'
 LINE 'Ziel: Spielfeld leeren.'
 db 0
%endif

%ifdef LANG_EN
savename: db 'GEOARREN.SAV',0
%else
savename: db 'GEOARROW.SAV',0
%endif
statedir: db 'STATE',0

; direction tables: 0 right, 1 up, 2 left, 3 down
tdr:   db 0, 0xff, 0, 1
tdc:   db 1, 0, 0xff, 0
tturn: db 0, 1, 3                   ; walk: ahead, left, right
; heart 11 x 9 units (drawn twice the size): x0, y0, x1, y1
heart_rects:
 db 1,0,4,1, 7,0,10,1
 db 0,1,5,2, 6,1,11,2
 db 0,2,11,4
 db 1,4,10,5, 2,5,9,6, 3,6,8,7, 4,7,7,8, 5,8,6,9
 db 0xff

; ---- state (CS-relative, writable code resource)
seed:     dw 0x1234
level:    dw 1
maxlevel: dw 1
savebuf:  times 6 db 0
inited:   db 0
grid:     db 1
won:      db 0
lost:     db 0
hearts:   db 3
anim:     db 0
rows:     db 4
cols:     db 5
maxlen:   db 4
turnp:    db 2
turnmod:  db 5
minray:   db 0
minlen:   db 2
raylen:   dw 0
nn:       dw 20
pitch:    dw 40
thick:    dw 5
hth:      dw 2
headlen:  dw 18
bx0:      dw 0
by0:      dw 0
boardw:   dw 0
boardh:   dw 0
curvis:   db 0
cur_r:    db 0
cur_c:    db 0
old_r:    db 0
old_c:    db 0
tmp_r:    db 0
tmp_c:    db 0
narrows:  db 0
alive:    db 0
total:    dw 0
removed:  dw 0
poolpos:  dw 0
tries:    dw 0
wlen:     db 0
wtarget:  db 0
wdir:     db 0
wnd:      db 0
wk:       db 0
winfo:    db 0
aid:      db 0
haid:     db 0
hint:     db 0
fidx:     dw 0
fr:       db 0
fc:       db 0
fd:       db 0
wsdir:    db 0
fchg:     db 0
fmax:     db 0
fk:       db 0
fid:      db 0
nbidx:    dw 0
plen:     db 0
pstart:   dw 0
ptot:     db 0
hinfo:    db 0
hdir:     db 0
blocked:  db 0
steps:    db 0
lo:       db 0
acol:     db 0
pj:       db 0
pk:       db 0
pbase:    db 0
pinfo:    db 0
pcol:     db 0
tdir:     db 0
tt:       dw 0
thalf:    dw 0
gx:       dw 0
gy:       dw 0
lx:       dw 0
ly:       dw 0
hx:       dw 0
hi:       dw 0
gstate:   dw 0
sv_ods:   dw 0
sv_osi:   dw 0
blen:     dw 0
buf:      times 40 db 0
wr:       times MAXW db 0
wc:       times MAXW db 0
pr:       times MAXP db 0
pc:       times MAXP db 0
astart:   times MAXA dw 0
alen:     times MAXA db 0
owner:    times MAXN db 0
cinfo:    times MAXN db 0
pool:     times MAXN dw 0
%include "berkwidth.inc"
%include "logo.inc"
G1_FINISH
