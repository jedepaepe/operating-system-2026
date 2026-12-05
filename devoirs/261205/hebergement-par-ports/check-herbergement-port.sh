#!/usr/bin/env bash
#
# check-herbergement-port.sh
# Vérifie l'activité "hébergement par port" :
#   http://localhost:9001 => /var/www/html/site1
#   http://localhost:9002 => /var/www/html/site2
#   http://localhost:9003 => /var/www/html/site3
#
# Utilisation : bash check-herbergement-port.sh
# Le script ne modifie rien sur le serveur.

APACHE_DIR=/etc/apache2
WEB_DIR=/var/www/html
nb_erreurs=0

ok()     { echo "  [OK]     $1"; }
erreur() { echo "  [ERREUR] $1"; echo "           -> $2"; nb_erreurs=$((nb_erreurs + 1)); }
titre()  { echo; echo "=== $1 ==="; }

# Affiche le DocumentRoot du VirtualHost actif pour le port donné

document_root() {
    cat "$APACHE_DIR"/sites-enabled/*.conf 2>/dev/null | awk -v port="$1" '
        { ligne = tolower($0) }
        ligne ~ /^[ \t]*<virtualhost[ \t]/    { dans = (ligne ~ (":" port "([ \t>]|$)")) }
        ligne ~ /^[ \t]*<\/virtualhost>/      { dans = 0 }
        dans && tolower($1) == "documentroot" { gsub(/"/, "", $2); sub(/\/$/, "", $2); print $2; exit }
    '
}

titre "1. Serveur Apache"

if command -v apache2ctl >/dev/null 2>&1; then
    ok "Apache est installé"
else
    erreur "Apache n'est pas installé" "sudo apt install apache2"
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    erreur "curl n'est pas installé" "sudo apt install curl"
    exit 1
fi

if systemctl is-active --quiet apache2 2>/dev/null; then
    ok "le service apache2 est démarré"
else
    erreur "le service apache2 n'est pas démarré" "sudo systemctl start apache2"
fi

if apache2ctl configtest >/dev/null 2>&1; then
    ok "la syntaxe de la configuration est correcte"
else
    erreur "la configuration contient une erreur" "sudo apache2ctl configtest"
fi

for i in 1 2 3; do
    port=$((9000 + i))
    dossier="$WEB_DIR/site$i"

    titre "$((i + 1)). Site $i (port $port)"

    # Configuration Apache
    if grep -qE "^[[:space:]]*Listen[[:space:]]+([^[:space:]]*:)?$port([[:space:]]|$)" \
        "$APACHE_DIR/ports.conf" 2>/dev/null; then
        ok "Apache écoute le port $port (ports.conf)"
    else
        erreur "pas de 'Listen $port' dans ports.conf" "ajoutez 'Listen $port' dans $APACHE_DIR/ports.conf"
    fi

    racine=$(document_root "$port")
    if [ "$racine" = "$dossier" ]; then
        ok "le VirtualHost du port $port utilise $dossier"
    elif [ -z "$racine" ]; then
        erreur "aucun VirtualHost actif avec un DocumentRoot pour le port $port" \
               "créez <VirtualHost *:$port> dans sites-available puis : sudo a2ensite <fichier>"
    else
        erreur "le port $port utilise $racine au lieu de $dossier" "corrigez le DocumentRoot"
    fi

    # Fichiers du site
    if [ -f "$dossier/index.html" ] || [ -f "$dossier/index.htm" ]; then
        ok "la page d'accueil existe dans $dossier"
    else
        erreur "pas de index.html (ou index.htm) dans $dossier" "créez le dossier et la page"
    fi

    # Accès à la page
    reponse=$(curl --silent --max-time 5 --noproxy localhost \
                   --write-out '\n%{http_code}' "http://localhost:$port/")
    code=${reponse##*$'\n'}
    page=${reponse%$'\n'*}

    if [ "$code" = "200" ]; then
        ok "http://localhost:$port répond (code 200)"
        if echo "$page" | grep -qiE "site[[:space:]]*$i([^0-9]|$)"; then
            ok "la page affichée est bien celle du site $i"
        else
            erreur "la page ne contient pas 'Site $i'" "vérifiez le contenu de la page et le DocumentRoot"
        fi
    elif [ "$code" = "000" ]; then
        erreur "http://localhost:$port ne répond pas" "sudo systemctl restart apache2"
    else
        erreur "http://localhost:$port renvoie le code $code" "consultez /var/log/apache2/error.log"
    fi
done

titre "Résultat"
if [ "$nb_erreurs" -eq 0 ]; then
    echo "  Bravo, les 3 sites sont correctement hébergés par port."
    exit 0
else
    echo "  $nb_erreurs erreur(s) à corriger."
    exit 1
fi