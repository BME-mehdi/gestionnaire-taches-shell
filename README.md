# Gestionnaire de tâches en Shell

Projet *Introduction à Linux* : un gestionnaire de tâches écrit en Bash, avec une interface plein écran inspirée de btop.

Il permet de lancer des tâches en arrière-plan, de suivre leur état réel (lu avec `ps`) et de les contrôler avec des signaux.

## Lancer

```bash
chmod +x tp2.sh
./tp2.sh
```

Il faut un terminal d’au moins **100 × 28** (UTF-8 conseillé).

## Touches

| Touche | Action |
|---|---|
| `1`–`12` + Entrée | Choix du menu |
| Flèches haut / bas | Sélectionner une tâche (le PID est pré-rempli) |
| Retour arrière / Suppr | Effacer le dernier caractère |
| `q` + Entrée | Quitter |

L’écran se rafraîchit tout seul chaque seconde.

## Menu

| Choix | Action | Signal |
|---|---|---|
| 1 | Lancer une tâche de test (20 s) | |
| 2 | Lancer une tâche en arrière-plan (nom et durée au choix) | |
| 3 | Afficher le résumé des tâches lancées | |
| 4 | Consulter l’état d’une tâche | |
| 5 | Afficher le PID d’une tâche à partir de son nom | |
| 6 | Demander l’arrêt d’une tâche | `SIGTERM` |
| 7 | Afficher l’historique complet | |
| 8 | Quitter | |
| 9 | Suspendre une tâche | `SIGSTOP` |
| 10 | Reprendre une tâche | `SIGCONT` |
| 11 | Forcer l’arrêt | `SIGKILL` |
| 12 | Retirer les tâches terminées de la liste | |

## L’écran

```mermaid
flowchart LR
    subgraph G[Colonne de gauche]
        direction TB
        MENU[MENU<br/>les 12 choix] --> SYS[SYSTEME<br/>CPU, mémoire, charge] --> MSG[MESSAGES<br/>retours et erreurs]
    end
    subgraph D[Colonne de droite]
        direction TB
        TACHES[TACHES<br/>PID, nom, début, état] --> DET[DETAILS<br/>PPID, log, dernière sortie] --> HIS[HISTORIQUE<br/>fin de historique.txt]
    end
    G ~~~ D
```

## Boucle principale

```mermaid
flowchart TD
    A[Démarrage] --> B{Terminal ≥ 100×28 ?}
    B -- non --> X[Quitter]
    B -- oui --> C[Vider taches.txt et messages.txt<br/>écran alternatif, trap fin EXIT]
    C --> D[synchroniser<br/>détecte les tâches terminées]
    D --> E[dessiner_ecran]
    E --> F[demander<br/>lecture touche par touche]
    F -- une seconde passe --> D
    F -- Entrée --> G{Choix}
    G -- 1 à 12 --> H[Action du menu]
    H --> D
    G -- 8 ou q --> I[fin : arrêter les tâches<br/>restaurer le terminal]
```

## Cycle de vie d’une tâche

```mermaid
stateDiagram-v2
    [*] --> ACTIF: lancer_tache (&)
    ACTIF --> SUSPENDU: SIGSTOP (9)
    SUSPENDU --> ACTIF: SIGCONT (10)
    ACTIF --> TERMINE: fin normale / SIGTERM (6) / SIGKILL (11)
    SUSPENDU --> TERMINE: SIGTERM + SIGCONT (6) / SIGKILL (11)
    TERMINE --> [*]: nettoyage (12)
```

L’état est lu avec `ps -o stat=` : `T` → SUSPENDU, absent ou `Z` → TERMINE, sinon ACTIF. Une tâche marquée TERMINE n’est plus jamais revérifiée, car le PID a pu être réutilisé.

## Fichiers créés à côté du script

| Fichier | Contenu |
|---|---|
| `taches.txt` | Tâches de la session : `PID\|NOM\|DATE\|LOG\|STATUT` (vidé au démarrage) |
| `historique.txt` | Chaque événement, horodaté (conservé entre les sessions) |
| `messages.txt` | Contenu du panneau MESSAGES |
| `logs/` | Un fichier log par tâche |

Ces fichiers sont ignorés par git.
