# Validazione mirata RC2 su Ubuntu 26.04 — 30 novembre 2026

Sorgente invariato: v0.3.7-rc2, SHA256 `00d4c4110d034d26813567968490dc5c49e98274708322903688091596e34354`.

## Ambiente effettivo

- Ubuntu 26.04.1 LTS, x86-64, kernel 7.0.0-43-generic.
- APT 3.2.1 (amd64), dpkg 1.23.7, logrotate 3.22.0, Python 3.14.4.
- QEMU 10.0.13 con TCG, BIOS, 2 vCPU, 2048 MiB RAM; clone qcow2 da 24 GiB. Nessun disco dell'host passato alla VM.
- Immagine cloud ufficiale verificata prima dell'avvio: SHA256 7b90593f5532b49b7e3fe3d2743f0d1f0d822e5b07cebcd8e00c0df8069ecab9, 861563904 byte. URL e SHA256SUMS originali nelle evidenze.

## Esiti

| Verifica | Esito |
| --- | --- |
| Pytest sul sorgente completo | 264 passati (239 candidato + 25 baseline storica) |
| Bats | 11 passati; estratto rigenerato dal sorgente corrente |
| Bash -n / ShellCheck -S error | Passati |
| Menu 14 con APT/dpkg reali | 11/11 scenari passati |
| Casi nativi aggiuntivi RC2 | 7/7 passati |
| Installazione/disinstallazione reale | 14/14 passati, utente nobody e root effettivi nel guest |
| Argomenti CLI | 6/6 passati |
| Integrità del pacchetto | Passata nel guest sul pacchetto antecedente all'aggiornamento documentale |
| Controllo finale | dpkg --audit vuoto, APT sano, hash del sorgente invariato, spegnimento pulito |

I 75 nuovi test e i 118 pubblici sono sottoinsiemi dei 264; le nuove esecuzioni su VM non sono nuovi casi unitari distinti.

Gli 11 scenari menu 14 coprono refresh, anteprima, DRY-RUN, upgrade reale e hold, idempotenza, refresh parziale fallito, riparazione forzata di postinst fallito, annullamento, fallimento dell'upgrade e riparazione successiva, flusso completo fino alla versione 4.0 e navigazione reale della CLI in DRY-RUN.

I 7 casi nativi aggiuntivi coprono:

1. Database dpkg deliberatamente non valido: errore riconosciuto, riparazione bloccata prima delle modifiche, cache invalidata; ripristino del database e verifica finale.
2. APT reale fallito su un nome pacchetto di prova inesistente: risultato precedente invalidato.
3. Opzioni Radeon esatte e attive: valori 10/11 e opzioni solo commentate esclusi.
4. Guardia hardware AMD non soddisfatta nella VM: riparazione di alto livello rifiutata, fixture invariata.
5. Modifica reale del file modprobe di prova, preservazione delle altre righe, backup/rollback e confronto byte per byte.
6. Rimozione del solo token GRUB esatto dalla fixture, preservazione dei parametri simili e dei file GRUB preesistenti; rollback verificato. Nessun update-grub eseguito.
7. Avvio della CLI reale, analisi e apertura/chiusura di tutti i 12 sottomenu in DRY-RUN.

## Metodo e limiti

Gli errori postinst, repository assente, database non valido e pacchetto inesistente nei log sono guasti intenzionali: ogni caso richiede il fallimento atteso e la verifica successiva. I warning sul percorso APT `/etc/apt/-/` derivano dalla configurazione isolata del banco che esclude gli hook esterni; non sono un errore del toolkit.

Database dpkg e APT reali. APT_CONFIG limita i candidati a un repository locale con pacchetti sintetici, senza aggiornare indiscriminatamente i pacchetti Ubuntu. Le conferme delle funzioni sono automatizzate; il diniego è provato separatamente. Le fixture Radeon sono file della VM e usano i veri helper di backup, awk, scrittura atomica e rollback. Non sono una prova di riparazione su una GPU AMD fisica.

L'immagine è cloud/server, senza desktop GNOME/XFCE installato: non sono ripetuti login PAM con password, sessioni grafiche, rigenerazioni initramfs o riparazioni GRUB BIOS/UEFI/Secure Boot. L'avvio BIOS della VM prova che questo guest è partito, non una nuova campagna di riparazione del bootloader. Ubuntu 22.04 e 24.04 restano evidenze di versioni precedenti.

Il primo tentativo di collegamento è stato fermato prima di caricare/eseguire lo script: il client SSH dell'host rifiutava i permessi di un proprio include di configurazione. Il banco usa ora `ssh -F /dev/null`, e la prova finale è stata eseguita da una nuova immagine clone. Non è un errore del toolkit; log iniziali conservati e non conteggiati come test eseguiti.

Consultare summary.json, i JSON delle singole fasi, i log guest e driver.py. Immagini disco, seed e chiavi private sono esclusi dall'archivio. Gli harness di mutazione sono esclusivamente per VM sacrificabili: non avviarli sul proprio PC.
