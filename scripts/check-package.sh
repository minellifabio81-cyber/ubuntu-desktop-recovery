#!/usr/bin/env bash
set -euo pipefail
base=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd -- "$base"
sha256sum -c SHA256SUMS
bash -n ubuntu-desktop-recovery-v0.3.8-rc6.sh
bash -n install.sh
bash -n uninstall.sh
bash -n scripts/check-package.sh
bash ubuntu-desktop-recovery-v0.3.8-rc6.sh --help >/dev/null
echo "Integrità, sintassi e --help verificati. Nessuna riparazione eseguita."
