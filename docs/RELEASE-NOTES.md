# Ubuntu Desktop Recovery Toolkit v0.3.8-rc6

Prerelease del toolkit Bash di diagnosi e ripristino per Ubuntu. Per il primo avvio, verifica `SHA256SUMS` ed esegui il file con `--dry-run`. Prima di applicare riparazioni reali, conserva una copia separata dei dati importanti.

- Il nuovo esito `PARTIAL` indica un intervento annullato o interrotto dopo modifiche reali. Il piano consigliato interrompe gli interventi successivi, registra il passaggio interrotto e determina un codice di uscita non nullo.
- Gli annullamenti prima di modifiche nello stesso intervento restano `CANCELLED`. Le simulazioni non contano come modifiche reali.
- I guasti tecnici restano `FAILED`. Il riepilogo distingue i fallimenti dopo modifiche registrate da quelli con possibili modifiche da verificare.
- La riparazione APT evita i comandi di configurazione quando i controlli risultano già coerenti. I rifiuti dopo un aggiornamento reale degli indici sono classificati secondo le modifiche dell'intervento corrente.

Vedi [TESTING.md](TESTING.md) per la copertura di questa build e le verifiche delle prerelease precedenti.
