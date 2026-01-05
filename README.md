# Stack OSINT Investigation

Stack Docker pour investigations OSINT - Police Judiciaire Fédérale

## 📦 Composants

| Service | Port | Description |
|---------|------|-------------|
| **DFIR-IRIS** | 8443 (HTTPS) | Gestion de cas d'enquête |
| **Seekr** | 8569 | OSINT toolkit + prise de notes |
| **n8n** | 5678 | Automatisation des workflows |
| **OSINT Tools** | - | Container CLI avec les outils |

## 🚀 Installation

```bash
# Sur ton serveur Hetzner
cd /opt
git clone <repo> osint  # ou copier les fichiers
cd osint
chmod +x install.sh
./install.sh
```

Ou manuellement:

```bash
mkdir -p /opt/osint
cd /opt/osint
# Copier tous les fichiers
docker compose up -d
```

## 🔑 Accès

### DFIR-IRIS (Gestion de cas)
- **URL**: `https://<IP>:8443`
- **Login**: `administrator`
- **Password**: `docker logs iris-app 2>&1 | grep -i password`

### Seekr (OSINT Toolkit)
- **URL**: `http://<IP>:8569/web/`
- Pas d'authentification par défaut

### n8n (Automation)
- **URL**: `http://<IP>:5678`
- **Login**: voir `.env` (N8N_USER)
- **Password**: voir `.env` (N8N_PASSWORD)

## 🔄 Workflows n8n

### Import des workflows
1. Aller dans n8n → Workflows → Import
2. Importer les fichiers de `/opt/osint/n8n-workflows/`

### Webhooks disponibles

**Scan Username:**
```bash
curl -X POST http://<IP>:5678/webhook/scan-username \
  -H "Content-Type: application/json" \
  -d '{"username": "darktrader92"}'
```

**Scan Email:**
```bash
curl -X POST http://<IP>:5678/webhook/scan-email \
  -H "Content-Type: application/json" \
  -d '{"email": "suspect@gmail.com"}'
```

**Scan Téléphone:**
```bash
curl -X POST http://<IP>:5678/webhook/scan-phone \
  -H "Content-Type: application/json" \
  -d '{"phone": "+32470123456"}'
```

**Scan Complet (cible):**
```bash
curl -X POST http://<IP>:5678/webhook/scan-target \
  -H "Content-Type: application/json" \
  -d '{
    "target_name": "Suspect X",
    "case_id": "CASE-2025-001",
    "username": "darktrader92",
    "email": "suspect@gmail.com",
    "phone": "+32470123456"
  }'
```

## 🛠️ Outils CLI

### Accès au container
```bash
docker exec -it osint-tools bash
```

### Outils disponibles
| Outil | Usage |
|-------|-------|
| `blackbird` | `blackbird -u <username>` |
| `maigret` | `maigret <username>` |
| `sherlock` | `sherlock <username>` |
| `holehe` | `holehe <email>` |
| `phoneinfoga` | `phoneinfoga scan -n <phone>` |
| `ignorant` | `ignorant <phone>` |
| `socialscan` | `socialscan <username>` |

### Scripts rapides
```bash
# Dans le container osint-tools
/scripts/scan-username.sh darktrader92
/scripts/scan-email.sh suspect@gmail.com
/scripts/scan-phone.sh +32470123456
```

## 📂 Structure

```
/opt/osint/
├── docker-compose.yml    # Configuration Docker
├── .env                  # Secrets (ne pas committer!)
├── tools/
│   └── Dockerfile        # Image outils OSINT
├── scripts/
│   ├── scan-username.sh
│   ├── scan-email.sh
│   └── scan-phone.sh
├── n8n-workflows/
│   ├── scan-username-workflow.json
│   ├── scan-email-workflow.json
│   ├── scan-phone-workflow.json
│   └── scan-target-full-workflow.json
└── README.md
```

## 📊 Workflow d'investigation type

```
1. Créer un cas dans DFIR-IRIS
   └── Définir les observables (username, email, tel)
   
2. Scanner via n8n webhook ou CLI
   └── POST /webhook/scan-target
   
3. Organiser dans Seekr
   └── Notes, profils, liens
   
4. Résultats sauvés dans /osint-results/
   └── Fichiers JSON horodatés

5. Rapport dans DFIR-IRIS
   └── Timeline, assets, IOCs
```

## 🔧 Commandes utiles

```bash
# Logs de tous les services
docker compose logs -f

# Logs d'un service spécifique
docker compose logs -f iris-app
docker compose logs -f n8n

# Redémarrer un service
docker compose restart seekr

# Rebuild du container outils
docker compose build osint-tools

# Voir les résultats
docker exec osint-tools ls -la /results/

# Copier résultats en local
docker cp osint-tools:/results/ ./results/
```

## ⚠️ Notes importantes

### 🔒 Sécurité - Accès VPN uniquement

**Tous les services sont bindés sur l'IP Headscale uniquement.**

Les ports ne sont PAS accessibles depuis Internet, seulement via le VPN.

Vérifier la configuration dans `.env`:
```bash
# Doit contenir l'IP Tailscale du serveur (100.64.x.x)
HEADSCALE_IP=100.64.0.2
```

Pour trouver l'IP Headscale du serveur:
```bash
tailscale ip -4
# ou
ip addr show tailscale0
```

Si l'IP est incorrecte, modifier `.env` et relancer:
```bash
docker compose down
docker compose up -d
```

### Autres notes
- Les résultats OSINT sont dans le volume `osint_results`
- Changer les mots de passe par défaut dans `.env`
- DFIR-IRIS utilise HTTPS auto-signé (accepter le certificat)
- n8n nécessite d'activer les workflows après import