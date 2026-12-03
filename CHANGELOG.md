## v0.3.8-rc6

- Registra `PARTIAL` quando un intervento, compreso il piano consigliato, si interrompe dopo modifiche reali. Lo stato compare nei log e nel riepilogo e determina un codice di uscita non nullo.
- Mantiene `CANCELLED` per i rifiuti prima di modifiche nello stesso intervento, compreso il DRY-RUN. Registra come `FAILED` gli errori tecnici e segnala le modifiche già applicate o da verificare.
- Propaga il rifiuto e gli errori APT attraverso i menu, distingue gli exit `125` dei comandi esterni e salta le riparazioni APT quando la simulazione conferma che non c'è lavoro da eseguire.
- Documenta gli esiti operativi e la copia separata dei dati prima delle riparazioni reali.

## Completamento VM Ubuntu 26.04.1 — 30 novembre 2026

## v0.3.8-rc5

- Esportazione e scrittura delle preferenze nella home con i privilegi dell'utente desktop.
- Ripristino delle home personalizzate con verifica del percorso e dei contenuti prima della sostituzione.
- Controlli della sorgente e della destinazione nei componenti di installazione.

## v0.3.8-rc4

- Esiti `SUCCESS`, `CANCELLED` e `FAILED` e selezioni numeriche limitate.
- Rifiuto dei PARTUUID EFI duplicati e verifica di manifest, ricevute e contenuti di backup.
- Consultazione in simulazione dei backup storici privi di sigillo.

Sorgente v0.3.7-rc2 invariato. Suite 264 pytest + 11 Bats e 18 scenari nativi mirati passati, oltre a installer/CLI. Aggiornata solo documentazione/evidenze; dettagli e limiti in docs/VALIDAZIONE-UBUNTU26-RC2.md.

# v0.3.7-rc2 — 30 novembre 2026

- Gestiti exit code e stderr di dpkg --audit: stato non verificabile distinto da sano e riparazione automatica bloccata prima delle modifiche se l'audit fallisce.
- Invalidato il risultato di riparazione precedente all'inizio di un nuovo tentativo e prima di APT reale protetto.
- Parametro radeon.modeset=0 riconosciuto/rimosso come token completo, preservando parametri simili e i delimitatori; opzioni modprobe riconosciute solo con valore esatto 1 prima di eventuali commenti; evitate riscritture identiche.
- Spazio su / non misurabile segnalato come WARN.
- Aggiunti 75 test di regressione/navigazione e documentazione del nuovo giro; nessuna nuova campagna VM Ubuntu dichiarata.

# v0.3.7-rc1 — 28 ottobre 2026

Nuovo menu 14: diagnosi, indici, anteprima, aggiornamento conservativo e riparazione forzata. Dettagli di verifica in docs/TESTING.md.

## Cronologia precedente

# Changelog

## 0.3.6 — 27 ottobre 2026

- Corretto il rollback delle riparazioni GRUB guidate BIOS/UEFI ripetute: viene ripristinato lo stato immediatamente precedente al tentativo fallito, preservando il backup storico.
- Snapshot acquisito prima di grub-install e spazio calcolato per entrambe le copie.
- Snapshot conservato e avviso critico se il ripristino fallisce; radici simboliche rifiutate prima dell'attuatore.
- Inclusi 24 test mirati riproducibili; suite e prove native descritte in docs/TESTING.md.


## 0.3.5 — revisione precedente preparata, non pubblicata

- Snapshot per operazione nelle rigenerazioni boot: preservazione dello stato valido più recente e del backup storico su errore.
- Rifiuto delle scritture boot quando il filesystem è in sola lettura, anche in presenza di comandi che terminano con successo senza aggiornare i file.
- Allineamento Debconf e ricaricamento systemd verificato nel cambio/avvio del display manager.
- Allineamento della sessione gestita AccountsService anche con LightDM, sincronizzazione D-Bus e verifica del risultato.
- Selezione X11/Wayland soltanto quando univoca e indicazione del riavvio dopo rollback dei profili AccountsService.
- Valutazione dei componenti GNOME con distinzione dei pacchetti opzionali.

Il pacchetto pubblico aggiunge documentazione, installazione locale e disinstallazione; il sorgente del toolkit non cambia rispetto alla revisione validata. Le note storiche delle versioni antecedenti restano nei commenti del sorgente e non costituiscono una cronologia completa delle release pubbliche.

## Completamento evidenze Ubuntu 26.04 — 28 ottobre 2026

Sorgente v0.3.6 invariato. Completati i test mancanti funzionali, initramfs, sessioni GNOME Wayland/XFCE X11, recovery e transizione cloud-init sintetica. Suite e GRUB già verificati non ripetuti. Perimetro e limiti aggiornati in docs/TESTING.md.

## Revisione del menu 14 sulle tre versioni Ubuntu

Codice v0.3.7-rc1 invariato. Due cicli locali da 189 pytest e 11 Bats; 11 scenari nativi su ognuna delle tre versioni, inclusi annullamento, postinst fallito e riparazione successiva. Perimetro in docs/TESTING.md.
