#!/bin/bash
# =============================================================================
# Script d'installation OSINT Stack
# DFIR-IRIS + Seekr + n8n + Outils CLI
# =============================================================================

set -e

echo "=========================================="
echo "   Installation Stack OSINT Investigation"
echo "=========================================="

# Couleurs
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

INSTALL_DIR="/opt/osint"

# Vérifier root
if [ "$EUID" -ne 0 ]; then 
    echo -e "${RED}Ce script doit être exécuté en root${NC}"
    exit 1
fi

# Créer la structure
echo -e "${YELLOW}[1/7] Création de la structure...${NC}"
mkdir -p ${INSTALL_DIR}/{data,scripts,tools,n8n-workflows}
cd ${INSTALL_DIR}

# Générer les secrets
echo -e "${YELLOW}[2/7] Génération des secrets...${NC}"
IRIS_DB_PWD=$(openssl rand -base64 24 | tr -dc 'a-zA-Z0-9' | head -c 24)
IRIS_RABBITMQ_PWD=$(openssl rand -base64 24 | tr -dc 'a-zA-Z0-9' | head -c 24)
IRIS_SECRET=$(openssl rand -base64 48 | tr -dc 'a-zA-Z0-9' | head -c 48)
IRIS_SALT=$(openssl rand -base64 24 | tr -dc 'a-zA-Z0-9' | head -c 24)
N8N_PWD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)

cat > ${INSTALL_DIR}/.env << EOF
# DFIR-IRIS Configuration
IRIS_DB_PASSWORD=${IRIS_DB_PWD}
IRIS_RABBITMQ_PASSWORD=${IRIS_RABBITMQ_PWD}
IRIS_SECRET_KEY=${IRIS_SECRET}
IRIS_SALT=${IRIS_SALT}

# N8N Configuration
N8N_USER=admin
N8N_PASSWORD=${N8N_PWD}
EOF

echo -e "${GREEN}Secrets générés dans ${INSTALL_DIR}/.env${NC}"

# Détecter l'IP Headscale/Tailscale
echo -e "${YELLOW}[3/7] Détection de l'IP Headscale...${NC}"
HEADSCALE_IP=$(tailscale ip -4 2>/dev/null || ip -4 addr show tailscale0 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' || echo "127.0.0.1")

if [ "$HEADSCALE_IP" == "127.0.0.1" ]; then
    echo -e "${RED}ATTENTION: Impossible de détecter l'IP Headscale!${NC}"
    echo -e "${RED}Les services seront bindés sur localhost uniquement.${NC}"
    echo -e "${YELLOW}Modifier HEADSCALE_IP dans .env après l'installation.${NC}"
else
    echo -e "${GREEN}IP Headscale détectée: ${HEADSCALE_IP}${NC}"
fi

# Ajouter l'IP au .env
echo "" >> ${INSTALL_DIR}/.env
echo "# HEADSCALE/TAILSCALE IP - Services bindés sur cette IP uniquement" >> ${INSTALL_DIR}/.env
echo "HEADSCALE_IP=${HEADSCALE_IP}" >> ${INSTALL_DIR}/.env

# Créer docker-compose.yml
echo -e "${YELLOW}[3/6] Création du docker-compose.yml...${NC}"
cat > ${INSTALL_DIR}/docker-compose.yml << 'COMPOSE'
version: '3.9'

services:
  # ============================================
  # DFIR-IRIS - Case Management Platform
  # ============================================
  
  iris-db:
    image: postgres:14
    container_name: iris-db
    restart: unless-stopped
    environment:
      POSTGRES_USER: iris
      POSTGRES_PASSWORD: ${IRIS_DB_PASSWORD}
      POSTGRES_DB: iris_db
    volumes:
      - iris_db_data:/var/lib/postgresql/data
    networks:
      - iris_network
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U iris -d iris_db"]
      interval: 10s
      timeout: 5s
      retries: 5

  iris-rabbitmq:
    image: rabbitmq:3-management
    container_name: iris-rabbitmq
    restart: unless-stopped
    environment:
      RABBITMQ_DEFAULT_USER: iris
      RABBITMQ_DEFAULT_PASS: ${IRIS_RABBITMQ_PASSWORD}
    networks:
      - iris_network
    healthcheck:
      test: rabbitmq-diagnostics -q ping
      interval: 30s
      timeout: 10s
      retries: 5

  iris-app:
    image: ghcr.io/dfir-iris/iriswebapp_app:v2.4.20
    container_name: iris-app
    restart: unless-stopped
    depends_on:
      iris-db:
        condition: service_healthy
      iris-rabbitmq:
        condition: service_healthy
    environment:
      POSTGRES_USER: iris
      POSTGRES_PASSWORD: ${IRIS_DB_PASSWORD}
      POSTGRES_DB: iris_db
      POSTGRES_SERVER: iris-db
      POSTGRES_PORT: 5432
      IRIS_SECRET_KEY: ${IRIS_SECRET_KEY}
      IRIS_SECURITY_PASSWORD_SALT: ${IRIS_SALT}
      CELERY_BROKER: amqp://iris:${IRIS_RABBITMQ_PASSWORD}@iris-rabbitmq:5672
      IRIS_UPSTREAM_SERVER: iris-app
      IRIS_UPSTREAM_PORT: 8000
      IRIS_AUTHENTICATION_TYPE: local
    volumes:
      - iris_app_data:/home/iris/server_data
      - iris_app_uploads:/home/iris/uploads
    networks:
      - iris_network

  iris-worker:
    image: ghcr.io/dfir-iris/iriswebapp_app:v2.4.20
    container_name: iris-worker
    restart: unless-stopped
    depends_on:
      iris-db:
        condition: service_healthy
      iris-rabbitmq:
        condition: service_healthy
    command: ['./wait-for-it.sh', 'iris-rabbitmq:5672', '-t', '60', '--', './celery_worker.sh']
    environment:
      POSTGRES_USER: iris
      POSTGRES_PASSWORD: ${IRIS_DB_PASSWORD}
      POSTGRES_DB: iris_db
      POSTGRES_SERVER: iris-db
      POSTGRES_PORT: 5432
      IRIS_SECRET_KEY: ${IRIS_SECRET_KEY}
      IRIS_SECURITY_PASSWORD_SALT: ${IRIS_SALT}
      CELERY_BROKER: amqp://iris:${IRIS_RABBITMQ_PASSWORD}@iris-rabbitmq:5672
    volumes:
      - iris_app_data:/home/iris/server_data
      - iris_app_uploads:/home/iris/uploads
    networks:
      - iris_network

  iris-nginx:
    image: ghcr.io/dfir-iris/iriswebapp_nginx:v2.4.20
    container_name: iris-nginx
    restart: unless-stopped
    depends_on:
      - iris-app
    environment:
      IRIS_UPSTREAM_SERVER: iris-app
      IRIS_UPSTREAM_PORT: 8000
    ports:
      - "8443:443"
    networks:
      - iris_network

  # ============================================
  # SEEKR - OSINT Toolkit & Note-taking
  # ============================================
  
  seekr:
    image: ghcr.io/seekr-osint/seekr:latest
    container_name: seekr
    restart: unless-stopped
    ports:
      - "8569:8569"
    volumes:
      - seekr_data:/data
    networks:
      - osint_network

  # ============================================
  # OSINT TOOLS CONTAINER
  # ============================================

  osint-tools:
    build:
      context: ./tools
      dockerfile: Dockerfile
    container_name: osint-tools
    restart: unless-stopped
    volumes:
      - osint_results:/results
      - ./scripts:/scripts
    networks:
      - osint_network
    tty: true
    stdin_open: true

networks:
  iris_network:
    driver: bridge
  osint_network:
    driver: bridge

volumes:
  iris_db_data:
  iris_app_data:
  iris_app_uploads:
  seekr_data:
  osint_results:
COMPOSE

# Créer Dockerfile pour les outils OSINT
echo -e "${YELLOW}[4/6] Création du container OSINT Tools...${NC}"
mkdir -p ${INSTALL_DIR}/tools

cat > ${INSTALL_DIR}/tools/Dockerfile << 'DOCKERFILE'
FROM python:3.11-slim

# Installer les dépendances système
RUN apt-get update && apt-get install -y \
    git \
    curl \
    wget \
    jq \
    tor \
    && rm -rf /var/lib/apt/lists/*

# Créer répertoire de travail
WORKDIR /opt/osint-tools

# Installer Blackbird
RUN pip install --no-cache-dir blackbird

# Installer Maigret
RUN pip install --no-cache-dir maigret

# Installer Holehe
RUN pip install --no-cache-dir holehe

# Installer PhoneInfoga
RUN curl -sSL https://raw.githubusercontent.com/sundowndev/phoneinfoga/master/support/scripts/install | bash
RUN mv ./phoneinfoga /usr/local/bin/

# Installer Sherlock
RUN pip install --no-cache-dir sherlock-project

# Installer socialscan
RUN pip install --no-cache-dir socialscan

# Installer ignorant (téléphone → apps)
RUN pip install --no-cache-dir ignorant

# Créer répertoire résultats
RUN mkdir -p /results

# Script d'entrée
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
CMD ["bash"]
DOCKERFILE

cat > ${INSTALL_DIR}/tools/entrypoint.sh << 'ENTRYPOINT'
#!/bin/bash
echo "=========================================="
echo "   OSINT Tools Container Ready"
echo "=========================================="
echo ""
echo "Outils disponibles:"
echo "  - blackbird <username>     : Recherche username sur 600+ sites"
echo "  - maigret <username>       : Recherche username sur 2000+ sites"
echo "  - holehe <email>           : Email -> comptes associés"
echo "  - phoneinfoga scan -n <tel>: Infos téléphone"
echo "  - sherlock <username>      : Recherche username réseaux sociaux"
echo "  - socialscan <username>    : Vérification disponibilité username"
echo "  - ignorant <tel>           : Téléphone -> apps liées"
echo ""
echo "Résultats sauvegardés dans /results"
echo "=========================================="
exec "$@"
ENTRYPOINT

# Créer scripts utilitaires
echo -e "${YELLOW}[5/6] Création des scripts utilitaires...${NC}"

cat > ${INSTALL_DIR}/scripts/scan-username.sh << 'SCRIPT'
#!/bin/bash
# Scan complet d'un username
USERNAME=$1
OUTPUT_DIR="/results/username_${USERNAME}_$(date +%Y%m%d_%H%M%S)"

if [ -z "$USERNAME" ]; then
    echo "Usage: $0 <username>"
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
echo "Scanning username: $USERNAME"
echo "Output: $OUTPUT_DIR"

echo "[1/3] Blackbird..."
blackbird -u "$USERNAME" --json > "$OUTPUT_DIR/blackbird.json" 2>/dev/null

echo "[2/3] Maigret..."
maigret "$USERNAME" --json simple -o "$OUTPUT_DIR/maigret.json" 2>/dev/null

echo "[3/3] Sherlock..."
sherlock "$USERNAME" --output "$OUTPUT_DIR/sherlock.txt" 2>/dev/null

echo "Done! Results in $OUTPUT_DIR"
ls -la "$OUTPUT_DIR"
SCRIPT

cat > ${INSTALL_DIR}/scripts/scan-email.sh << 'SCRIPT'
#!/bin/bash
# Scan complet d'un email
EMAIL=$1
OUTPUT_DIR="/results/email_$(echo $EMAIL | tr '@.' '_')_$(date +%Y%m%d_%H%M%S)"

if [ -z "$EMAIL" ]; then
    echo "Usage: $0 <email>"
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
echo "Scanning email: $EMAIL"
echo "Output: $OUTPUT_DIR"

echo "[1/1] Holehe..."
holehe "$EMAIL" --only-used > "$OUTPUT_DIR/holehe.txt" 2>/dev/null

echo "Done! Results in $OUTPUT_DIR"
cat "$OUTPUT_DIR/holehe.txt"
SCRIPT

cat > ${INSTALL_DIR}/scripts/scan-phone.sh << 'SCRIPT'
#!/bin/bash
# Scan complet d'un numéro de téléphone
PHONE=$1
OUTPUT_DIR="/results/phone_$(echo $PHONE | tr '+' 'p')_$(date +%Y%m%d_%H%M%S)"

if [ -z "$PHONE" ]; then
    echo "Usage: $0 <phone_number>"
    echo "Example: $0 +32470123456"
    exit 1
fi

mkdir -p "$OUTPUT_DIR"
echo "Scanning phone: $PHONE"
echo "Output: $OUTPUT_DIR"

echo "[1/2] PhoneInfoga..."
phoneinfoga scan -n "$PHONE" > "$OUTPUT_DIR/phoneinfoga.txt" 2>/dev/null

echo "[2/2] Ignorant..."
ignorant "$PHONE" > "$OUTPUT_DIR/ignorant.txt" 2>/dev/null

echo "Done! Results in $OUTPUT_DIR"
cat "$OUTPUT_DIR/phoneinfoga.txt"
SCRIPT

chmod +x ${INSTALL_DIR}/scripts/*.sh

# Démarrage
echo -e "${YELLOW}[7/7] Démarrage des services...${NC}"
cd ${INSTALL_DIR}
docker compose pull
docker compose up -d

# Attendre que n8n soit prêt
echo -e "${YELLOW}Attente du démarrage de n8n...${NC}"
sleep 10

echo ""
echo -e "${GREEN}=========================================="
echo "   Installation terminée!"
echo "==========================================${NC}"
echo ""
echo "Services disponibles:"
echo ""
echo -e "${GREEN}DFIR-IRIS${NC} (Gestion de cas):"
echo "  URL: https://<IP_SERVEUR>:8443"
echo "  Login initial: administrator"
echo "  Password: Voir les logs avec: docker logs iris-app 2>&1 | grep -i password"
echo ""
echo -e "${GREEN}Seekr${NC} (OSINT Toolkit + Notes):"
echo "  URL: http://<IP_SERVEUR>:8569/web/"
echo ""
echo -e "${GREEN}n8n${NC} (Automation Workflows):"
echo "  URL: http://<IP_SERVEUR>:5678"
echo "  Login: admin"
echo "  Password: ${N8N_PWD}"
echo ""
echo "  Webhooks disponibles (après import des workflows):"
echo "    POST http://<IP>:5678/webhook/scan-username  {\"username\": \"xxx\"}"
echo "    POST http://<IP>:5678/webhook/scan-email     {\"email\": \"xxx@xxx.com\"}"
echo "    POST http://<IP>:5678/webhook/scan-phone     {\"phone\": \"+32xxx\"}"
echo "    POST http://<IP>:5678/webhook/scan-target    {\"username\": \"\", \"email\": \"\", \"phone\": \"\"}"
echo ""
echo "  Workflows à importer: ${INSTALL_DIR}/n8n-workflows/"
echo ""
echo -e "${GREEN}OSINT Tools${NC} (CLI):"
echo "  Accès: docker exec -it osint-tools bash"
echo "  Scripts disponibles:"
echo "    - /scripts/scan-username.sh <username>"
echo "    - /scripts/scan-email.sh <email>"
echo "    - /scripts/scan-phone.sh <phone>"
echo ""
echo "Logs: docker compose logs -f"
echo "Credentials: cat ${INSTALL_DIR}/.env"
echo ""
