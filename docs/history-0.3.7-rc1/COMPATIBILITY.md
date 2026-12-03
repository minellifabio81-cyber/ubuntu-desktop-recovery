# Compatibilità della RC

Il gate richiede ID=ubuntu. La RC aggiunge solo menu 14 e funzioni dedicate; gli altri motori di riparazione restano invariati rispetto alla 0.3.6.

Nuovo modulo: 11 scenari nativi per ciascuna Ubuntu 22.04.5, 24.04.5 e 26.04.1 x86-64, QEMU e repository locale sintetico; risultati in TESTING.md. La validazione completa della 0.3.6 resta storica: i motori preesistenti sono invariati e hanno regressioni locali ripetute, ma non una nuova campagna nativa completa sulla RC.

Restano i limiti relativi a hardware fisico, kernel/layout non provati, LVM/RAID/cifratura e firmware. Il rollback GRUB dei file non ripristina settori MBR/core.img; i percorsi simbolici protetti sono rifiutati. Il rollback del toolkit non ripristina versioni di pacchetti, database dpkg o script dei pacchetti eseguiti da APT.
