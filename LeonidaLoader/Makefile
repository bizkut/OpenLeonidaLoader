ifndef PS5_PAYLOAD_SDK
$(error PS5_PAYLOAD_SDK is undefined)
endif
include $(PS5_PAYLOAD_SDK)/toolchain/prospero.mk
# The SDK wrappers need an llvm-config whose --bindir holds clang AND ld.lld
# (on macOS: llvm@22 + lld@22 symlinked into one dir; pass LLVM_CONFIG=<that dir>/llvm-config).

# Menu image to embed: the original by default, or ../LeonidaMenu/LeonidaMenu.elf after building it.
MENU_ELF ?= ../raw/LeonidaMenu.elf

CFLAGS := -std=gnu17 -O2 -Wall -Ibuild

all: LeonidaLoader.elf

build/menu_syms.h: $(MENU_ELF) gen_menu_syms.sh
	@mkdir -p build
	NM=$(NM) ./gen_menu_syms.sh $(MENU_ELF) > $@

LeonidaLoader.elf: source/main.c source/menu_blob.S build/menu_syms.h $(MENU_ELF)
	$(CC) $(CFLAGS) -DMENU_ELF='"$(abspath $(MENU_ELF))"' -o $@ source/main.c source/menu_blob.S -lkernel_sys

clean:
	rm -rf build LeonidaLoader.elf

.PHONY: all clean
