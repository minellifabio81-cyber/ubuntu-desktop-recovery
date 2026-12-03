# Validazione della prerelease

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
