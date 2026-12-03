# Validazione della prerelease

## v0.3.8-rc6

Il caso di regressione con riparazione pacchetti riuscita e successivo rifiuto di PAM ha riprodotto sulla RC5 l'esito `CANCELLED` con codice `0`. La RC6 registra `PARTIAL` con codice `1`. I test controllano anche guasti tecnici prima e dopo una scrittura, annullamenti indipendenti, DRY-RUN, uscita da menu, conteggi e interruzioni con SIGINT e SIGTERM.

Il laboratorio ha verificato l'integrità dei manifest, il rifiuto di copie modificate e i vincoli sui percorsi della home. Le simulazioni EFI coprono PARTUUID duplicati, dispositivi scoperti via `blkid`, alias della stessa partizione, identità dell'ESP e blocco in modalità reale dei backup senza sigillo. Le fixture GRUB e initramfs iniettano errori di installazione, generazione, verifica e ripristino.

Due cicli indipendenti hanno superato 143 test pytest ciascuno, `bash -n` e ShellCheck 0.9.0 con soglia warning. Le note informative di ShellCheck sul sorgente corrispondono a quelle della RC5. Hanno inoltre superato le verifiche 11 casi Bats, 14 prove di installazione e disinstallazione e sette gruppi di scenari EFI isolati.

SHA-256 dello script sottoposto a verifica:

```text
c11444a2e3424398813be56c60dd35177e081612d2811c57907e243badc2aa39
```

### Prove native RC6

Le VM x86-64 QEMU/TCG hanno usato immagini Ubuntu Server con overlay sacrificabili e avvio BIOS. Ogni VM ha verificato il digest sopra prima dei test.

| VM Ubuntu | APT | Risultato |
| --- | --- | --- |
| Ubuntu 22.04.5 LTS | 2.4.15 | 100 pytest mirati, 12 scenari APT e 2 prove di rollback della home |
| Ubuntu 24.04.5 LTS | 2.8.3 | 100 pytest mirati, 12 scenari APT e 2 prove di rollback della home |
| Ubuntu 26.04.1 LTS | 3.2.1 | 100 pytest mirati, 12 scenari APT e 2 prove di rollback della home |

Il repository APT di laboratorio serviva soltanto pacchetti fittizi. Le prove includono rifiuto prima di modifiche, aggiornamento reale degli indici seguito da rifiuto dell'upgrade, dipendenze in hold, idempotenza, indice irraggiungibile e guasto iniettato nel `postinst` seguito da riparazione. Il test eseguito tramite CLI verifica sia `PARTIAL` e uscita `1` sia la versione del pacchetto rimasta installata. Il test della home usa `runuser` reale e controlla proprietà, permessi, contenuti e rifiuto dopo alterazione del backup.

Le prove di boot native RC6 si limitano all'avvio delle VM di laboratorio. Le protezioni EFI, GRUB e initramfs della RC6 sono coperte da fixture isolate. I test grafici, le reinstallazioni con riavvio di GRUB e le prove Secure Boot riportati più sotto sono della RC4.

La suite distribuita va eseguita come utente normale.

```bash
bash scripts/check-package.sh
shellcheck -S warning ubuntu-desktop-recovery-v0.3.8-rc6.sh install.sh uninstall.sh scripts/check-package.sh
python3 -m pytest -q tests
```

## v0.3.8-rc5

Il 2 dicembre 2026 la revisione ha riprodotto sulla RC4 il rifiuto del rollback di un backup valido di `.dmrc` in una home personalizzata e ha verificato il passaggio dell'esportazione ai privilegi dell'utente desktop. La RC5 ha superato 270 casi pytest, 11 casi Bats, `bash -n` e ShellCheck con soglia warning. La suite comprende anche fixture storiche di regressione. Gli scenari per l'installer sono passati tutti e 17, compresi idempotenza, rifiuto di file speciali, ricerca di una copia diversa, ripristino del bit di esecuzione e rifiuto dell'esecuzione come root in namespace.

Le nuove prove sul rollback usano percorsi temporanei, copie reali e una sostituzione di `runuser` che esegue il comando con l'utente del banco. Hanno verificato il ripristino in una home personalizzata, i permessi, il blocco su contenuto alterato e il rifiuto di un genitore reindirizzato tramite symlink. Non è stato eseguito un nuovo collaudo VM completo sul file RC5.

Per verificare il pacchetto estratto:

```bash
bash scripts/check-package.sh
python3 -m pytest -q tests
```

Il secondo comando richiede pytest. La cartella `tests/` include le fixture isolate distribuite con il pacchetto. Il conteggio di laboratorio di 270 comprende anche il banco di regressione usato per la revisione.

## v0.3.8-rc4

SHA-256 del sorgente usato nelle prove VM precedenti:

```text
c2b54d31a00aee0775ce851d31bdaa75e5c83fa73a91fdf592f823c71f455681
```

| VM x86-64 | Prove riuscite sulla RC4 |
| --- | --- |
| Ubuntu 22.04.5 LTS, UEFI | 6 scenari di integrità, 11 scenari APT e 30 casi di regressione |
| Ubuntu 24.04.5 LTS, UEFI | 6 scenari di integrità, 11 scenari APT e 30 casi di regressione |
| Ubuntu 26.04.1 LTS, UEFI | 6 scenari di integrità, 11 scenari APT e 30 casi di regressione |
| Ubuntu 26.04.1 LTS, desktop X11 | Due login con password in LightDM/XFCE, sessioni distinte e verifica visiva del desktop |
| Ubuntu 26.04.1 LTS, BIOS e UEFI | Reinstallazione reale di GRUB e riavvio positivo in Legacy BIOS e su UEFI con Secure Boot disattivato e attivo |

Gli scenari di integrità VM includono PARTUUID duplicati su dischi clonati, rollback EFI su FAT e blocco su backup alterati. La prova Secure Boot attivo ha verificato l'avvio dalla voce Ubuntu tramite lo shim e il mantenimento dell'ordine NVRAM durante la riparazione.

La campagna precedente ha incluso due cicli automatici indipendenti, ciascuno con 275 casi pytest, 11 Bats, `bash -n` e ShellCheck. I numeri di RC4 e RC5 riflettono fixture di laboratorio diverse.

Le note delle release precedenti sono nelle sottocartelle dello storico.
