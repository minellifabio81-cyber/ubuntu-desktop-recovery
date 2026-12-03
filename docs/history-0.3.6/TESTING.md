# Verifiche della v0.3.6 — 27–28 ottobre 2026

Sorgente finale SHA-256: `24cd19a9aaec9a09780bcde6189f4860b1ef72364135c9137a5bf6814d83b906`.

## Errore confermato

La suite preesistente non copriva un secondo tentativo fallito di riparazione GRUB guidata nella stessa sessione. Il difetto è stato riprodotto sulla 0.3.5 in 12 casi: BIOS/UEFI, stato storico presente/assente, errore dopo installazione/configurazione/verifica. Il rollback tornava allo storico anziché all'ultimo stato valido. La nuova suite di 24 casi include anche errori nella creazione/acquisizione dello snapshot, stato corrotto, ripristino fallito e rifiuto di radici simboliche.

## Risultati conservati

| Prova | Esito |
| --- | --- |
| Suite locale completa, due cicli | 170/170 pytest per ciclo |
| Bats locale, due cicli | 11/11 per ciclo |
| Suite completa in Ubuntu 26.04.1 x86-64 QEMU | 170/170 pytest e 11/11 Bats |
| Sorgente finale | Bash -n e ShellCheck -S error superati localmente e nella VM |
| 24 test pubblici inclusi nel pacchetto | Superati localmente e nella VM UEFI |
| Installer/disinstallatore v0.3.6 | 14/14 casi; account senza privilegi e prefissi temporanei; PACKAGING-QA.json |
| BIOS, UEFI senza Secure Boot, UEFI con Secure Boot | Tre riparazioni reali riuscite, sei errori tardivi con rollback verificato, tre successivi avvii da spento riusciti |

I 170 casi comprendono 145 test del candidato e 25 della baseline storica. I 24 mirati sono già inclusi; cicli ripetuti non sono nuovi casi distinti. I risultati delle sessioni interrotte senza log finale non sono conteggiati: dopo il ripristino dell'ambiente queste prove sono state rieseguite e registrate.

## Estensione Ubuntu 22.04 e 24.04 — 27–28 ottobre 2026

| Sistema | Esiti conservati |
| --- | --- |
| Ubuntu 22.04.5, 5.15.0-198-generic, x86-64 | 170 pytest e 11 Bats; Bash e ShellCheck error; tutti i 22 scenari sul sistema reale; rigenerazione/verifica initramfs; tre sessioni grafiche; BIOS/UEFI/Secure Boot con sei errori tardivi e tre successivi avvii da spento; 14 controlli installer/disinstallatore |
| Ubuntu 24.04.5, 6.8.0-147-generic, x86-64 | 170 pytest e 11 Bats; Bash e ShellCheck error; tutti i 22 scenari sul sistema reale; rigenerazione/verifica initramfs; tre sessioni grafiche; BIOS/UEFI/Secure Boot con sei errori tardivi e tre successivi avvii da spento; 14 controlli installer/disinstallatore |

I 22 scenari includono controlli di sintassi/stato e operazioni reali: backup/rollback idempotente, comandi DRY-RUN, ENOSPC su tmpfs, ripristino su filesystem in sola lettura, blocco/sblocco di un account con hash valido e su da root, guardia ownership di /, target grafico, parser logrotate/initramfs, CLI e menu 3–13 in DRY-RUN, analisi, APT idempotente, riparazione di un pacchetto reso non configurabile, fstab con UUID assente, report, componenti GNOME/sessione predefinita, diagnostica GPU virtuale e snapshot manuale. Sono scenari distinti, non 22 riparazioni di componenti assenti.

Gli accessi reali su 22.04 e 24.04 comprendono Ubuntu/GNOME-LightDM, XFCE-LightDM e Ubuntu/GNOME-GDM. Si verificano sessione utente attiva, processi essenziali e bus GNOME. Autologin, X11 e softpipe sono fixture del banco; non è stata provata l'autenticazione digitando una password, né una GPU fisica. Il cambio GDM usa il vero dpkg-reconfigure con selezione nella domanda readline/PTY. I desktop sono aggiunti alle immagini cloud con --no-install-recommends, non installazioni da ISO Desktop.

Le impostazioni I/O accelerate riguardano solo l'installazione delle dipendenze in VM sacrificabili: sync e ripristino delle opzioni normali precedono ogni test del prodotto. La rigenerazione initramfs usa una configurazione di laboratorio lz4. Su Ubuntu 24.04 è stato verificato anche un avvio normale da spento del disco con l’initramfs appena rigenerato. Ogni VM contiene un solo kernel; layout multikernel, LVM/RAID/cifratura e firmware fisici non sono coperti integralmente.

Gli errori iniziali del banco (account senza hash valido, preselezione Debconf che non simulava una scelta cambiata, log incompleti) sono stati corretti nei soli harness e seguiti da ripetizione delle prove interessate. Le interruzioni esterne non sono test passati o bug attribuiti al prodotto. Evidenze complete separate: Ubuntu-Recovery-Test-Ubuntu22-24.zip, con riferimenti a ciascuna fase e sorgente SHA-256 immutato.

## Completamento mirato Ubuntu 26.04 — 28 ottobre 2026

Sulla stessa v0.3.6 e immagine ufficiale Ubuntu 26.04.1 (SHA256 originale 5645d0318ad21f643ebb1ac4567514620e9893380b07b0201fda163baa5b7eb5), kernel 7.0.0-38-generic x86-64, sono state eseguite soltanto le prove mancanti. La suite 170 pytest/11 Bats e i cicli GRUB BIOS/UEFI/Secure Boot già passati non sono stati ripetuti né sommati come nuovi test.

| Prova aggiunta | Esito |
| --- | --- |
| 22 scenari funzionali nativi descritti nella sezione LTS | Tutti passati, inclusi DRY-RUN/menu, backup/rollback, ENOSPC, filesystem ro, PAM, dpkg/APT, fstab, sessioni e report |
| Rigenerazione initramfs corrente | Eseguita e verificata con gli strumenti della 26.04; kernel/archivio riutilizzati nelle prove successive |
| Ubuntu/GNOME con LightDM | Sessione Wayland attiva, shell e bus GNOME verificati, Ubuntu Dock attivo |
| XFCE con LightDM | Sessione X11 attiva, xfce4-session/xfwm4/xfdesktop verificati |
| Ubuntu/GNOME con GDM | Sessione Wayland attiva, shell e bus GNOME verificati, Ubuntu Dock attivo |
| Shell recovery reale, init=/bin/bash | 18 controlli passati: root inizialmente ro, DRY-RUN senza remount, ingresso reale con remount rw, mount boot/ESP e nove voci menu 13 in DRY-RUN |
| Cloud-init sintetico su clone sacrificabile | dpkg reale, duplicato logrotate con conffile obsolete, DRY-RUN, riparazione, rollback, nuova riparazione e idempotenza passati; servizio logrotate nuovamente success |

Cloud-init usa pacchetti fixture 999/1000 esclusivamente nel clone sacrificabile: è una transizione sintetica dei conffile, non un aggiornamento del pacchetto vendor né una verifica di tutti i provider cloud. Recovery usa kernel/initramfs reali e PID 1 bash, non una simulazione di findmnt/systemd. Il cambio display manager risponde al dialogo reale dpkg-reconfigure in PTY. GNOME 26.04 viene provato in Wayland, senza forzarlo in X11. Rendering softpipe e autologin sono fixture: nessuna GPU fisica o autenticazione digitando password è coperta.

Il desktop è aggiunto alla cloud image con --no-install-recommends; i prerequisiti Xorg per LightDM/XFCE sono predisposti separatamente nel banco. Le ottimizzazioni I/O sono limitate alla preparazione e vengono rimosse prima dei test. Il generatore initramfs della 26.04 è dracut con l'interfaccia update-initramfs disponibile; non si assume la stessa implementazione di 22.04/24.04.

Evidenze riproducibili: Ubuntu-Recovery-v0.3.6-Validazione-Ubuntu26.zip, con summary.json, script e log nuovi e risultati v0.3.6 precedenti separati. Il sorgente del prodotto non è stato modificato.

## Metodo delle prove native

Tre overlay indipendenti dell'immagine Ubuntu 26.04.1 cloud x86-64, verificata contro i checksum del distributore, con firmware SeaBIOS o OVMF e un disco esterno vuoto di prova. Non sono stati usati i dischi del PC dell'utente o dell'host per le riparazioni.

In ciascuna VM, nella stessa sessione: una riparazione guidata riuscita; un wrapper che esegue grub-install reale, modifica un marcatore e restituisce un errore; un wrapper che esegue update-grub reale, altera grub.cfg e restituisce un errore. Dopo ciascun errore si confrontano contenuti, tipi, permessi, proprietario e link dei percorsi protetti e dello storico. Si verifica l'assenza di snapshot residui dopo ripristino riuscito. Gli errori introdotti sono intenzionali: il test deve osservare il fallimento e il corretto ripristino.

Si spegne poi la VM e la si riavvia dallo stesso disco: devono cambiare il boot ID e restare validi gli hash di grub.cfg/initramfs e la configurazione GRUB. Per UEFI la fixture crea/seleziona una voce Ubuntu e BootNext prima della misurazione; il toolkit usa --no-nvram e efibootmgr -v deve restare invariato durante le riparazioni. BootCurrent successivo deve corrispondere alla voce Ubuntu selezionata. SecureBoot=1 viene verificato direttamente nella variabile firmware, prima e dopo il ciclo. Le modifiche della fixture non sono operazioni attribuite al toolkit.

## Riproduzione inclusa

Con Bash, Python 3 e pytest già disponibili:

```bash
python3 -m pytest -q tests/test_guided_snapshots.py
bash scripts/check-package.sh
```

I test inclusi estraggono funzioni dal sorgente, sostituiscono gli attuatori e usano cartelle temporanee; non richiedono sudo. Il controllo del pacchetto verifica checksum, sintassi e --help. La suite storica completa, gli harness del banco e i log grezzi sono conservati separatamente nelle evidenze. Gli harness nativi richiedono VM sacrificabili predisposte e non vanno eseguiti sul proprio sistema.

## Limiti e risultati storici

I risultati storici della v0.3.5 restano separati. Le prove mancanti funzionali/grafiche/recovery/cloud sulla v0.3.6 sono ora ripetute e documentate nella sezione Ubuntu 26.04; i risultati della v0.3.5 non sono usati per dichiararle passate. Sul PC reale Ubuntu 26 sono documentati soltanto analisi/log/uscita DRY-RUN della 0.3.5, non nuove riparazioni con la 0.3.6.

Nessuna certificazione universale o garanzia di assenza di bug. I perimetri verificati per Ubuntu 22.04, 24.04 e 26.04 sono descritti sopra. Altre distribuzioni/architetture, kernel HWE e GPU fisiche non sono validati. Ogni VM nativa ha un solo kernel; i casi multikernel sono simulati. Il rollback file BIOS non annulla i settori MBR/core.img. Layout con mount o directory collegate non standard richiedono recupero dedicato; le radici simboliche protette vengono rifiutate. Vedere COMPATIBILITY.md.
