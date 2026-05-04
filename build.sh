#!/bin/bash
rm mpdos.img
# Nomes dos arquivos
BOOT_SRC="boot.asm"
KERNEL_SRC="kernel.asm"
IMAGE="mpdos.img"
MOUNT_DIR="./temp_mnt"

echo "--- Iniciando Build MP-DOS (FAT16) ---"

# 1. Compilar o Bootloader
nasm -f bin $BOOT_SRC -o boot.bin
nasm -f bin $cli_SRC -o boot.bin
# 2. Compilar o Kernel (renomeado para KERNEL.SYS)
nasm -f bin $KERNEL_SRC -o KERNEL.SYS

# 3. Criar uma imagem de disco virgem (1.44MB padrão de disquete)
# Usamos disquete pois é o mais simples para FAT16 em modo real
dd if=/dev/zero of=$IMAGE bs=512 count=2880

# 4. Formatar a imagem como FAT16 (ou FAT12, comum em disquetes)
# O mformat faz parte do pacote 'mtools'
mformat -i $IMAGE -f 1440 ::

# 5. Instalar o seu boot.bin no setor de boot da imagem
# O dd "grava" o código por cima do setor 0 sem apagar o resto da estrutura
dd if=boot.bin of=$IMAGE conv=notrunc bs=512 count=1

# 6. Copiar o KERNEL.SYS para dentro da imagem
# O mcopy coloca o arquivo dentro do sistema de arquivos FAT
mcopy -i $IMAGE KERNEL.SYS ::/KERNEL.SYS
mcopy -i $IMAGE boot.asm ::/boot.asm
mcopy -i $IMAGE boot.bin ::/boot.bin

echo "---------------------------------"
echo "Build Concluído!"
echo "Kernel copiado como KERNEL.SYS"
echo "Para rodar: qemu-system-i386 -fda $IMAGE"
qemu-system-i386 -boot a -drive file=mpdos.img,format=raw,if=floppy -drive file=meuHD.img,format=raw,if=ide,index=0,media=disk
