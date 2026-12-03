# Ubuntu Desktop Recovery Toolkit

**v0.3.8-rc5 · prerelease**

Toolkit Bash per diagnosticare e riparare i problemi di avvio e di sessione di Ubuntu. Include interventi mirati per GNOME e Ubuntu Dock, PAM, LightDM e GDM, driver video, fstab, XFCE, GRUB, initramfs e APT.

## Primo avvio

Estrai lo ZIP e apri un terminale nella cartella estratta.

```bash
sha256sum -c SHA256SUMS
bash ubuntu-desktop-recovery-v0.3.8-rc5.sh --dry-run --user "$(id -un)"
```

Scegli **1** per l'analisi. La modalità `--dry-run` legge il sistema e può creare log e metadati di sessione. Le riparazioni reali si eseguono dalla voce di menu pertinente. Il toolkit chiede i privilegi amministrativi quando necessario.

L'installazione locale è facoltativa. Esegui `bash install.sh` come utente normale. Per i percorsi, la rimozione e l'avvio da recovery, consulta [INSTALL.md](INSTALL.md).

## Ripristino

La voce **10** gestisce snapshot e rollback. Un ripristino reale richiede un backup acquisito in modalità reale con manifest integro. I backup storici privi di sigillo sono consultabili in `--dry-run`. Il ripristino dei file di una home richiede la selezione del relativo utente e la verifica del percorso. Le transazioni APT e i settori MBR/core.img sono fuori dal perimetro del rollback dei file.

La voce **13** gestisce diagnosi e interventi espliciti su GRUB e initramfs. La voce **14** offre diagnosi dei pacchetti, aggiornamento degli indici e aggiornamento conservativo. È possibile vedere il piano prima di confermare l'upgrade.

## Ubuntu e prove eseguite

| Sistema x86-64 | Copertura di laboratorio |
| --- | --- |
| Ubuntu 22.04.5 LTS | RC4 in VM UEFI. Integrità, APT e regressioni mirate |
| Ubuntu 24.04.5 LTS | RC4 in VM UEFI. Integrità, APT e regressioni mirate |
| Ubuntu 26.04.1 LTS | RC4 in VM. Stessa copertura, più login LightDM/XFCE e reinstallazione con riavvio di GRUB in BIOS e in UEFI, con Secure Boot attivo e disattivato |
| Build RC5 | Ricontrollo statico, regressioni isolate e verifiche del pacchetto. La copertura nativa sopra è associata alla RC4 |

I dettagli e il perimetro delle prove sono in [docs/TESTING.md](docs/TESTING.md). Vedi anche [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) e le [note della prerelease](docs/RELEASE-NOTES.md).

Licenza [MIT](LICENSE).
