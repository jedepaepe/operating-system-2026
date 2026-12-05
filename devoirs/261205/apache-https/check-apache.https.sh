#!/usr/bin/env bash
# Vérification de la configuration HTTPS d'Apache2 (Ubuntu Server, certificat autosigné)
# Usage : sudo bash verif_https.sh
# Le script ne modifie rien : il se contente de lire et de tester.

CRT=/etc/apache2/ssl/apache.crt
KEY=/etc/apache2/ssl/apache.key
CONF=/etc/apache2/sites-available/default-ssl.conf

if [ -t 1 ]; then
    VERT=$'\e[32m'; ROUGE=$'\e[31m'; JAUNE=$'\e[33m'; GRAS=$'\e[1m'; FIN=$'\e[0m'
else
    VERT=''; ROUGE=''; JAUNE=''; GRAS=''; FIN=''
fi

NB_OK=0; NB_KO=0; NB_AVERT=0

titre() { printf '\n%s== %s ==%s\n' "$GRAS" "$1" "$FIN"; }
ok()    { printf '  %s[OK]%s    %s\n' "$VERT" "$FIN" "$1"; NB_OK=$((NB_OK+1)); }
avert() { printf '  %s[AVERT]%s %s\n' "$JAUNE" "$FIN" "$1"; NB_AVERT=$((NB_AVERT+1)); }
ko()    {
    printf '  %s[ECHEC]%s %s\n' "$ROUGE" "$FIN" "$1"; NB_KO=$((NB_KO+1))
    [ -n "$2" ] && printf '          -> %s\n' "$2"
}

if [ "$EUID" -ne 0 ]; then
    echo "Ce script doit être lancé avec sudo : sudo bash $0" >&2
    exit 2
fi

titre "1. Apache2 et module SSL"
if command -v apache2ctl >/dev/null; then
    ok "Apache2 est installé"
else
    ko "Apache2 n'est pas installé" "sudo apt install apache2"
    exit 1
fi

for outil in openssl curl ss; do
    command -v "$outil" >/dev/null || { echo "Outil manquant : $outil" >&2; exit 2; }
done

if systemctl is-active --quiet apache2; then
    ok "Le service apache2 est actif"
else
    ko "Le service apache2 n'est pas actif" "sudo systemctl restart apache2"
fi

if a2query -q -m ssl; then
    ok "Le module ssl est activé"
else
    ko "Le module ssl n'est pas activé" "sudo a2enmod ssl && sudo systemctl restart apache2"
fi

titre "2. Certificat et clé privée"
if [ -s "$CRT" ] && openssl x509 -in "$CRT" -noout 2>/dev/null; then
    ok "Certificat présent et lisible : $CRT"

    if openssl x509 -in "$CRT" -noout -checkend 0 >/dev/null; then
        ok "Certificat non expiré ($(openssl x509 -in "$CRT" -noout -enddate | cut -d= -f2))"
    else
        ko "Le certificat est expiré" "Recréer le certificat avec openssl req -x509"
    fi

    SAN=$(openssl x509 -in "$CRT" -noout -ext subjectAltName 2>/dev/null)
    if grep -Eq 'DNS:localhost(,|[[:space:]]|$)' <<<"$SAN"; then
        ok "Le SAN contient DNS:localhost"
    else
        ko "Le SAN ne contient pas DNS:localhost" \
           "Recréer le certificat avec -addext \"subjectAltName=DNS:localhost,IP:127.0.0.1\""
    fi
    if grep -Eq 'IP Address:127\.0\.0\.1(,|[[:space:]]|$)' <<<"$SAN"; then
        ok "Le SAN contient IP:127.0.0.1"
    else
        ko "Le SAN ne contient pas IP:127.0.0.1" \
           "Recréer le certificat avec -addext \"subjectAltName=DNS:localhost,IP:127.0.0.1\""
    fi
else
    ko "Certificat absent ou invalide : $CRT" "Créer le certificat avec openssl req -x509"
fi

if [ -s "$KEY" ] && openssl pkey -in "$KEY" -noout -passin pass: 2>/dev/null; then
    ok "Clé privée présente et non chiffrée : $KEY"

    DROITS=$(stat -L -c '%a' "$KEY")
    # La clé ne doit donner aucun droit aux "autres"
    if [ $(( 8#$DROITS & 7 )) -eq 0 ]; then
        ok "Clé privée protégée (droits $DROITS)"
    else
        ko "La clé privée est accessible à tous (droits $DROITS)" "sudo chmod 600 $KEY"
    fi

    PUB_CRT=$(openssl x509 -in "$CRT" -noout -pubkey 2>/dev/null)
    PUB_KEY=$(openssl pkey -in "$KEY" -pubout -passin pass: 2>/dev/null)
    if [ -n "$PUB_CRT" ] && [ "$PUB_CRT" = "$PUB_KEY" ]; then
        ok "La clé privée correspond au certificat"
    else
        ko "La clé privée ne correspond pas au certificat" "Régénérer les deux fichiers ensemble"
    fi
else
    ko "Clé privée absente, invalide ou chiffrée : $KEY" "Créer la clé avec les options -nodes et -keyout"
fi

titre "3. Configuration du site HTTPS"
# verif_directive NOM VALEUR_ATTENDUE (les lignes en commentaire sont ignorées)
verif_directive() {
    local valeur
    valeur=$(awk -v d="${1,,}" 'tolower($1)==d {v=$2} END {gsub(/"/,"",v); print v}' "$CONF")
    if [ "$valeur" = "$2" ]; then
        ok "$1 $2"
    else
        ko "$1 vaut '${valeur:-(absente)}'" "Dans $CONF : $1 $2"
    fi
}

if [ -f "$CONF" ]; then
    verif_directive SSLEngine on
    verif_directive SSLCertificateFile "$CRT"
    verif_directive SSLCertificateKeyFile "$KEY"
else
    ko "Fichier absent : $CONF"
fi

if a2query -q -s default-ssl; then
    ok "Le site default-ssl est activé"
else
    ko "Le site default-ssl n'est pas activé" "sudo a2ensite default-ssl && sudo systemctl restart apache2"
fi

if SORTIE=$(apache2ctl configtest 2>&1); then
    ok "apache2ctl configtest : syntaxe correcte"
else
    ko "apache2ctl configtest signale une erreur" "$SORTIE"
fi

titre "4. Fonctionnement"
for port in 80 443; do
    if ss -ltnpH "sport = :$port" | grep -q 'apache2'; then
        ok "Apache écoute sur le port $port"
    else
        ko "Apache n'écoute pas sur le port $port" "Vérifier /etc/apache2/ports.conf puis redémarrer Apache"
    fi
done

CODE=$(curl -ks --noproxy '*' --max-time 5 -o /dev/null -w '%{http_code}' https://localhost/)
if [[ $CODE =~ ^[23] ]]; then
    ok "https://localhost répond (code HTTP $CODE)"
else
    ko "https://localhost ne répond pas correctement (code $CODE)" "Consulter /var/log/apache2/error.log"
fi

# Le certificat réellement envoyé par Apache est-il celui du fichier ?
EMP_SERVI=$(timeout 5 openssl s_client -connect localhost:443 -servername localhost </dev/null 2>/dev/null \
            | openssl x509 -noout -fingerprint -sha256 2>/dev/null)
EMP_FICHIER=$(openssl x509 -in "$CRT" -noout -fingerprint -sha256 2>/dev/null)
if [ -n "$EMP_SERVI" ] && [ "$EMP_SERVI" = "$EMP_FICHIER" ]; then
    ok "Apache présente bien le certificat $CRT"
else
    ko "Apache ne présente pas le certificat $CRT" "Vérifier la configuration puis redémarrer Apache"
fi

# En désignant le certificat comme autorité de confiance, on teste la correspondance du nom (SAN)
for url in https://localhost/ https://127.0.0.1/; do
    if curl -s --noproxy '*' --max-time 5 --cacert "$CRT" -o /dev/null "$url"; then
        ok "Le nom demandé correspond au certificat : $url"
    else
        ko "Validation du certificat impossible pour $url" "Vérifier le SAN et redémarrer Apache"
    fi
done

if command -v ufw >/dev/null; then
    ETAT_UFW=$(LC_ALL=C ufw status 2>/dev/null)
    if grep -q '^Status: active' <<<"$ETAT_UFW" \
       && ! grep -Eq '^(443(/tcp)?|Apache Full|Apache Secure)[[:space:]].*ALLOW' <<<"$ETAT_UFW"; then
        avert "Le pare-feu ufw est actif et aucune règle évidente n'ouvre le port 443 (sudo ufw allow 443/tcp)"
    fi
fi

titre "Résumé"
printf '  Réussis : %d   Échecs : %d   Avertissements : %d\n' "$NB_OK" "$NB_KO" "$NB_AVERT"
cat <<'EOF'

  À vérifier depuis Windows (impossible à tester depuis la VM) :
    - redirection VirtualBox NAT : hôte 8443 -> VM 443
    - navigateur : https://localhost:8443
  L'avertissement du navigateur est normal : le certificat est autosigné.
EOF

[ "$NB_KO" -eq 0 ]