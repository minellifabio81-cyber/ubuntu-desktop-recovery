# Ubuntu Desktop Recovery Toolkit v0.3.8-rc5

Prerelease del toolkit Bash di diagnosi e ripristino per Ubuntu. Per il primo avvio, verifica `SHA256SUMS` ed esegui il file con `--dry-run`.

- L'esportazione di report e fotografie di avvio usa i privilegi dell'utente desktop per creare e pubblicare i file nella home.
- Il rollback riconosce le home personalizzate dell'utente selezionato e blocca i genitori risolti tramite symlink. Verifica la copia preparata prima di ripristinare.
- La lettura e la scrittura di `.dmrc` e la pulizia della cache sessioni usano i privilegi dell'utente. Il ripristino usa una sostituzione che rifiuta l'inserimento accidentale in un'altra directory.
- L'installer verifica il checksum della sorgente e il disinstallatore accetta solo un file regolare con il checksum di questa build.
- Restano inclusi gli esiti `SUCCESS`, `CANCELLED` e `FAILED`, la verifica dei PARTUUID EFI duplicati e il backup verificato della RC4.

Vedi [TESTING.md](TESTING.md) per copertura e attribuzione delle prove alle singole build.
