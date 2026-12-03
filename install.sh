#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo "Eseguire come utente normale, senza sudo." >&2; exit 1; }
prefix="${HOME:?Home non disponibile}/.local"
if (( $# )); then
 [[ $# == 2 && $1 == --prefix && -n $2 ]] || { echo "Uso: bash install.sh [--prefix DIRECTORY]" >&2; exit 2; }
 prefix=$2
fi
[[ $prefix == /* ]] || { echo "Il prefisso deve essere un percorso assoluto." >&2; exit 2; }
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_file="$base/ubuntu-desktop-recovery-v0.3.8-rc5.sh"
expected=dbc30e4f796317598ffba5f1f484cad8f2a8c158817aa9cd67d4fa06846acd7a
[[ -f "$source_file" && ! -L "$source_file" ]] || { echo "Sorgente regolare richiesta." >&2; exit 1; }
actual=$(sha256sum -- "$source_file"); actual=${actual%% *}
[[ $actual == "$expected" ]] || { echo "Hash sorgente non valido: installazione annullata." >&2; exit 1; }
target="$prefix/bin/ubuntu-recovery"
[[ ! -L "$target" ]] || { echo "Destinazione symlink: nessuna sovrascrittura." >&2; exit 1; }
if [[ -e "$target" ]]; then
 [[ -f "$target" ]] && cmp -s -- "$source_file" "$target" || { echo "Esiste già una copia differente: conservarla prima di procedere." >&2; exit 1; }
 if [[ ! -x "$target" ]]; then chmod u+x -- "$target"; fi
 echo "Questa versione è già installata."
else
 mkdir -p -- "$prefix/bin"
 stage=$(mktemp "$prefix/bin/.ubuntu-recovery.XXXXXX")
 trap 'rm -f -- "$stage"' EXIT
 install -m 0755 -- "$source_file" "$stage"
 mv -n -T -- "$stage" "$target"
 cmp -s -- "$source_file" "$target" || { echo "Copia finale differente: installazione non confermata." >&2; exit 1; }
 echo "Installato: $target"
fi
printf 'Primo avvio: "%s" --dry-run --user "%s"
' "$target" "$(id -un)"
