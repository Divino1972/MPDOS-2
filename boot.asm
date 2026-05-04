[org 0x7c00]

jmp short start
nop

; --- Cabeçalho FAT12 (BPB) ---
bdb_oem:                    db 'MSWIN4.1'
bdb_bytes_per_sector:       dw 512
bdb_sectors_per_cluster:    db 1
bdb_reserved_sectors:       dw 1
bdb_fat_count:              db 2
bdb_dir_entries_count:      dw 224
bdb_total_sectors:          dw 2880
bdb_media_descriptor_type:  db 0xF0
bdb_sectors_per_fat:        dw 9
bdb_sectors_per_track:      dw 18
bdb_heads:                  dw 2
bdb_hidden_sectors:         dd 0
bdb_large_sector_count:     dd 0
ebr_drive_number:           db 0
                            db 0
ebr_signature:              db 0x29
ebr_volume_id:              db 0x12, 0x34, 0x56, 0x78
ebr_volume_label:           db 'MY OS      '
ebr_system_id:              db 'FAT12   '

start:
    mov ax, 0
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov [ebr_drive_number], dl

    mov si, msg_loading
    call print_string

    ; 1. Calcular LBA do Root Directory
    ; Root = reserved + (fat_count * sectors_per_fat)
    mov ax, [bdb_sectors_per_fat]
    mov bl, [bdb_fat_count]
    mul bl
    add ax, [bdb_reserved_sectors]
    push ax                 ; Salva LBA do Root

    ; 2. Calcular tamanho do Root Directory (em setores)
    ; Size = (32 * dir_entries) / bytes_per_sector
    mov ax, [bdb_dir_entries_count]
    shl ax, 5               ; AX *= 32
    div word [bdb_bytes_per_sector]
    mov cx, ax              ; CX = setores do Root

    pop ax                  ; AX = LBA do Root
    mov bx, 0x8000          ; Buffer temporário para ler o Root
    call disk_read

    ; 3. Procurar por KERNEL.BIN
    mov di, 0x8000
.search_kernel:
    mov si, kernel_sys_name
    mov cx, 11
    push di
    repe cmpsb              ; Compara string do diretório com "KERNEL  BIN"
    pop di
    je .found_kernel
    add di, 32              ; Próxima entrada do diretório
    jmp .search_kernel

.found_kernel:
    ; Pegar o cluster inicial (offset 26 na entrada do dir)
    mov ax, [di + 26]
    mov [kernel_cluster], ax

    ; 4. Carregar a FAT na memória (0x8000) para rastrear clusters
    mov ax, [bdb_reserved_sectors]
    mov bx, 0x8000
    mov cx, [bdb_sectors_per_fat]
    call disk_read

    ; 5. Ler o Kernel (para 0x1000)
    mov bx, 0x1000
    mov es, bx
    mov bx, 0               ; ES:BX = 0x1000:0000

.load_kernel_loop:
    mov ax, [kernel_cluster]
    ; Converter cluster para LBA: LBA = cluster + root_dir_start + root_dir_size - 2
    add ax, 31              ; Simplificação para disquete 1.44MB padrão
    
    mov cx, 1
    call disk_read_es
    
    ; Próximo cluster na FAT
    mov ax, [kernel_cluster]
    ; Cálculo de entrada FAT12 (1.5 bytes por entrada)
    mov cx, 3
    mul cx
    shr ax, 1
    mov si, 0x8000
    add si, ax
    mov ax, [ds:si]

    test word [kernel_cluster], 1
    jnz .odd_cluster
.even_cluster:
    and ax, 0x0FFF
    jmp .next_cluster_check
.odd_cluster:
    shr ax, 4
.next_cluster_check:
    mov [kernel_cluster], ax
    cmp ax, 0x0FF8
    jae .kernel_loaded
    add bx, [bdb_bytes_per_sector]
    jmp .load_kernel_loop

.kernel_loaded:
    mov si, msg_success
    call print_string
    
    ; Pular para o Kernel
    push 0x1000
    push 0x0000
    retf

; --- Funções de Disco ---

disk_read:
    push ax
    push bx
    push cx
    push dx
    push di

    ; LBA para CHS simplificado (apenas para disquete 1.44MB)
    push ax
    mov dx, 0
    div word [bdb_sectors_per_track]
    inc dl                  ; Sector
    mov cl, dl
    mov dx, 0
    div word [bdb_heads]
    mov dh, dl              ; Head
    mov ch, al              ; Cylinder
    pop ax

    mov dl, [ebr_drive_number]
    mov ah, 0x02
    mov al, 1               ; Ler 1 setor por vez
    int 0x13
    jc disk_error
    
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

disk_read_es:               ; Versão que respeita ES:BX
    push ax
    call disk_read
    pop ax
    ret

disk_error:
    mov si, msg_error
    call print_string
    jmp $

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

; --- Dados ---
kernel_sys_name: db 'KERNEL  SYS'
kernel_cluster:  dw 0
msg_loading:     db 'Buscando o KERNEL.', 0x0D, 0x0A, 0
msg_success:     db 'Iniciando o SISTEMA.', 0x0D, 0x0A, 0
msg_error:       db 'Erro de Disco!', 0x0D, 0x0A, 0

times 510-($-$$) db 0
dw 0xAA55