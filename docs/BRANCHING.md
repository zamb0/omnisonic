# Branch strategy

## Branch fissi

- **`main`**: solo versioni pubblicate. Ci si arriva solo con una PR. Ogni
  merge aggiorna subito sito e web app.
- **`dev`**: raccoglie il lavoro per la prossima release.

## Branch di lavoro

Il nome è `tipo/descrizione-breve`, in inglese e minuscolo, con il numero della
issue se esiste: `fix/105-lyrics-404`.

| Tipo | Per cosa | Parte da | PR verso |
|---|---|---|---|
| `feat/` | nuova funzione | `dev` | `dev` |
| `fix/` | correzione | `dev` | `dev` |
| `perf/`, `refactor/` | prestazioni, riordino del codice | `dev` | `dev` |
| `docs/`, `test/`, `ci/`, `build/`, `chore/` | tutto il resto | `dev` | `dev` |
| `hotfix/` | errore grave in una versione pubblicata | `main` | `main` |

La preparazione di una release usa `chore/release-X.Y.Z` e segue
[RELEASING.md](RELEASING.md).

## Regole

1. **Un branch, un argomento.** Niente PR miste.
2. **Il titolo della PR segue i Conventional Commits**, per esempio
   `feat(playback): add sleep timer`: finisce nelle note di release. Per un
   `hotfix/` il tipo è `fix`.
3. **Verso `dev` si fa squash:** una PR, un commit.
4. **Da `dev` a `main` si fa un merge commit, mai squash.** Con lo squash i due
   branch divergono.
5. **Dopo ogni merge in `main`, `dev` si riallinea a `main`**, hotfix compresi.
6. **Il branch si elimina dopo il merge.** GitHub lo fa da solo; `dev` è
   protetto dalla cancellazione.
7. **Mai il prefisso `claude/`.** Le sessioni di Claude Code partono da un
   branch `wip/...`, che prende il nome giusto prima del primo push:

   ```bash
   git branch -m feat/sleep-timer
   ```
