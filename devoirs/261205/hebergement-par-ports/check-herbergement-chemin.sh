#!/usr/bin/env bash
#
# check-herbergement-chemin.sh
# Vérifie l'activité "hébergement par chemin" :
#   http://localhost:9001/site1 => /var/www/html/site1
#   http://localhost:9002/site2 => /var/www/html/site2
#   http://localhost:9003/site3 => /var/www/html/site3
#
# Utilisation : bash check-herbergement-chemin.sh
# Le script ne modifie rien sur le serveur.

APACHE_DIR=/etc/apache2
WEB_DIR=/var/www/html
nb_erreurs=0

ok()     { echo "  [OK]     $1"; }
erreur() { echo "  [ERREUR] $1"; echo "           -> $2"; nb_erreurs=$((nb_erreurs + 1)); }
titre()  { echo; echo "=== $1 ==="; }

# Analyse la configuration active pour un port et un chemin. Affiche :
#   1re ligne : "oui" si un VirtualHost existe pour ce port
#   2e ligne  : le dossier associé au chemin (par Alias, sinon DocumentRoot + chemin)
analyser_vhost() {
    cat "$APACHE_DIR"/conf-enabled/*.conf "$APACHE_DIR"/sites-enabled/*.conf 2>/dev/null |
    awk -v port="$1" -v chemin="$2" '
        function net(s) { gsub(/"/, "", s); sub(/\/$/, "", s); return s }
        { ligne = tolower($0); mot = tolower($1) }
        ligne ~ /^[ \t]*<virtualhost[ \t]/ {
            autre = 1; dans = (ligne ~ (":" port "([ \t>]|$)"))
            if (dans) trouve = "oui"
        }
        ligne ~ /^[ \t]*<\/virtualhost>/ { autre = 0; dans = 0 }
        dans && mot == "documentroot" { racine = net($2) }
        mot == "alias" && net($2) == chemin {
            if (dans) local = net($3); else if (!autre) general = net($3)
        }
        END {
            print (trouve ? trouve : "non")
            if (local) print local
            else if (general) print general
            else if (racine) print racine chemin
        }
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

    titre "$((i + 1)). Site $i (port $port, chemin /site$i)"

    # Configuration Apache
    if grep -qE "^[[:space:]]*Listen[[:space:]]+([^[:space:]]*:)?$port([[:space:]]|$)" \
        "$APACHE_DIR/ports.conf" 2>/dev/null; then
        ok "Apache écoute le port $port (ports.conf)"
    else
        erreur "pas de 'Listen $port' dans ports.conf" "ajoutez 'Listen $port' dans $APACHE_DIR/ports.conf"
    fi

    { read -r vhost; read -r cible; } < <(analyser_vhost "$port" "/site$i")

    if [ "$vhost" = "oui" ]; then
        ok "un VirtualHost actif existe pour le port $port"
    else
        erreur "aucun VirtualHost actif pour le port $port" \
               "créez <VirtualHost *:$port> dans sites-available puis : sudo a2ensite <fichier>"
    fi

    if [ "$vhost" = "oui" ] && [ "$cible" = "$dossier" ]; then
        ok "le chemin /site$i mène à $dossier"
    elif [ "$vhost" = "oui" ]; then
        erreur "le chemin /site$i ne mène pas à $dossier (trouvé : ${cible:-rien})" \
               "dans le VirtualHost : Alias /site$i $dossier"
    fi

    # Fichiers du site
    if [ -f "$dossier/index.html" ] || [ -f "$dossier/index.htm" ]; then
        ok "la page d'accueil existe dans $dossier"
    else
        erreur "pas de index.html (ou index.htm) dans $dossier" "créez le dossier et la page"
    fi

    # Accès à la page
    # --location suit la redirection de /siteN vers /siteN/
    url="http://localhost:$port/site$i"
    reponse=$(curl --silent --location --max-time 5 --noproxy localhost \
                   --write-out '\n%{http_code}' "$url")
    code=${reponse##*$'\n'}
    page=${reponse%$'\n'*}

    if [ "$code" = "200" ]; then
        ok "$url répond (code 200)"
        if echo "$page" | grep -qiE "site[[:space:]]*$i([^0-9]|$)"; then
            ok "la page affichée est bien celle du site $i"
        else
            erreur "la page ne contient pas 'Site $i'" "vérifiez le contenu de la page et le DocumentRoot"
        fi
    elif [ "$code" = "000" ]; then
        erreur "$url ne répond pas" "sudo systemctl restart apache2"
    else
        erreur "$url renvoie le code $code" "consultez /var/log/apache2/error.log"
    fi
done

titre "Résultat"
if [ "$nb_erreurs" -eq 0 ]; then
    echo "  Bravo, les 3 sites sont correctement hébergés par chemin."
    exit 0
else
    echo "  $nb_erreurs erreur(s) à corriger."
    exit 1
fi