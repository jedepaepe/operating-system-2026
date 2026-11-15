#!/usr/bin/env bash
# Vérifie l'installation d'Apache2 sur Ubuntu :
#   1. le paquet apache2 est installé
#   2. le service apache2 tourne (et est activé au démarrage)
#   3. le site par défaut répond sur le port 80

OK=0
KO=0
cote=0

reussi() { echo "  [OK] $1"; OK=$((OK + 1)); }
echec()  { echo "  [KO] $1"; KO=$((KO + 1)); }

echo "=== 1. Installation du paquet apache2 ==="
if dpkg -s apache2 2>/dev/null | grep -q "^Status: install ok installed"; then
    version=$(dpkg-query -W -f='${Version}' apache2)
    reussi "apache2 est installé (version $version)"
    cote=$((cote + 10))
else
    echec "apache2 n'est pas installé (sudo apt install apache2)"
fi

echo "=== 2. Service apache2 ==="
if systemctl is-active --quiet apache2; then
    reussi "le service apache2 est actif"
    cote=$((cote + 5))
else
    echec "le service apache2 ne tourne pas (sudo systemctl start apache2)"
fi

if systemctl is-enabled --quiet apache2 2>/dev/null; then
    reussi "le service apache2 est activé au démarrage"
    cote=$((cote + 5))
else
    echec "le service apache2 n'est pas activé au démarrage (sudo systemctl enable apache2)"
fi

echo "=== 3. Site web par défaut sur le port 80 ==="
if ss -ltn 2>/dev/null | grep -qE '[:.]80\s'; then
    reussi "un processus écoute sur le port 80"
else
    echec "aucun processus n'écoute sur le port 80"
fi

if command -v curl >/dev/null 2>&1; then
    code=$(curl -s -o /tmp/apache_test_page.html -w '%{http_code}' --max-time 5 http://localhost:80/)
    if [ "$code" = "200" ]; then
        reussi "http://localhost:80/ répond avec le code HTTP 200"
        if grep -qi "Apache2 Default Page\|It works" /tmp/apache_test_page.html; then
            reussi "la page par défaut d'Apache2 est servie"
            cote=$((cote + 10))
        else
            echec "la page reçue n'est pas la page par défaut d'Apache2"
            cote=$((cote + 3))
        fi
    else
        echec "http://localhost:80/ ne répond pas correctement (code HTTP : ${code:-aucun})"
    fi
    rm -f /tmp/apache_test_page.html
else
    echec "curl n'est pas installé, test HTTP impossible (sudo apt install curl)"
fi

echo
echo "=== Résultat : $OK test(s) réussi(s), $KO échec(s) ==="
echo "Cote finale: $cote/30"
[ "$KO" -eq 0 ]
