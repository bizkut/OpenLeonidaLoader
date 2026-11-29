#!/bin/sh
# Emits MENU_SYM_<name> offsets for the menu symbols the loader patches/hooks.
# The original loader has these as constants (0xcc130, 0x10170, ...) - they are the menu ELF's symbol values.
set -e
NM=${NM:-llvm-nm}
echo "/* generated from $1 by gen_menu_syms.sh */"
echo "#pragma once"
for s in g_orig g_args g_fnGettimeofday g_fnUtcToLocal g_acq_orig pad_hook acq_hook script_hook; do
	v=$($NM "$1" | awk -v s="$s" '$3 == s { print $1 }')
	[ -n "$v" ] || { echo "missing symbol $s in $1" >&2; exit 1; }
	echo "#define MENU_SYM_$s 0x${v}ul"
done
