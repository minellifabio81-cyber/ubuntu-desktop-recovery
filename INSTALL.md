# Installazione della v0.3.8-rc6

## Avvio dal file

Dalla cartella estratta:

```bash
sha256sum -c SHA256SUMS
bash ubuntu-desktop-recovery-v0.3.8-rc6.sh --dry-run --user "$(id -un)"
```

In una shell di recovery già aperta come root, passa a `--user` il nome dell'account desktop. Il comando usa Bash e gli strumenti di sistema Ubuntu. L'installazione o l'aggiornamento dei pacchetti può richiedere rete o cache APT.

## Installazione nella home

```bash
bash install.sh
~/.local/bin/ubuntu-recovery --dry-run --user "$(id -un)"
```

`bash uninstall.sh` rimuove la copia corrispondente a questa build. Entrambi gli script vanno eseguiti come utente normale e accettano `--prefix DIRECTORY` con un percorso assoluto. Con una copia preesistente di un'altra versione, avvia direttamente il nuovo file oppure rimuovi quella copia con il suo disinstallatore. I log e i backup di sessione rimangono disponibili dopo la rimozione dell'eseguibile.
