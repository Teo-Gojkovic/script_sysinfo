#!/bin/bash
# =============================================================================
# check_stack.sh — Vérification complète de l'environnement serveur
# Usage : sudo bash check_stack.sh
# =============================================================================

# --- Couleurs ---
RED='\033[0;31m'
GREEN='\033[0;32m'
RESET='\033[0m'

OK="${GREEN}[  OK  ]${RESET}"
FAIL="${RED}[ FAIL ]${RESET}"
WARN="[ WARN ]"
INFO="[ INFO ]"

# --- Header ---
print_header() {
    echo ""
    echo "  ============================================================"
    echo "  $1"
    echo "  ============================================================"
}

print_section() {
    echo ""
    echo "  >> $1"
    echo "  ------------------------------------------------------------"
}

check_service() {
    local name=$1
    if systemctl is-active --quiet "$name" 2>/dev/null; then
        echo -e "  $OK Service $name → actif"
    else
        echo -e "  $FAIL Service $name → inactif ou absent"
    fi
    if systemctl is-enabled --quiet "$name" 2>/dev/null; then
        echo -e "  $OK Service $name → activé au démarrage"
    else
        echo -e "  $WARN Service $name → NON activé au démarrage"
    fi
}

check_port() {
    local port=$1
    local label=$2
    if ss -tuln 2>/dev/null | grep -q ":${port} "; then
        echo -e "  $OK Port $port ouvert ($label)"
    else
        echo -e "  $FAIL Port $port fermé ($label)"
    fi
}

check_pkg() {
    local pkg=$1
    if dpkg -l "$pkg" 2>/dev/null | grep -q "^ii"; then
        local ver
        ver=$(dpkg -l "$pkg" 2>/dev/null | grep "^ii" | awk '{print $3}' | cut -d':' -f2)
        echo -e "  $OK Paquet $pkg installé ($ver)"
    else
        echo -e "  $FAIL Paquet $pkg NON installé"
    fi
}

check_file() {
    local f=$1
    local label=$2
    if [ -f "$f" ]; then
        echo -e "  $OK Fichier $label existe → $f"
    else
        echo -e "  $FAIL Fichier $label ABSENT → $f"
    fi
}

check_dir() {
    local d=$1
    local label=$2
    if [ -d "$d" ]; then
        echo -e "  $OK Dossier $label existe → $d"
    else
        echo -e "  $FAIL Dossier $label ABSENT → $d"
    fi
}

# =============================================================================
clear
echo ""
echo "  -- system diagnostic --"
echo "  host: $(hostname) | ip: $(hostname -I | awk '{print $1}') | user: $(whoami) | $(date '+%d/%m/%Y %H:%M:%S')"
echo ""

# =============================================================================
print_header "1. LINUX — SYSTÈME"
# =============================================================================

print_section "Système"
echo -e "  $INFO OS       : $(lsb_release -d 2>/dev/null | cut -f2 || cat /etc/os-release | grep PRETTY | cut -d= -f2 | tr -d '"')"
echo -e "  $INFO Kernel   : $(uname -r)"
echo -e "  $INFO Uptime   : $(uptime -p)"
echo -e "  $INFO RAM dispo: $(free -h | awk '/^Mem:/ {print $7}') / $(free -h | awk '/^Mem:/ {print $2}')"
echo -e "  $INFO Disque / : $(df -h / | awk 'NR==2 {print $4}') libre sur $(df -h / | awk 'NR==2 {print $2}')"

print_section "Utilisateurs système"
echo -e "  $INFO Utilisateurs avec shell bash/sh :"
while IFS=: read -r user _ uid _ _ home shell; do
    if [[ "$shell" == */bash ]] || [[ "$shell" == */sh ]]; then
        if [ "$uid" -ge 1000 ] 2>/dev/null || [ "$user" == "root" ]; then
            echo -e "    → $user (uid=$uid, home=$home)"
        fi
    fi
done < /etc/passwd

print_section "Groupes sudo"
echo -e "  $INFO Membres du groupe sudo :"
getent group sudo 2>/dev/null | cut -d: -f4 | tr ',' '\n' | while read u; do
    [ -n "$u" ] && echo -e "    → $u"
done

print_section "Droits fichiers sensibles"
for f in /etc/passwd /etc/shadow /etc/sudoers /var/www/html; do
    if [ -e "$f" ]; then
        perms=$(stat -c "%a %U:%G" "$f")
        echo -e "  $INFO $f → $perms"
    fi
done

# =============================================================================
print_header "2. RÉSEAU — PORTS — FIREWALL"
# =============================================================================

print_section "Interfaces réseau"
ip -brief addr show 2>/dev/null | while read iface state addr rest; do
    echo -e "  $INFO $iface [$state] → $addr"
done

print_section "Ports en écoute (services principaux)"
check_port 22   "SSH"
check_port 80   "HTTP Apache2"
check_port 443  "HTTPS Apache2"
check_port 3306 "MySQL"
check_port 1883 "MQTT Mosquitto (non chiffré)"
check_port 8883 "MQTT Mosquitto (TLS)"

print_section "Tous les ports TCP/UDP en écoute"
echo -e "  $INFO Liste complète :"
ss -tuln 2>/dev/null | grep LISTEN | awk '{print "    →", $5}' | sort -u

print_section "Firewall UFW"
if command -v ufw &>/dev/null; then
    ufw_status=$(ufw status 2>/dev/null | head -1)
    echo -e "  $INFO UFW status : $ufw_status"
    if ufw status 2>/dev/null | grep -q "active"; then
        echo -e "  $INFO Règles actives :"
        ufw status numbered 2>/dev/null | grep -E "^\[" | while read line; do
            echo -e "    $line"
        done
    else
        echo -e "  $WARN UFW inactif — aucun filtrage en place"
    fi
else
    echo -e "  $FAIL UFW non installé"
fi

# =============================================================================
print_header "3. SERVICES INSTALLÉS"
# =============================================================================

print_section "Apache2 (Web)"
check_pkg "apache2"
check_service "apache2"
if command -v apache2 &>/dev/null; then
    echo -e "  $INFO Version : $(apache2 -v 2>/dev/null | head -1 | cut -d/ -f2 | cut -d' ' -f1)"
fi

print_section "PHP"
if command -v php &>/dev/null; then
    echo -e "  $OK PHP installé — version : $(php -v 2>/dev/null | head -1 | awk '{print $2}')"
else
    echo -e "  $FAIL PHP NON installé"
fi
for mod in php libapache2-mod-php; do
    check_pkg "$mod" 2>/dev/null || true
done

print_section "MySQL"
check_pkg "mysql-server"
check_service "mysql"
if command -v mysql &>/dev/null; then
    echo -e "  $INFO Version : $(mysql --version 2>/dev/null | awk '{print $3}')"
fi

print_section "MQTT Mosquitto"
check_pkg "mosquitto"
check_pkg "mosquitto-clients"
check_service "mosquitto"
if command -v mosquitto &>/dev/null; then
    echo -e "  $INFO Version : $(mosquitto -v 2>&1 | head -1 | awk '{print $3}')"
fi

print_section "Outils réseau"
for tool in curl wget net-tools openssh-server ufw; do
    check_pkg "$tool"
done

# =============================================================================
print_header "4. CONFIGURATION APACHE2"
# =============================================================================

print_section "Sites activés"
if [ -d /etc/apache2/sites-enabled ]; then
    for site in /etc/apache2/sites-enabled/*.conf; do
        [ -f "$site" ] && echo -e "  $OK $(basename $site)"
    done
    [ -z "$(ls /etc/apache2/sites-enabled/*.conf 2>/dev/null)" ] && echo -e "  $WARN Aucun site activé"
else
    echo -e "  $FAIL /etc/apache2/sites-enabled absent"
fi

print_section "Modules Apache activés"
if command -v apache2ctl &>/dev/null; then
    echo -e "  $INFO Modules : $(apache2ctl -M 2>/dev/null | grep -v "^Loaded" | tr '\n' ' ' | head -c 200)..."
fi

print_section "DocumentRoot et fichiers web"
check_dir "/var/www/html" "DocumentRoot"
if [ -d /var/www/html ]; then
    echo -e "  $INFO Contenu de /var/www/html :"
    ls /var/www/html 2>/dev/null | while read f; do
        echo -e "    → $f"
    done
fi

print_section "VirtualHosts configurés"
if [ -d /etc/apache2/sites-available ]; then
    for conf in /etc/apache2/sites-available/*.conf; do
        [ -f "$conf" ] || continue
        sn=$(grep -i ServerName "$conf" 2>/dev/null | head -1 | awk '{print $2}')
        dr=$(grep -i DocumentRoot "$conf" 2>/dev/null | head -1 | awk '{print $2}')
        echo -e "  $INFO $(basename $conf) → ServerName: $sn | DocumentRoot: $dr"
    done
fi

print_section "/etc/hosts — résolution locale"
grep -v "^#\|^$" /etc/hosts 2>/dev/null | while read line; do
    echo -e "  $INFO $line"
done

# =============================================================================
print_header "5. CONFIGURATION MYSQL"
# =============================================================================

print_section "Bases de données"
if command -v mysql &>/dev/null; then
    if mysql -u root -e "SHOW DATABASES;" 2>/dev/null | grep -v "^Database\|information_schema\|performance_schema\|sys" | while read db; do
        echo -e "  $OK Base : $db"
    done; then
        true
    else
        echo -e "  $WARN Connexion root sans mot de passe impossible (normal si sécurisé)"
        echo -e "  $INFO Essai via socket auth..."
        sudo mysql -e "SHOW DATABASES;" 2>/dev/null | grep -v "^Database\|information_schema\|performance_schema\|sys" | while read db; do
            echo -e "  $OK Base : $db"
        done || echo -e "  $WARN Impossible de lister les bases (droits insuffisants)"
    fi
fi

print_section "Utilisateurs MySQL"
if command -v mysql &>/dev/null; then
    sudo mysql -e "SELECT user, host, plugin FROM mysql.user;" 2>/dev/null | \
    grep -v "^user\|mysql.sys\|mysql.infoschema\|mysql.session" | \
    while read user host plugin rest; do
        echo -e "  $INFO User: $user@${host} (auth: $plugin)"
    done || echo -e "  $WARN Impossible de lister les users MySQL"
fi

# =============================================================================
print_header "6. CONFIGURATION MOSQUITTO"
# =============================================================================

print_section "Fichiers de configuration"
check_file "/etc/mosquitto/mosquitto.conf" "mosquitto.conf principal"
check_file "/etc/mosquitto/passwd"         "fichier de mots de passe"

print_section "Contenu de mosquitto.conf"
if [ -f /etc/mosquitto/mosquitto.conf ]; then
    grep -v "^#\|^$" /etc/mosquitto/mosquitto.conf 2>/dev/null | while read line; do
        echo -e "  $INFO $line"
    done
fi

print_section "Fichiers conf.d"
if [ -d /etc/mosquitto/conf.d ]; then
    for f in /etc/mosquitto/conf.d/*.conf; do
        [ -f "$f" ] || continue
        echo -e "  $INFO $(basename $f) :"
        grep -v "^#\|^$" "$f" 2>/dev/null | while read line; do
            echo -e "      $line"
        done
    done
fi

print_section "Test connexion MQTT locale"
if command -v mosquitto_pub &>/dev/null && command -v mosquitto_sub &>/dev/null; then
    timeout 2 mosquitto_pub -h localhost -t "stack/test" -m "OK" 2>/dev/null
    if [ $? -eq 0 ]; then
        echo -e "  $OK mosquitto_pub fonctionne (sans auth)"
    else
        echo -e "  $WARN mosquitto_pub échoue sans auth (normal si auth activée)"
    fi
else
    echo -e "  $WARN mosquitto-clients non installé — test impossible"
fi

# =============================================================================
print_header "7. STACK COMPLÈTE — RÉSUMÉ"
# =============================================================================

echo ""
echo -e "  Architecture : Capteurs → M5Stack → MQTT → Linux → MySQL → PHP"
echo ""

declare -A checks
checks["Apache2"]="apache2"
checks["PHP"]="php"
checks["MySQL"]="mysql"
checks["Mosquitto"]="mosquitto"
checks["SSH"]="ssh"
checks["UFW"]="ufw"

for label in "Apache2" "PHP" "MySQL" "Mosquitto" "SSH" "UFW"; do
    cmd="${checks[$label]}"
    if command -v "$cmd" &>/dev/null || dpkg -l "${cmd}-server" 2>/dev/null | grep -q "^ii" || dpkg -l "$cmd" 2>/dev/null | grep -q "^ii"; then
        echo -e "  $OK $label"
    else
        echo -e "  $FAIL $label — non installé"
    fi
done

echo ""
echo -e "  $INFO Ports ouverts :"
for p in "22:SSH" "80:HTTP" "1883:MQTT"; do
    port=$(echo $p | cut -d: -f1)
    name=$(echo $p | cut -d: -f2)
    if ss -tuln 2>/dev/null | grep -q ":${port} "; then
        echo -e "  $OK $port/$name"
    else
        echo -e "  $FAIL $port/$name fermé"
    fi
done

# =============================================================================
print_header "8. INSTALLATION DU MOTD"
# =============================================================================

print_section "Génération du Message Of The Day"

# Désactiver les MOTD par défaut d'Ubuntu (souvent verbeux et inutiles)
if [ -d /etc/update-motd.d ]; then
    echo -e "  $INFO Désactivation des scripts MOTD Ubuntu par défaut..."
    chmod -x /etc/update-motd.d/* 2>/dev/null && echo -e "  $OK Scripts MOTD Ubuntu désactivés"
fi

# Créer le script MOTD dynamique
MOTD_SCRIPT="/etc/update-motd.d/99-stack-status"

cat > "$MOTD_SCRIPT" << 'MOTD_EOF'
#!/bin/bash
# motd — server status

G='\033[0;32m' R='\033[0;31m' W='\033[0m'

s() { systemctl is-active --quiet "$1" 2>/dev/null && echo -e "${G}up${W}" || echo -e "${R}down${W}"; }
p() { ss -tuln 2>/dev/null | grep -q ":$1 " && echo -e "${G}open${W}" || echo -e "${R}closed${W}"; }

IP=$(hostname -I | awk '{print $1}')
RAM=$(free -h | awk '/^Mem:/{print $3"/"$2}')
DISK=$(df -h / | awk 'NR==2{print $4" free"}')
UFW_ST="inactive"; command -v ufw &>/dev/null && ufw status 2>/dev/null | grep -q "active" && UFW_ST="active"
MQTT_AUTH="no"; ([ -f /etc/mosquitto/passwd ] || grep -rq "allow_anonymous false" /etc/mosquitto/ 2>/dev/null) && MQTT_AUTH="yes"
SITES=$(ls /etc/apache2/sites-enabled/*.conf 2>/dev/null | wc -l)

echo ""
echo "  $(hostname) | $IP | $(date '+%d/%m/%Y %H:%M') | up $(uptime -p | sed 's/up //')"
echo "  ram: $RAM  disk: $DISK  sessions: $(who | wc -l)"
echo ""
printf "  apache2 %-8s  mysql %-8s  mosquitto %-8s  ssh %-8s\n" "$(s apache2)" "$(s mysql)" "$(s mosquitto)" "$(s ssh)"
printf "  :22 %-10s  :80 %-10s  :1883 %-10s  :3306 %-10s\n"    "$(p 22)"      "$(p 80)"     "$(p 1883)"       "$(p 3306)"
echo ""
printf "  ufw: %-10s  mqtt-auth: %-6s  apache-sites: %s\n" "$UFW_ST" "$MQTT_AUTH" "$SITES"
echo ""
MOTD_EOF

chmod +x "$MOTD_SCRIPT"
echo -e "  $OK MOTD installé → $MOTD_SCRIPT"

# Activer le MOTD dynamique si nécessaire
if [ -f /etc/pam.d/sshd ]; then
    if grep -q "pam_motd" /etc/pam.d/sshd; then
        echo -e "  $OK PAM MOTD déjà activé dans sshd"
    else
        echo -e "  $WARN PAM MOTD non configuré dans /etc/pam.d/sshd"
    fi
fi

# Désactiver le motd Ubuntu "news" (souvent intrusif)
if [ -f /etc/default/motd-news ]; then
    sed -i 's/ENABLED=1/ENABLED=0/' /etc/default/motd-news 2>/dev/null
    echo -e "  $OK motd-news Ubuntu désactivé"
fi

print_section "Aperçu du MOTD installé"
echo -e "  $INFO Le MOTD s'affichera à chaque connexion SSH."
echo -e "  $INFO Pour le tester maintenant :"
echo -e "    sudo run-parts /etc/update-motd.d/"
echo ""
echo -e "  $INFO Pour le modifier : sudo nano $MOTD_SCRIPT"

# =============================================================================
echo ""
echo "  -- done: $(date '+%H:%M:%S') --"
echo ""
