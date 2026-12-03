# Revisione v0.3.7-rc1 — 28 ottobre 2026

Sorgente SHA256: `f9aa16b931f9b2ec73fbf042aa33b8f83497a53631d56bd4525bf9521a071d74`. Il giro di revisione non ha richiesto modifiche al prodotto; cambiano documentazione ed evidenze.

## Verifiche locali

Due cicli indipendenti, ciascuno con 189 pytest e 11 Bats passati. I 189 comprendono 170 test preesistenti (145 del candidato e 25 della baseline storica) e 19 nuovi per menu 14. Le esecuzioni ripetute non sono nuovi casi distinti. Bash -n e ShellCheck -S error passati. I 43 test distribuiti nel pacchetto sono un sottoinsieme dei 189.

Il confronto delle funzioni con la 0.3.6 conferma che quelle preesistenti restano byte per byte identiche, salvo usage e main_menu per versione/routing; sono aggiunte solo funzioni del nuovo modulo. Le campagne native complete della 0.3.6 restano evidenze storiche e non vengono dichiarate nuove prove native di tutti i motori della RC.

## Prove native del menu 14

| Sistema | Kernel | APT | Scenari |
| --- | --- | --- | --- |
| Ubuntu 22.04.5 LTS x86-64 | 5.15.0-198-generic | 2.4.14 (amd64) | 11/11 |
| Ubuntu 24.04.5 LTS x86-64 | 6.8.0-147-generic | 2.8.3 (amd64) | 11/11 |
| Ubuntu 26.04.1 LTS x86-64 | 7.0.0-38-generic | 3.2.0 (amd64) | 11/11 |

Stessi 11 scenari per sistema, 33 esecuzioni native complessive:

1. Aggiornamento rigoroso degli indici.
2. Anteprima che non cambia la versione installata.
3. DRY-RUN del flusso refresh/upgrade senza aggiornare pacchetti.
4. Upgrade reale 1.0 → 2.0 mentre un altro pacchetto resta in hold a 1.0.
5. Seconda esecuzione idempotente.
6. Refresh parziale fallito che blocca il flusso e invalida il flag di indici aggiornati.
7. Riparazione reale di un pacchetto con postinst volutamente fallito, anche dopo una precedente riparazione memorizzata.
8. Annullamento della conferma che conserva la versione installata.
9. Fallimento reale del postinst durante upgrade 2.0 → 3.0: errore riportato, stato incompleto riconosciuto e riparazione successiva verificata.
10. Flusso reale completo refresh/upgrade fino a 4.0, con hold rispettato e dipendenze verificate.
11. Navigazione della CLI del menu 14 in DRY-RUN, comprese diagnosi, indici, anteprima, upgrade e riparazione.

Gli errori di repository e postinst sono guasti intenzionali, non regressioni quando seguono i marcatori di verifica previsti. I controlli verificano versioni e stato reale dpkg; richiedono rc=0 e MENU14_ALL_PASS a fine harness, più spegnimento pulito del clone.

## Metodo e limiti

VM QEMU TCG x86-64 sacrificabili, immagini cloud ufficiali verificate con SHA256 prima del ridimensionamento locale. Ubuntu 22.04/24.04 usano immagini cloud appena predisposte; 26.04 un clone del banco precedente. La rete NoCloud e l'utente labuser sono fixture. Nessun disco dell'host è passato alla VM.

APT_CONFIG limita gli indici a un repository locale con pacchetti sintetici, mantenendo dpkg/APT reali. Non è un upgrade indiscriminato di Ubuntu, una prova di ogni repository vendor, di ogni script pacchetto, di tutti i prompt conffile o di tutti i riavvii di servizi. Le conferme delle funzioni sono automatizzate nel clone e il diniego è provato separatamente. Il vero run_interactive esegue l'upgrade. Errori, rimozioni proposte, spazio/remount negati e stato post-operazione sono coperti anche dai test locali.

Il rapporto installer in history-0.3.6 è storico, non un nuovo collaudo della RC. Hardware fisico e configurazioni non provate restano esclusi. Evidenze complete: Ubuntu-Recovery-v0.3.7-rc1-Test.zip, con summary.json e log distinti per piattaforma.

Per i test inclusi: `python3 -m pytest -q tests/`. Per il pacchetto: `bash scripts/check-package.sh`. I test Python usano stubs e directory temporanee; gli harness nativi sono solo per VM sacrificabili e non vanno avviati sul proprio PC.
