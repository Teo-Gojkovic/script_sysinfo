# check_stack.sh

`check_stack.sh` est un script de diagnostic système complet pour un environnement serveur Linux. Il vérifie l'état des services, des ports, de la configuration réseau, de la base de données et du broker MQTT. Il installe également un MOTD dynamique affiché à chaque connexion SSH.

## Sommaire

- [Ce que ça vérifie](#ce-que-ça-vérifie)
- [Format de sortie](#format-de-sortie)
- [Utilisation](#utilisation)
- [MOTD](#motd)
- [Stack couverte](#stack-couverte)
- [Prérequis](#prérequis)

---

## Ce que ça vérifie

| Section | Détails |
|---|---|
| **1. Linux — Système** | OS, kernel, uptime, RAM, disque, utilisateurs, groupe sudo, permissions fichiers |
| **2. Réseau — Ports — Firewall** | Interfaces réseau, ports en écoute, tous les sockets actifs, règles UFW |
| **3. Services installés** | Apache2, PHP, MySQL, Mosquitto, SSH — présence du paquet + statut du service |
| **4. Configuration Apache2** | Sites activés, modules, contenu du DocumentRoot, VirtualHosts, `/etc/hosts` |
| **5. Configuration MySQL** | Bases de données, utilisateurs et plugins d'authentification |
| **6. Configuration Mosquitto** | Fichiers de config, entrées `conf.d`, présence du fichier passwd, test publish anonyme |
| **7. Résumé stack** | Bilan rapide OK/FAIL de tous les services + ports critiques (22, 80, 1883) |
| **8. Installation MOTD** | Installe un bandeau de statut dynamique affiché à chaque connexion SSH |

---

## Format de sortie

```
  [  OK  ]   vert   — service actif / paquet installé / port ouvert
  [ FAIL ]   rouge  — service inactif / paquet absent / port fermé
  [ WARN ]          — avertissement non bloquant
  [ INFO ]          — ligne d'information neutre
```

---

## Utilisation

```bash
# Cloner le repo
git clone https://github.com/<your-username>/check-stack.git
cd check-stack

# Rendre exécutable
chmod +x check_stack.sh

# Lancer en root
sudo ./check_stack.sh
```

Depuis une machine distante via SSH :

```bash
# Copier le script sur la VM
scp check_stack.sh user@<IP_VM>:~/

# Se connecter et lancer
ssh user@<IP_VM>
chmod +x check_stack.sh && sudo ./check_stack.sh
```

---

## MOTD

Le script installe automatiquement un MOTD minimaliste dans `/etc/update-motd.d/99-stack-status`.
Il remplace le MOTD par défaut d'Ubuntu par un bandeau de statut compact affiché à chaque connexion SSH.

```
  hostname | 192.168.1.42 | 07/05/2026 14:32 | up 2 hours
  ram: 1.2G/4.0G  disk: 18G free  sessions: 1

  apache2 up        mysql up        mosquitto up      ssh up
  :22 open          :80 open        :1883 open        :3306 open

  ufw: active       mqtt-auth: yes  apache-sites: 2
```

Pour tester le MOTD sans se déconnecter :

```bash
sudo run-parts /etc/update-motd.d/
```

Pour le modifier :

```bash
sudo nano /etc/update-motd.d/99-stack-status
```

---

## Stack couverte

```
Capteurs → M5Stack → MQTT → Serveur Linux → MySQL → Dashboard PHP
```

| Composant | Rôle |
|---|---|
| Apache2 | Serveur web — sert le dashboard PHP |
| PHP + PDO | Backend — interroge MySQL et affiche les données |
| MySQL | Base de données — stocke les mesures des capteurs |
| Mosquitto | Broker MQTT — reçoit les messages du M5Stack |
| UFW | Firewall — contrôle l'accès aux ports 22 / 80 / 1883 |
| SSH | Administration distante |

---

## Prérequis

- Ubuntu / Debian
- Droits `sudo` requis
- Testé sur Ubuntu 22.04 LTS

---

## Licence : MIT

---

## Auteur
[![Teo GOJKOVIC](https://img.shields.io/badge/Teo_GOJKOVIC-222e45?style=for-the-badge&logo=github&logoColor=white)](https://github.com/Teo-Gojkovic)
