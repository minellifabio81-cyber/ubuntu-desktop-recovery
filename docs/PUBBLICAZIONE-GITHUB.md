# Preparare la prerelease su GitHub

1. Estrai lo ZIP ed esegui `bash scripts/check-package.sh` dalla cartella del progetto.
2. Usa la cartella estratta come radice del repository. Includi anche `.github`, `.gitattributes` e `.gitignore`.
3. Crea la release con tag `v0.3.8-rc6`, titolo **Ubuntu Desktop Recovery Toolkit v0.3.8-rc6** e stato **Pre-release**.
4. Usa [RELEASE-NOTES.md](RELEASE-NOTES.md) per il testo. Allega lo ZIP, lo script o entrambi e `SHA256SUMS`. Per gli utenti dello ZIP, il manifest è incluso nell'archivio.
5. Confronta il contenuto della bozza con la matrice di test e verifica che gli asset corrispondano al commit taggato. Mantieni intatta la prerelease precedente.
