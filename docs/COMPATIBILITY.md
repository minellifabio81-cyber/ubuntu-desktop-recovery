# Compatibilità

Il toolkit è destinato a Ubuntu e verifica `ID=ubuntu` all'avvio. Gli esiti operativi, APT e il rollback della home della RC6 sono stati verificati su Ubuntu 22.04.5, 24.04.5 e 26.04.1 LTS, tutte x86-64 in VM BIOS. La matrice con le prove effettuate per ogni build è in [TESTING.md](TESTING.md).

Le riparazioni GRUB guidate sono state provate su RC4 in VM Ubuntu 26.04.1 x86-64. La prova grafica nativa della campagna riguarda LightDM con XFCE su X11. Le combinazioni desktop, firmware e hardware ulteriori restano fuori da quella prova nativa.

Per ripristinare file della home, seleziona l'utente a cui appartiene il backup. Il ripristino usa i suoi privilegi e verifica che contenuti e attributi della copia preparata corrispondano al backup. Se il percorso passa attraverso un symlink o gli attributi non possono essere riprodotti con tali privilegi, interrompe il ripristino. Il rollback dei file della home presenti nel backup richiede `tar`.
