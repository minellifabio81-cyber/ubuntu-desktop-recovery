# Test v0.3.7-rc2 — 30 novembre 2026

Sorgente SHA256: `00d4c4110d034d26813567968490dc5c49e98274708322903688091596e34354`.

## Risultati di questo giro

| Verifica | Esito | Metodo |
| --- | --- | --- |
| Suite complessiva pytest | 264 passati | 239 sul candidato, 25 su baseline storica; stubs e file temporanei |
| Bats | 11 passati | Estratto rigenerato dal sorgente corrente, non dalla vecchia copia |
| Nuovi casi della revisione | 75 passati | Sottoinsieme dei 264; 25 falliscono sulla RC1, 50 già passavano |
| Test pubblici `tests/` | 118 casi | Sottoinsieme dei 264, non aggiuntivi |
| APT/dpkg reali in isolamento | 11 scenari passati | Debian 13, APT 3.0.3, database privato e repository locale sintetico |
| Installazione/disinstallazione | 14 passati | Prefissi temporanei; rifiuto root verificato in user namespace |
| CLI argomenti/help | 6 passati | Avvio reale, senza riparazioni |
| Gate sistema non Ubuntu | Passato | CLI reale su Debian, EUID 0 nel namespace; nessun log/backup del toolkit creato |
| Bash `-n`, ShellCheck `-S error` | Passati | Analisi statica del sorgente |

Le ripetizioni durante lo sviluppo non sono conteggiate come casi distinti. La prima esecuzione della suite era 188/189: mancava l'eseguibile logrotate nel banco ripristinato. Ripristinati logrotate 3.22.0 e libpopt in directory private, la suite RC1 di riferimento è passata 189/189. Non è stato corretto il prodotto per risolvere quell'errore del banco. I warning ShellCheck SC2034 sulle variabili inutilizzate sono registrati come manutenzione, non nascosti come esito funzionale positivo di `-S warning`.

## Nuove regressioni

I 75 casi comprendono codici di uscita/output di dpkg, errore prima e dopo riparazione, invalidazione del successo memorizzato, modalità DRY-RUN, token Radeon simili e ripetuti, opzioni modprobe esatte e commentate, diagnosi generale e spazio ignoto, controllo errore misurazione backup, più 36 combinazioni B/M/0 per i 12 sottomenu. Non sono una misura di copertura totale di tutti i rami.

## Scenari con APT/dpkg reali

1. Refresh rigoroso.
2. Anteprima senza modifiche.
3. DRY-RUN senza upgrade.
4. Upgrade 1.0 → 2.0 e rispetto dell'hold.
5. Secondo upgrade idempotente.
6. Repository aggiuntivo assente: refresh fallisce e blocca il flusso.
7. Riparazione forzata di postinst fallito dopo un successo memorizzato.
8. Diniego della conferma: versione preservata.
9. Upgrade a 3.0 con postinst fallito, errore riconosciuto e riparazione successiva.
10. Flusso completo fino a 4.0, hold e dipendenze verificati.
11. Database status dpkg volutamente non leggibile dal parser: diagnosi fallisce, riparazione forzata si arresta senza mutazioni e invalida il risultato precedente; database ripristinato e salute finale verificata.

Banco bubblewrap con user/mount/PID namespace, root tmpfs, eseguibili/librerie in sola lettura, `/var`, `/root`, `/etc` e dati dei pacchetti privati. APT e dpkg reali; repository esclusivamente locale. Conferme automatizzate e remount escluso tramite stub perché il banco usa mount privati. Questo non prova recovery/remount reale né supporto Debian.

## Prove non rieseguite

Dopo il primo giro su Debian, è stata rieseguita una VM Ubuntu 26.04.1 sulla RC2: vedere VALIDAZIONE-UBUNTU26-RC2.md. Ubuntu 22.04/24.04, sessioni grafiche, login PAM interattivo, rigenerazioni initramfs e riparazioni GRUB/UEFI/Secure Boot non sono stati rieseguiti sulla RC2. Le campagne delle versioni precedenti sono riportate solo come storia, con versione e hash propri. La RC2 ha prove native mirate su Ubuntu 26.04.1; non è interamente validata su tutte e tre le Ubuntu.

## Riproduzione

Pacchetto pubblico: `python3 -m pytest -q tests/` (richiede pytest) e `bash scripts/check-package.sh`. I test pubblici estraggono funzioni dal sorgente, usano stubs e directory temporanee e non avviano il toolkit come root.

Archivio di revisione: `prepare-suite.py` ripristina il supporto incluso; `run-tests.py`, `check-installers.py` e `check-cli.py` producono i log locali. `run-sandbox.py` richiede bubblewrap/user namespace e riproduce soltanto il banco isolato; non eseguirne il contenuto `/root/run.sh` direttamente sul proprio PC. I percorsi di banco sono espliciti e adattabili; registrare gli adattamenti. Non avviare i vecchi harness nativi sull'host.

## Completamento VM Ubuntu 26.04.1

Kernel 7.0.0-43-generic, APT 3.2.1 (amd64): 264 pytest e 11 Bats passati nel guest, 11 scenari menu 14 più 7 nativi aggiuntivi, 14 verifiche installer e 6 CLI. Sorgente invariato. Dettagli, metodo e limiti in [VALIDAZIONE-UBUNTU26-RC2.md](VALIDAZIONE-UBUNTU26-RC2.md).
