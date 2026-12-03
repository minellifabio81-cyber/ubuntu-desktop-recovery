# Ubuntu Desktop Recovery Toolkit

**v0.3.8-rc6 · prerelease**

Toolkit Bash per diagnosticare e riparare i problemi di avvio e di sessione di Ubuntu. Include interventi mirati per GNOME e Ubuntu Dock, PAM, LightDM e GDM, driver video, fstab, XFCE, GRUB, initramfs e APT.

## Primo avvio

Estrai lo ZIP e apri un terminale nella cartella estratta.

```bash
sha256sum -c SHA256SUMS
bash ubuntu-desktop-recovery-v0.3.8-rc6.sh --dry-run --user "$(id -un)"
```

Scegli **1** per l'analisi. La modalità `--dry-run` legge il sistema e può creare log e metadati di sessione. Le riparazioni reali si eseguono dalla voce di menu pertinente. Il toolkit chiede i privilegi amministrativi quando necessario.

> **Prima di applicare riparazioni reali, fai una copia separata dei dati importanti. Il rollback del toolkit copre soltanto i file salvati nei suoi backup.**

L'installazione locale è facoltativa. Esegui `bash install.sh` come utente normale. Per i percorsi, la rimozione e l'avvio da recovery, consulta [INSTALL.md](INSTALL.md).

## Esiti e log

| Esito | Significato |
| --- | --- |
| `SUCCESS` | L'intervento è concluso. In `--dry-run` sono stati eseguiti i controlli e simulati i comandi applicabili. |
| `CANCELLED` | Hai annullato l'intervento prima che modificasse il sistema. Le modifiche di altri interventi della sessione sono indipendenti. |
| `FAILED` | Si è verificato un errore tecnico. Il log indica se l'intervento aveva già modificato il sistema o se ci sono possibili modifiche da verificare. |
| `PARTIAL` | L'intervento si è interrotto dopo aver registrato almeno una modifica reale. Il toolkit lascia disponibili i log e i backup per la verifica. |

`recovery.log` riporta l'esito di ciascun intervento. `summary.txt` conta gli esiti e riporta il codice di uscita della sessione. Un esito `PARTIAL` o `FAILED` comporta un codice diverso da zero anche quando il menu resta aperto e si esce in seguito.

## Ripristino

La voce **10** gestisce snapshot e rollback. Un ripristino reale richiede un backup acquisito in modalità reale con manifest integro. I backup storici privi di sigillo sono consultabili in `--dry-run`. Il ripristino dei file di una home richiede la selezione del relativo utente e la verifica del percorso. Le transazioni APT e i settori MBR/core.img sono fuori dal perimetro del rollback dei file.

La voce **13** gestisce diagnosi e interventi espliciti su GRUB e initramfs. La voce **14** offre diagnosi dei pacchetti, aggiornamento degli indici e aggiornamento conservativo. È possibile vedere il piano prima di confermare l'upgrade.

## Ubuntu e prove eseguite

| Sistema x86-64 | Copertura di laboratorio RC6 |
| --- | --- |
| Ubuntu 22.04.5 LTS | VM BIOS. Esiti operativi, menu APT, idempotenza, errori APT e rollback della home |
| Ubuntu 24.04.5 LTS | VM BIOS. Stessa copertura |
| Ubuntu 26.04.1 LTS | VM BIOS. Stessa copertura |

La validazione grafica su LightDM/XFCE e i riavvii dopo reinstallazione di GRUB in BIOS, UEFI e Secure Boot appartengono alla campagna RC4.

I dettagli e il perimetro delle prove sono in [docs/TESTING.md](docs/TESTING.md). Vedi anche [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) e le [note della prerelease](docs/RELEASE-NOTES.md).

Licenza [MIT](LICENSE).
