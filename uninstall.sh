#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo "Eseguire come utente normale, senza sudo." >&2; exit 1; }
prefix="${HOME:?Home non disponibile}/.local"
if (( $# )); then
 [[ $# == 2 && $1 == --prefix && -n $2 ]] || { echo "Uso: bash uninstall.sh [--prefix DIRECTORY]" >&2; exit 2; }
 prefix=$2
fi
[[ $prefix == /* ]] || { echo "Il prefisso deve essere un percorso assoluto." >&2; exit 2; }
target="$prefix/bin/ubuntu-recovery"
[[ ! -L "$target" ]] || { echo "Destinazione symlink: rimozione annullata." >&2; exit 1; }
if [[ ! -e "$target" ]]; then echo "Nessuna copia installata in questa home."; exit 0; fi
[[ -f "$target" ]] || { echo "Destinazione non regolare: rimozione annullata." >&2; exit 1; }
expected=dbc30e4f796317598ffba5f1f484cad8f2a8c158817aa9cd67d4fa06846acd7a
actual=$(sha256sum -- "$target"); actual=${actual%% *}
[[ $actual == "$expected" ]] || { echo "La copia è diversa dalla v0.3.8-rc5: rimozione annullata." >&2; exit 1; }
rm -- "$target"
echo "Copia locale rimossa. Log e backup conservati."
