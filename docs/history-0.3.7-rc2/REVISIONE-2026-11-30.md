# Revisione del 30 novembre 2026

Base: v0.3.7-rc1, SHA256 f9aa16b931f9b2ec73fbf042aa33b8f83497a53631d56bd4525bf9521a071d74.
Risultato: v0.3.7-rc2, SHA256 00d4c4110d034d26813567968490dc5c49e98274708322903688091596e34354.

## Difetti confermati e corretti

| Gruppo | Prima | Dopo |
| --- | --- | --- |
| Errore dpkg | Audit con errore e stdout vuoto considerato sano da più chiamanti; verifica finale poteva confermare una riparazione | Codice/output/stderr verificati; errore esplicito; riparazione bloccata se audit iniziale fallisce; errore finale impedisce il successo |
| Risultato memorizzato | Un tentativo forzato fallito poteva lasciare BASE_REPAIR_DONE=1; APT successivo non invalidava sempre il risultato | Nuovo tentativo e APT reale protetto invalidano il risultato; DRY-RUN non modifica il risultato reale |
| Parametro Radeon | Rimozione per sottostringa: quiet radeon.modeset=01 poteva diventare quiet1 | Candidato e rimozione limitati al token completo; opzioni modprobe si_support/cik_support con valore esatto 1 e solo prima dei commenti; parametri simili preservati; delimitatori e ripetizioni coperti |
| Spazio disco ignoto | Output df mancante classificato come spazio sufficiente | WARN e richiesta di verifica manuale |

Sono problemi riprodotti del codice precedente, non tutti regressioni introdotte dal menu 14. I nuovi test sono 75; 25 falliscono sulla RC1 e tutti passano sulla RC2. I 50 restanti sono controlli di comportamento già corretto. La suite preesistente passa 189/189 anche sulla RC1 dopo aver ripristinato logrotate nel banco.

## Perimetro di revisione

Rivisti bootstrap/argomenti e gate Ubuntu, logging/input/navigazione, backup e scritture atomiche, controlli APT/dpkg e menu 14, analisi generale, sessioni/AccountsService, PAM, display manager, GPU, fstab, fallback XFCE, rollback e snapshot/rigenerazioni/riparazioni GRUB/initramfs. Eseguita la suite di regressione disponibile sull'intero sorgente; non è una dimostrazione di assenza di ogni bug o di copertura completa di ogni opzione su hardware reale.

Nessuna modifica alla logica GRUB/initramfs, ai selettori BIOS/UEFI o alla sincronizzazione AccountsService in questo giro. Le relative prove locali disponibili sono passate; le campagne native precedenti restano separate. La protezione delle rimozioni APT e gli hold non sono stati allentati.

## Esiti e limiti

Vedere TESTING.md: 264 pytest, 11 Bats, 11 scenari APT/dpkg reali in isolamento, 14 verifiche installer, 6 CLI e gate non Ubuntu. Nessun errore ShellCheck di severità error; restano warning SC2034 su variabili inutilizzate. Successivamente sono state rieseguite suite e prove native mirate su una VM Ubuntu 26.04.1: vedere VALIDAZIONE-UBUNTU26-RC2.md. Desktop, riparazioni bootloader e hardware fisico non sono stati ricollaudati sulla RC2.

È completata la prova nativa mirata Ubuntu 26.04.1 sui percorsi modificati; per una dichiarazione equivalente sulla RC2 restano Ubuntu 22.04/24.04 e i perimetri desktop/boot esclusi, mantenendo separate le evidenze. Non serve provocare guasti sul PC principale.
