# LeonidaLoader (GTA VI menu) — decompilation

Reconstructed sources for `../LeonidaLoader.elf`. Same workflow as `gta6_Americas PS5 Menu 2026-11-27/decompiled`.

| Input | Output |
|---|---|
| `LeonidaLoader.elf`: ps5-payload-sdk payload, unstripped, Homebrew clang/LLD 22.1.8 | `LeonidaLoader/`: `source/main.c`, `menu_blob.S`, Makefile |
| Menu image embedded in the loader's `.rodata` (`menu_elf_start`..`menu_elf_end`, 0xd39e8 bytes). Freestanding x86-64 ET_DYN, unstripped C, clang 22.1.8 | `LeonidaMenu/`: C sources, generated tables, Makefile, per-module notes |

## Layout

```
raw/        LeonidaLoader.elf, LeonidaMenu.elf (the embedded image, extracted), Ghidra pseudo-C of both,
            llvm-objdump of the menu and of the loader's app code
tools/      gen_tables.py (all 91 const tables from the ELF, --verify), compare_consts.py (per-function immediate
            diff, original vs rebuild), gamedis.py (+ game/: eboot native-handler index), Ghidra scripts
LeonidaMenu/src/        menu source. Shared headers: types.h, globals.h, natives.h (direct native-handler calls),
                        offsets.h (every game address, one name each), tables.h + tables/*.c (generated)
LeonidaMenu/notes/      per-module notes (what each function does, game functions identified, uncertainties);
                        verify_*.md, gaps_*.md, gaps2_*.md = fidelity passes
LeonidaLoader/source/   loader
```

## How it works

1. **Loader** (`LeonidaLoader/source/main.c`). It needs **ps5debug(-NG) on 127.0.0.1:744** and does not use ptrace.
   - Finds the `eboot.bin` pid via sysctl. If the control page already holds `BBSMENL2`, it stops with "menu already loaded".
   - Resolves sceKernelUsleep, sceKernelGettimeofday and sceKernelConvertUtcToLocaltime in the game.
   - Allocates the menu image, a 16 KiB trampoline page, a 64 KiB "ext" scratch area, and a 16 KiB **control page hinted at 0x9200000000**.
   - Copies the PT_LOADs and applies the RELATIVE relocs.
   - Writes the 0x220-byte control block (`ControlBlock` in types.h), with `[0x9200000800]` = ext. Then patches 5 menu globals.
   - Hooks:
     - Game fn-ptr slot `0xa7ea780` (pad callback) → `pad_hook`.
     - Slot `0xa6caff0` (OnAcquire, original `0x1b53b30`) → `acq_hook`, which runs `gfx_tick`.
     - The `call 0x401050` (native lock) in the **PLAYER_PED_ID handler** → trampoline → `script_hook`. This runs once per PLAYER_PED_ID on the script thread.
   - Log: `/data/leonida_loader.log`. Its last line is "menu installed: L3 + Square".
   - `find_hud` picks the UI object whose descriptor contains ",824569,".
2. **Menu.**
   - `pad_hook`: L3+Square open/close, navigation, and the page stack. It queues requests (`g_*Req`).
   - `script_hook`: executes requests on the game thread.
     - Teleport state machine (places, secrets, waypoint, objective, seat warp).
     - Player model change, outfits, wardrobe items, body shape/build sliders.
     - Vehicle spawn, paint, and customisation.
     - World: time/sync/freeze, weather, wind/clouds, water, flood, post-FX.
     - NPC ESP: lines, boxes, skeleton, head.
     - Notifications and sounds.
   - `gfx_tick`: drives the game's own Scaleform-style UI objects (`GAME_UI_*` in offsets.h) for header, rows, icons, previews and footer animations.
   - Game functionality is reached by calling native handlers directly with a hand-built `NativeCtx` (natives.h) or by calling internal eboot functions.
   - Everything targets **PPSA38500 01.002.001** (eboot at 0x400000, no ASLR).
   - The main menu has these pages: Debug, Teleport, Player Model, Vehicle, World, Misc.

## Building

```sh
brew install llvm@22 lld@22            # = the original's toolchain (.comment: Homebrew clang/LLD 22.1.8)

make -C LeonidaMenu                    # or LeonidaMenu/check.sh: full build + undefined-symbol/reloc report
python3 tools/gen_tables.py --verify   # 91 tables, byte + relocation-target identical to the original

# loader: SDK wrappers need an llvm-config whose --bindir has clang and ld.lld (llvm@22 + lld@22 symlinked in one dir)
make -C LeonidaLoader PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk LLVM_CONFIG=/path/to/llvm-config \
     MENU_ELF=../LeonidaMenu/LeonidaMenu.elf   # default MENU_ELF = raw/LeonidaMenu.elf (the original image)
```

The menu build uses these settings to reproduce the original's single-translation-unit codegen:
- Full LTO.
- The same `-O2 -mavx2 -mfma -mbmi -mbmi2`.
- `-momit-leaf-frame-pointer`.
- A version script exporting only memset/memcpy.
- `-u` for loader-only entry points and write-only globals.

Some functions need explicit `noinline`/`always_inline`, matching what the original kept out of line or inlined. The loader's `MENU_SYM_*` offsets are generated from the embedded menu's symtab, so a rebuilt menu works without editing the loader.

## Fidelity

| Check | Result |
|---|---|
| Rebuilt menu | ET_DYN, entry `menu_entry`, exports memset/memcpy only, 2615 relocations (all `R_X86_64_RELATIVE`), 0 undefined, 0 warnings |
| Function set | Same 70 functions as the original |
| Code size | 125382 B total vs 126881 B (−1.2 %); 37 functions within 3 %; the largest ones are close: `teleport_tick` +3.3 % (memcpy forced inline: the original has no memset/memcpy calls, nor does the rebuild), `script_hook` +0.3 %, `gfx_tick` −4.2 %, `pad_hook` −7.8 % |
| Const tables | Byte-identical (91 tables) |
| `compare_consts.py` | 91 missing / 68 extra immediates out of ~1.4k. Each residual is explained in notes as an equal value in another form: division magic, range-check encoding, tail merging, folded base+offset, SLP stores |
| Review | Every function walked block by block against the disassembly (`notes/verify_*.md`, `gaps*_*.md`); real bugs found that way were fixed |

The remaining size differences are documented per function in the gap notes. Most are register allocation, tail merging, or LTO CSE of read-only module functions; the original's single TU can't do that last one.

Loader: `main` and the ps5debug helpers are checked against the disassembly. The loader builds (980 KB vs 979 KB).

Game structure layouts and native semantics are inferred statically. **Nothing here has been run on a console.**

`tools/gamedis.py` expects the 01.002.001 eboot converted to ELF at `/tmp/leo/eboot.bin` (or pass `--eboot`), and capstone.
