# Contribuire

Aprire una segnalazione riproducibile indicando distribuzione/versione, kernel, modalità firmware, desktop/display manager, versione toolkit, scelta di menu e comportamento osservato. Allegare solo estratti di log controllati e anonimizzati.

Le proposte di modifica devono indicare problema, comportamento atteso e verifica eseguita. Eseguire prima i controlli statici del pacchetto con `bash scripts/check-package.sh`. Provare le riparazioni soltanto in VM sacrificabili con snapshot e dischi di prova chiaramente identificati. Non provocare guasti PAM, fstab, driver o boot su un PC usato quotidianamente per riprodurre un bug.

Una modifica del sorgente invalida l'associazione con l'hash della build già validata: aggiornare versione, test, documentazione e checksum prima di una nuova release. I controlli del pacchetto non sostituiscono i test funzionali di laboratorio.
