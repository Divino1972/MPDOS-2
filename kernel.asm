[org 0x0000]

; --- Definições de Layout e Constantes ---
%define SHELL_ROW_START 5
%define SHELL_COL_START 10
%define SHELL_ROW_END   22 ; Ajustado para não bater na borda inferior

start:
    mov [boot_drive], dl
    mov ax, cs
    mov ds, ax
    mov es, ax

    ; Configura Modo de Vídeo 03h (80x25 Colorido)
    mov ax, 0x03
    int 0x10


    mov ah, 0x06    ; Scroll up window
    mov al, 0       ; Limpar a tela toda
    mov bh, 0x8F    ; Fundo Azul (1), Texto Branco (F)
    mov cx, 0x0000 ; Canto superior esquerdo
    mov dx, 0x1879  ; Canto inferior direito (80x25)
    int 0x10

    ; Pintar a tela de azul (Opcional)
    mov ah, 0x06    ; Scroll up window
    mov al, 0       ; Limpar a tela toda
    mov bh, 0x0F    ; Fundo Azul (1), Texto Branco (F)
    mov cx, 0x0409  ; Canto superior esquerdo
    mov dx, 0x1845  ; Canto inferior direito (80x25)
    int 0x10



    call draw_layout
    mov byte [cursor_y], SHELL_ROW_START

; --- Loop Principal ---
shell_loop:
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor

    mov si, prompt_symbol
    call print_string

    mov di, cmd_buffer
    call get_input

    call process_command

    inc byte [cursor_y]

    ; Rolagem automática simples
    cmp byte [cursor_y], SHELL_ROW_END
    jl .no_reset
    call clear_internal_area
    mov byte [cursor_y], SHELL_ROW_START
.no_reset:
    jmp shell_loop

; --- Processamento de Comandos ---
process_command:
    mov si, cmd_buffer
    
    mov di, cmd_cls
    call strcmp
    jc .run_cls

    mov di, cmd_dir
    call strcmp
    jc .run_dir

    mov di, cmd_time
    call strcmp
    jc .run_time

    mov di, cmd_ver
    call strcmp
    jc .run_ver

    mov di, cmd_info
    call strcmp
    jc .run_info

    mov di, cmd_disk
    call strcmp
    jc .run_diskinfo

    mov di, cmd_ajuda
    call strcmp
    jc .run_ajuda

    mov di, cmd_cli_exec
    call strcmp
    jc .run_external_cli

    ret

.run_cls:
    call clear_internal_area
    mov byte [cursor_y], SHELL_ROW_START - 1
    ret

.run_dir:
    call list_directory
    ret

.run_time:
    call get_time
    ret

.run_ver:
    call show_version
    ret

.run_info:
    call show_info
    ret

.run_diskinfo:
    call check_hd
    ret

.run_ajuda:
    call show_help
    ret

.run_external_cli:
    pusha
    ; Ler o setor do disco (ajuste o setor CL conforme onde você gravou o binário)
    mov ax, 0x0201      ; AH=02 (Ler), AL=01 (1 setor)
    mov ch, 0           ; Trilha 0
    mov cl, 5           ; <--- SETOR ONDE O CLI.BIN ESTA (ex: setor 5)
    mov dh, 1           ; Cabeça 1 (ajuste para seu emulador)
    mov dl, [boot_drive]
    mov bx, 0x2000      ; Onde o código será carregado na RAM
    int 0x13
    jc .error

    call 0x2000         ; Pula para o endereço e executa o programa
    popa
    ret

.error:
    inc byte [cursor_y]
    mov si, msg_load_err
    call print_string
    popa
    ret

; --- Comando DIR (Estilo MS-DOS) ---
list_directory:
    pusha
    mov word [file_count], 0
    mov dword [total_size], 0

    ; Lê o Root Directory (Setor 19 em disquetes FAT12)
    mov ax, 0x020E          ; Lê 14 setores (tamanho padrão do Root Directory)
    mov ch, 0               ; Trilha 0
    mov cl, 2               ; Setor 2 (ajuste para o setor do diretório do seu disco)
    mov dh, 1               ; Cabeça 1
    mov dl, [boot_drive]
    mov bx, disk_buffer
    int 0x13
    jc .error

    mov si, disk_buffer
    mov cx, 224             ; Máximo de entradas no Root Dir
.next_entry:
    mov al, [si]
    test al, al             ; Fim das entradas?
    jz .show_footer
    cmp al, 0xE5            ; Arquivo deletado?
    je .skip
    
    mov al, [si + 11]       ; Atributos
    test al, 0x08           ; É Volume Label?
    jnz .skip
    
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    
    call print_real_dos_entry ; Função de impressão formatada
    
    inc word [file_count]
    mov eax, [si + 28]      ; Tamanho do arquivo
    add [total_size], eax

    cmp byte [cursor_y], SHELL_ROW_END - 1
    jge .done               ; Para se encher a tela

.skip:
    add si, 32              
    loop .next_entry

.show_footer:
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    
    mov ax, [file_count]
    call print_int_32
    mov si, msg_files_label
    call print_string
    
    mov eax, [total_size]
    call print_int_32
    mov si, msg_bytes_label
    call print_string
.done:
    popa
    ret
.error:
    inc byte [cursor_y]
    mov si, msg_read_err
    call print_string
    popa
    ret

print_real_dos_entry:
    push si                 ; Salva o endereço de SI (início da entrada de 32 bytes) na pilha
    
    ; 1. Nome (8 chars)
    mov cx, 8
.p_name:
    lodsb
    call print_char
    loop .p_name

    ; 2. Espaço e Extensão (3 chars)
    mov al, ' '
    call print_char
    mov cx, 3
.p_ext:
    lodsb
    call print_char
    loop .p_ext

    ; 3. Espaçador
    mov si, msg_spacer
    call print_string
    
    ; --- AQUI ESTAVA O ERRO ---
    pop si                  ; Recupera o SI original que salvamos lá no topo
    push si                 ; Salva de novo só para manter a simetria do código se necessário
    
    mov eax, [si + 28]      ; No FAT12, o tamanho do arquivo (4 bytes) começa no offset 28
    call print_int_32
    
    mov si, msg_bytes_unit
    call print_string
    
    pop si                  ; Limpa a pilha
    ret
; --- Funções de Sistema e Utilitários ---

show_version:
    pusha
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    mov si, msg_version_info
    call print_string
    popa
    ret

show_info:
    pusha
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    mov si, msg_info_mem
    call print_string
    int 0x12            
    call print_int_32
    mov si, msg_kb
    call print_string
    popa
    ret

check_hd:
    pusha
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    mov ah, 0x08
    mov dl, [boot_drive]
    int 0x13
    jc .err
    mov si, msg_disk_ok
    call print_string
    popa
    ret
.err:
    mov si, msg_no_disk
    call print_string
    popa
    ret

get_time:
    pusha
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    mov ah, 0x02
    int 0x1A
    mov si, msg_current_time
    call print_string
    mov al, ch
    call print_bcd
    mov al, ':'
    call print_char
    mov al, cl
    call print_bcd
    popa
    ret

print_bcd:
    push ax
    shr al, 4
    add al, '0'
    call print_char
    pop ax
    and al, 0x0F
    add al, '0'
    call print_char
    ret

show_help:
    pusha
    inc byte [cursor_y]
    mov dh, [cursor_y]
    mov dl, SHELL_COL_START
    call set_cursor
    mov si, msg_help_list
    call print_string
    popa
    ret

print_int_32:
    pushad
    mov ecx, 0
    mov ebx, 10
.l1:
    mov edx, 0
    div ebx
    add dl, '0'
    push edx
    inc ecx
    test eax, eax
    jnz .l1
.l2:
    pop eax
    call print_char
    loop .l2
    popad
    ret

print_char:
    mov ah, 0x0E
    int 0x10
    ret

print_string:
    mov ah, 0x0E
.loop:
    lodsb
    test al, al
    jz .done
    int 0x10
    jmp .loop
.done:
    ret

set_cursor:
    push ax
    push bx
    mov ah, 0x02
    mov bh, 0
    int 0x10
    pop bx
    pop ax
    ret

get_input:
    xor cx, cx
.loop:
    mov ah, 0x00
    int 0x16
    cmp al, 0x0D ; Enter
    je .done
    cmp al, 0x08 ; Backspace
    je .backspace
    cmp cx, 30   ; Limite buffer
    je .loop
    
    ; Ecoar na tela
    mov ah, 0x0E
    int 0x10
    stosb
    inc cx
    jmp .loop
.backspace:
    cmp cx, 0
    je .loop
    dec di
    dec cx
    mov ah, 0x0E
    mov al, 0x08
    int 0x10
    mov al, ' '
    int 0x10
    mov al, 0x08
    int 0x10
    jmp .loop
.done:
    mov al, 0
    stosb
    ret

strcmp:
    push si
    push di
.loop:
    mov al, [si]
    mov bl, [di]
    cmp al, bl
    jne .not_equal
    test al, al
    jz .equal
    inc si
    inc di
    jmp .loop
.not_equal:
    pop di
    pop si
    clc
    ret
.equal:
    pop di
    pop si
    stc
    ret

draw_layout:
    mov cx, 0       
.loop:
    mov dh, cl
    mov dl, 0
    call set_cursor
    call select_piece
    call print_string
    mov dh, cl
    mov dl, 71
    call set_cursor
    call select_piece
    call print_string
    inc cl
    cmp cl, 25
    jne .loop
    mov dh, 0
    mov dl, 0
    call set_cursor
    mov si, msg_welcome
    call print_string
    ret

select_piece:
    cmp cl, 0
    je .top
    cmp cl, 4
    je .top
    cmp cl, 24
    je .bottom
    mov si, menu_meio
    ret
.top:
    mov si, menu_topo
    ret
.bottom:
    mov si, menu_baixo
    ret

clear_internal_area:
    pusha
    mov ah, 0x06          ; Scroll up window
    mov al, 0             ; 0 = Limpar janela
    mov bh, 0x0F          ; Fundo Preto (0), Texto Branco (F)
    
    ; Canto superior esquerdo da área interna
    mov ch, SHELL_ROW_START
    mov cl, SHELL_COL_START
    
    ; Canto inferior direito da área interna
    mov dh, SHELL_ROW_END
    mov dl, 69            ; <--- LIMITADO em 70 para não apagar a borda (col 71)
    
    int 0x10
    popa
    ret

; --- Seção de Dados ---
section .data
    boot_drive      db 0
    cursor_y        db 0
    cmd_buffer      times 40 db 0
    prompt_symbol   db "MPDOS>", 0
    
    cmd_cls         db "cls", 0
    cmd_dir         db "dir", 0
    cmd_time        db "time", 0
    cmd_ver         db "ver", 0
    cmd_info        db "info", 0
    cmd_disk        db "disk", 0
    cmd_ajuda       db "ajuda", 0
    cmd_cli_exec db "cli", 0

    msg_load_err db "Erro ao carregar CLI.BIN", 0
    msg_help_list    db "Comandos: CLS, DIR, TIME, VER, INFO, DISK, AJUDA", 0
    msg_version_info db "Sistema MP-DOS v1.0.0 by Divino G. Mateus - 2026", 0
    msg_info_mem     db "Memoria Base: ", 0
    msg_kb           db " KB", 0
    msg_current_time db "A hora atual e: ", 0
    msg_disk_ok      db "Disco HD pronto.", 0
    msg_no_disk      db "Erro  de disco.", 0
    msg_read_err     db "Erro ao ler FAT12.", 0
    msg_spacer       db "  ", 0
    msg_bytes_unit   db " bytes ", 0
    msg_files_label  db " Arquivo(s)  ", 0
    msg_bytes_label  db "   bytes totais livres", 0

    clear_line_str   db "                                                              ", 0

    file_count       dw 0
    total_size       dd 0
    disk_buffer      equ 0x8000

; --- Dados e Mensagens ---=======================================

msg_welcome:
    db 201,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,187, 13, 10
    db 186,"                    Ola! Seja bem vindo ao nosso sistema ...                ",  13, 10 
    db 186,"                  MP-DOS carregado e rodando em modo real!                  ",  13, 10
    db 200,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,205,188, 13, 10


menu_topo:  db 201,205,205,205,205,205,205,187, 0
menu_meio:  db 186,"      ", 186, 0
menu_baixo: db 200,205,205,205,205,205,205,188, 0




; Area de incluzão de arquivos


