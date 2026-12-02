#!/bin/bash

DOSSIER="$(cd "$(dirname "$0")" && pwd)"
FICHIER_TACHES="$DOSSIER/taches.txt"
FICHIER_HISTO="$DOSSIER/historique.txt"
FICHIER_MSG="$DOSSIER/messages.txt"
DOSSIER_LOGS="$DOSSIER/logs"

LARGEUR_MIN=100
HAUTEUR_MIN=28
LG=44

TACHE_CHOISIE=""
REPONSE=""
PID_SAISI=""
CPU_TOTAL_PREC=0
CPU_IDLE_PREC=0
LIGNES_PREC=""
COLS_PREC=""

horodatage() {
    date '+%Y-%m-%d %H:%M:%S'
}

ecrire_historique() {
    echo "$(horodatage) | $1 | $2 | $3" >> "$FICHIER_HISTO"
}

message() {
    echo "$(date +%H:%M:%S) $1" >> "$FICHIER_MSG"
}

erreur() {
    message "ERREUR : $1"
}

simuler_tache() {
    local nom="$1" duree="$2" fichier_log="$3" i
    for ((i = 1; i <= duree; i++)); do
        echo "$(date +%H:%M:%S) $nom : étape $i/$duree" >> "$fichier_log"
        sleep 1
    done
    echo "$(date +%H:%M:%S) $nom : terminé" >> "$fichier_log"
}

etat_reel() {
    local lettre
    lettre=$(ps -o stat= -p "$1" 2>/dev/null | tr -d ' ' | cut -c1)
    case "$lettre" in
        ""|Z) echo "TERMINE" ;;
        T)    echo "SUSPENDU" ;;
        *)    echo "ACTIF" ;;
    esac
}

etat_de() {
    if [ "$2" = "TERMINE" ]; then
        echo "TERMINE"
    else
        etat_reel "$1"
    fi
}

trouver_tache() {
    grep "^$1|" "$FICHIER_TACHES" | tail -n 1
}

nom_tache() {
    trouver_tache "$1" | cut -d'|' -f2
}

etat_tache() {
    local statut
    statut=$(trouver_tache "$1" | cut -d'|' -f5)
    etat_de "$1" "$statut"
}

synchroniser() {
    local pid nom debut fichier_log statut
    while IFS='|' read -r pid nom debut fichier_log statut; do
        if [ "$statut" = "ACTIF" ] && [ "$(etat_reel "$pid")" = "TERMINE" ]; then
            sed -i "/^$pid|/s/|ACTIF$/|TERMINE/" "$FICHIER_TACHES"
            ecrire_historique "$pid" "$nom" "TERMINEE"
            message "Tâche '$nom' (PID $pid) terminée."
        fi
    done < "$FICHIER_TACHES"
}

compter_taches() {
    local pid nom debut fichier_log statut etat
    NB_ACTIF=0
    NB_SUSP=0
    NB_TERM=0
    while IFS='|' read -r pid nom debut fichier_log statut; do
        etat=$(etat_de "$pid" "$statut")
        case "$etat" in
            ACTIF)    NB_ACTIF=$((NB_ACTIF + 1)) ;;
            SUSPENDU) NB_SUSP=$((NB_SUSP + 1)) ;;
            TERMINE)  NB_TERM=$((NB_TERM + 1)) ;;
        esac
    done < "$FICHIER_TACHES"
}

deplacer_selection() {
    local pids n i idx=-1
    mapfile -t pids < <(cut -d'|' -f1 "$FICHIER_TACHES")
    n=${#pids[@]}
    [ "$n" -eq 0 ] && return 1
    for ((i = 0; i < n; i++)); do
        [ "${pids[$i]}" = "$TACHE_CHOISIE" ] && idx=$i
    done
    [ "$idx" -eq -1 ] && [ "$1" -eq -1 ] && idx=0
    TACHE_CHOISIE="${pids[$(( (idx + $1 + n) % n ))]}"
}

lancer_tache() {
    local nom="$1"
    local duree="$2"
    local fichier_log

    if [ -z "${nom// /}" ]; then
        erreur "Le nom de la tâche est vide."
        return 1
    fi
    nom="${nom//|/_}"

    if ! [[ "$duree" =~ ^0*[1-9][0-9]{0,8}$ ]]; then
        erreur "Durée invalide (entier > 0)."
        return 2
    fi

    duree=$((10#$duree))
    fichier_log="$DOSSIER_LOGS/tache_$(date +%H%M%S)_$RANDOM.log"
    simuler_tache "$nom" "$duree" "$fichier_log" < /dev/null > /dev/null 2>&1 &
    TACHE_CHOISIE=$!

    echo "$TACHE_CHOISIE|$nom|$(horodatage)|$fichier_log|ACTIF" >> "$FICHIER_TACHES"
    ecrire_historique "$TACHE_CHOISIE" "$nom" "LANCEE"
    message "Tâche '$nom' lancée (PID $TACHE_CHOISIE)."
}

saisir_pid() {
    demander "PID de la tâche (flèches haut/bas) : " "$TACHE_CHOISIE" "pid"
    PID_SAISI="$REPONSE"

    case "$PID_SAISI" in
        "")
            erreur "PID vide."
            return 1 ;;
        *[!0-9]*)
            erreur "PID invalide (chiffres seulement)."
            return 1 ;;
    esac

    if [ -z "$(trouver_tache "$PID_SAISI")" ]; then
        erreur "Processus $PID_SAISI inexistant."
        return 2
    fi

    TACHE_CHOISIE="$PID_SAISI"
    return 0
}

exiger_tache_vivante() {
    if [ "$(etat_tache "$1")" = "TERMINE" ]; then
        erreur "Tâche $1 déjà terminée."
        return 3
    fi
    return 0
}

tache_test() {
    local nom
    case $((RANDOM % 3)) in
        0) nom="traitement_fichiers" ;;
        1) nom="generation_rapport" ;;
        2) nom="analyse_donnees" ;;
    esac
    lancer_tache "$nom" 20
}

tache_arriere_plan() {
    local nom duree
    demander "Nom de la tâche (ex: rapport) : "
    nom="$REPONSE"
    demander "Durée en secondes : "
    duree="$REPONSE"
    lancer_tache "$nom" "$duree"
}

afficher_taches() {
    local total
    compter_taches
    total=$((NB_ACTIF + NB_SUSP + NB_TERM))
    if [ "$total" -eq 0 ]; then
        message "Aucune tâche lancée."
    else
        message "$total tâche(s) : $NB_ACTIF act., $NB_SUSP susp., $NB_TERM term."
    fi
}

consulter_etat() {
    saisir_pid || return $?
    message "PID $PID_SAISI : $(etat_tache "$PID_SAISI")"
}

afficher_pid() {
    local nom pids
    demander "Nom de la tâche : "
    nom="$REPONSE"
    if [ -z "${nom// /}" ]; then
        erreur "Le nom de la tâche est vide."
        return 1
    fi
    pids=$(awk -F'|' -v n="$nom" '$2 == n {printf "%s ", $1}' "$FICHIER_TACHES")
    if [ -z "$pids" ]; then
        erreur "Aucune tâche nommée '$nom'."
        return 2
    fi
    message "PID de '$nom' : $pids"
}

demander_arret() {
    local pid etat
    saisir_pid || return $?
    pid="$PID_SAISI"
    exiger_tache_vivante "$pid" || return $?
    etat=$(etat_tache "$pid")

    if kill -TERM "$pid" 2>/dev/null; then
        if [ "$etat" = "SUSPENDU" ]; then
            kill -CONT "$pid" 2>/dev/null
        fi
        ecrire_historique "$pid" "$(nom_tache "$pid")" "ARRET DEMANDE (SIGTERM)"
        message "Arrêt demandé pour PID $pid."
        return 0
    fi
    erreur "Impossible d'arrêter PID $pid."
    return 4
}

afficher_historique() {
    tput clear
    echo "===== HISTORIQUE COMPLET (historique.txt) ====="
    echo
    if [ -s "$FICHIER_HISTO" ]; then
        cat "$FICHIER_HISTO"
    else
        echo "(historique vide)"
    fi
    echo
    read -r -p "Appuyez sur Entrée pour revenir au gestionnaire... " REPONSE
}

suspendre_tache() {
    local pid
    saisir_pid || return $?
    pid="$PID_SAISI"
    exiger_tache_vivante "$pid" || return $?
    if [ "$(etat_tache "$pid")" = "SUSPENDU" ]; then
        erreur "PID $pid déjà suspendu."
        return 4
    fi
    kill -STOP "$pid"
    ecrire_historique "$pid" "$(nom_tache "$pid")" "SUSPENDUE (SIGSTOP)"
    message "PID $pid suspendu."
}

reprendre_tache() {
    local pid
    saisir_pid || return $?
    pid="$PID_SAISI"
    exiger_tache_vivante "$pid" || return $?
    if [ "$(etat_tache "$pid")" != "SUSPENDU" ]; then
        erreur "PID $pid n'est pas suspendu."
        return 4
    fi
    kill -CONT "$pid"
    ecrire_historique "$pid" "$(nom_tache "$pid")" "REPRISE (SIGCONT)"
    message "PID $pid repris."
}

forcer_arret() {
    local pid
    saisir_pid || return $?
    pid="$PID_SAISI"
    exiger_tache_vivante "$pid" || return $?
    kill -KILL "$pid"
    ecrire_historique "$pid" "$(nom_tache "$pid")" "ARRET FORCE (SIGKILL)"
    message "PID $pid tué (kill -9)."
}

nettoyer_terminees() {
    local nb
    nb=$(grep -c '|TERMINE$' "$FICHIER_TACHES")
    if [ "$nb" -eq 0 ]; then
        message "Aucune tâche terminée à retirer."
        return 1
    fi
    sed -i '/|TERMINE$/d' "$FICHIER_TACHES"
    message "$nb tâche(s) terminée(s) retirée(s)."
}

aller() {
    printf '\033[%d;%dH' $(($1 + 1)) $(($2 + 1))
}

ecrire() {
    aller "$1" "$2"
    printf '%s' "${4:0:$3}"
}

cadre() {
    local l="$1" c="$2" h="$3" w="$4" titre="$5"
    local tiret vide i
    tiret=$(printf '%*s' "$w" '' | tr ' ' '-')
    vide=$(printf '%*s' $((w - 2)) '')

    aller "$l" "$c"
    printf '+- %s %s+' "$titre" "${tiret:0:$((w - ${#titre} - 5))}"

    i=1
    while [ "$i" -lt $((h - 1)) ]; do
        aller $((l + i)) "$c"
        printf '|%s|' "$vide"
        i=$((i + 1))
    done

    aller $((l + h - 1)) "$c"
    printf '+%s+' "${tiret:0:$((w - 2))}"
}

afficher_invite() {
    aller $((LIGNES - 1)) 0
    printf '\033[K%s%s\033[?25h' "$1" "$2"
}

demander() {
    local question="$1" tampon="$2" mode="$3"
    local touche suite sens code derniere=$SECONDS

    afficher_invite "$question" "$tampon"
    while true; do
        IFS= read -rsn1 -t 1 touche
        code=$?

        if [ "$code" -ne 0 ] && [ "$code" -le 128 ]; then
            exit 0
        fi

        if [ "$code" -eq 0 ]; then
            case "$touche" in
                "")
                    break ;;
                $'\177'|$'\b')
                    tampon="${tampon%?}" ;;
                $'\e')
                    read -rsn2 -t 0.05 suite
                    case "$suite" in
                        "[A"|"[B")
                            if [ "$suite" = "[A" ]; then sens=-1; else sens=1; fi
                            deplacer_selection "$sens"
                            [ "$mode" = "pid" ] && tampon="$TACHE_CHOISIE"
                            dessiner_ecran ;;
                        "[3")
                            read -rsn1 -t 0.05 _
                            tampon="${tampon%?}" ;;
                    esac ;;
                [[:cntrl:]])
                    ;;
                *)
                    tampon="$tampon$touche" ;;
            esac
        fi

        if [ "$SECONDS" -ne "$derniere" ]; then
            synchroniser
            dessiner_ecran
            derniere=$SECONDS
        fi
        afficher_invite "$question" "$tampon"
    done
    REPONSE="$tampon"
}

cpu_utilisation() {
    local u n s id io irq sirq st total idle dt di
    read -r _ u n s id io irq sirq st _ < /proc/stat
    total=$((u + n + s + id + io + irq + sirq + st))
    idle=$((id + io))
    dt=$((total - CPU_TOTAL_PREC))
    di=$((idle - CPU_IDLE_PREC))
    if [ "$dt" -gt 0 ]; then
        CPU_PCT=$((100 * (dt - di) / dt))
    else
        CPU_PCT=0
    fi
    CPU_TOTAL_PREC=$total
    CPU_IDLE_PREC=$idle
}

terminal_ok() {
    [ "$(tput cols)" -ge "$LARGEUR_MIN" ] && [ "$(tput lines)" -ge "$HAUTEUR_MIN" ]
}

panneau_menu() {
    local l=1 texte
    cadre 0 0 14 "$LG" "MENU (fleches : choisir une tache)"
    while IFS= read -r texte; do
        ecrire "$l" 2 $((LG - 4)) "$texte"
        l=$((l + 1))
    done <<'FIN'
 1. Lancer une tâche de test
 2. Lancer une tâche en arrière-plan
 3. Afficher les tâches lancées
 4. Consulter l'état d'une tâche
 5. Afficher le PID d'une tâche
 6. Demander l'arrêt d'une tâche
 7. Afficher l'historique
 8. Quitter (ou q)
 9. Suspendre une tâche
10. Reprendre une tâche
11. Forcer l'arrêt (kill -9)
12. Nettoyer les tâches terminées
FIN
}

panneau_systeme() {
    local mem charge
    cadre 14 0 6 "$LG" "SYSTEME"
    mem=$(free -m | awk 'NR==2 {print $3 " / " $2 " Mo"}')
    charge=$(cut -d' ' -f1-3 /proc/loadavg)
    ecrire 15 2 $((LG - 4)) "CPU      : $CPU_PCT %"
    ecrire 16 2 $((LG - 4)) "Mémoire  : $mem"
    ecrire 17 2 $((LG - 4)) "Charge   : $charge"
    ecrire 18 2 $((LG - 4)) "Tâches   : $NB_ACTIF act. $NB_SUSP susp. $NB_TERM term."
}

panneau_messages() {
    local h=$((N - 20))
    local l=21 texte
    cadre 20 0 "$h" "$LG" "MESSAGES"
    tail -n $((h - 2)) "$FICHIER_MSG" | while IFS= read -r texte; do
        ecrire "$l" 2 $((LG - 4)) "$texte"
        l=$((l + 1))
    done
}

panneau_taches() {
    local l=2 pid nom debut fichier_log statut etat marque
    cadre 0 "$LG" "$H_TACHES" "$RD" "TACHES"
    ecrire 1 $((LG + 2)) $((RD - 4)) "$(printf ' %-8s %-21s %-9s %s' PID NOM DEBUT ETAT)"
    if [ ! -s "$FICHIER_TACHES" ]; then
        ecrire 2 $((LG + 2)) $((RD - 4)) "(aucune tâche lancée)"
        return
    fi
    tail -n $((H_TACHES - 3)) "$FICHIER_TACHES" | while IFS='|' read -r pid nom debut fichier_log statut; do
        etat=$(etat_de "$pid" "$statut")
        marque=" "
        if [ "$pid" = "$TACHE_CHOISIE" ]; then
            marque=">"
        fi
        ecrire "$l" $((LG + 2)) $((RD - 4)) "$(printf '%s%-8s %-21s %-9s %s' "$marque" "$pid" "$nom" "${debut:11:8}" "$etat")"
        l=$((l + 1))
    done
}

panneau_details() {
    local top="$H_TACHES"
    local c=$((LG + 2))
    local w=$((RD - 4))
    local ligne=""
    local pid nom debut fichier_log statut etat ppid
    cadre "$top" "$LG" 8 "$RD" "DETAILS DE LA TACHE"

    if [ -n "$TACHE_CHOISIE" ]; then
        ligne=$(trouver_tache "$TACHE_CHOISIE")
    fi
    if [ -z "$ligne" ]; then
        ecrire $((top + 1)) "$c" "$w" "Aucune tâche sélectionnée (flèches haut/bas)"
        return
    fi

    IFS='|' read -r pid nom debut fichier_log statut <<< "$ligne"
    etat=$(etat_de "$pid" "$statut")
    if [ "$etat" = "TERMINE" ]; then
        ppid="-"
    else
        ppid=$(ps -o ppid= -p "$pid" | tr -d ' ')
    fi

    ecrire $((top + 1)) "$c" "$w" "PID    : $pid        PPID : $ppid"
    ecrire $((top + 2)) "$c" "$w" "Nom    : $nom"
    ecrire $((top + 3)) "$c" "$w" "Lancée : $debut"
    ecrire $((top + 4)) "$c" "$w" "État   : $etat"
    ecrire $((top + 5)) "$c" "$w" "Log    : $(basename "$fichier_log")"
    ecrire $((top + 6)) "$c" "$w" "Sortie : $(tail -n 1 "$fichier_log" 2>/dev/null)"
}

panneau_historique() {
    local top=$((H_TACHES + 8))
    local l=$((top + 1)) texte
    cadre "$top" "$LG" "$H_HISTO" "$RD" "HISTORIQUE (historique.txt)"
    tail -n $((H_HISTO - 2)) "$FICHIER_HISTO" | while IFS= read -r texte; do
        ecrire "$l" $((LG + 2)) $((RD - 4)) "${texte:5}"
        l=$((l + 1))
    done
}

dessiner_ecran() {
    local trame
    LIGNES=$(tput lines)
    COLS=$(tput cols)

    if [ "$LIGNES" != "$LIGNES_PREC" ] || [ "$COLS" != "$COLS_PREC" ]; then
        tput clear
        LIGNES_PREC="$LIGNES"
        COLS_PREC="$COLS"
    fi

    if ! terminal_ok; then
        tput clear
        echo "Terminal trop petit (minimum ${LARGEUR_MIN}x${HAUTEUR_MIN}). Agrandissez la fenêtre."
        return
    fi

    N=$((LIGNES - 1))
    RD=$((COLS - LG))
    H_TACHES=$(( (N - 8) / 2 ))
    H_HISTO=$((N - 8 - H_TACHES))

    cpu_utilisation
    compter_taches

    trame=$(panneau_menu; panneau_systeme; panneau_messages; \
            panneau_taches; panneau_details; panneau_historique)
    printf '\033[?25l%s' "$trame"
}

arreter_tout() {
    local pid nom debut fichier_log statut
    while IFS='|' read -r pid nom debut fichier_log statut; do
        if [ "$(etat_de "$pid" "$statut")" != "TERMINE" ]; then
            kill -TERM "$pid" 2>/dev/null
            kill -CONT "$pid" 2>/dev/null
            ecrire_historique "$pid" "$nom" "ARRETEE (fermeture du gestionnaire)"
        fi
    done < "$FICHIER_TACHES"
}

fin() {
    arreter_tout
    printf '\033[?25h'
    tput rmcup 2>/dev/null
    echo "Au revoir."
}

if ! terminal_ok; then
    echo "Terminal trop petit : minimum ${LARGEUR_MIN}x${HAUTEUR_MIN}."
    exit 1
fi

mkdir -p "$DOSSIER_LOGS"
: > "$FICHIER_TACHES"
: > "$FICHIER_MSG"
touch "$FICHIER_HISTO"

tput smcup
trap fin EXIT
trap 'exit 130' INT

message "Bienvenue dans le gestionnaire de tâches."

while true; do
    synchroniser
    dessiner_ecran
    demander "Votre choix (1-12) : "
    choix="$REPONSE"

    case "$choix" in
        1)  tache_test ;;
        2)  tache_arriere_plan ;;
        3)  afficher_taches ;;
        4)  consulter_etat ;;
        5)  afficher_pid ;;
        6)  demander_arret ;;
        7)  afficher_historique ;;
        8|q|Q) exit 0 ;;
        9)  suspendre_tache ;;
        10) reprendre_tache ;;
        11) forcer_arret ;;
        12) nettoyer_terminees ;;
        *)  erreur "Choix invalide : '$choix'." ;;
    esac
done
