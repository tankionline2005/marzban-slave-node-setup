#!/usr/bin/env bash
# =============================================================================
#  Marzban Node — Auto Setup Script (Self-Signed SSL, no domain needed)
#  https://github.com/Gozargah/Marzban-node
#
#  Usage:
#    bash marzban-node-setup.sh
#
#  What this script does:
#    1. Installs Docker (if not present)
#    2. Clones Marzban-node repository
#    3. Generates self-signed SSL certificate for the node
#    4. Configures docker-compose.yml (REST protocol, cert paths)
#    5. Prompts you to paste the Client Certificate from your Master panel
#    6. Starts the node
#    7. Prints connection info for the Master panel
#
#  After running:
#    - Go to Master panel → Node Settings → Add New Marzban Node
#    - Fill in: IP address of this VPS, Port 62050, API Port 62051
#    - SSL Certificate: copy from /var/lib/marzban-node/ssl_cert.pem (shown at end)
# =============================================================================

set -euo pipefail

# ── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# ── Config ───────────────────────────────────────────────────────────────────
NODE_DIR="/root/Marzban-node"
DATA_DIR="/var/lib/marzban-node"
CERT_FILE="${DATA_DIR}/ssl_cert.pem"
KEY_FILE="${DATA_DIR}/ssl_key.pem"
CLIENT_CERT_FILE="${DATA_DIR}/ssl_client_cert.pem"
SERVICE_PORT=62050
XRAY_API_PORT=62051

# ── Helpers ───────────────────────────────────────────────────────────────────
info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERR]${NC}   $*" >&2; exit 1; }

# ── Root check ────────────────────────────────────────────────────────────────
[[ $EUID -ne 0 ]] && error "Run this script as root (sudo bash $0)"

echo -e "${BOLD}"
echo "╔══════════════════════════════════════════════════════╗"
echo "║       Marzban Node — Auto Setup (Self-Signed SSL)    ║"
echo "╚══════════════════════════════════════════════════════╝"
echo -e "${NC}"

# ── 1. Install deps ───────────────────────────────────────────────────────────
info "Updating packages and installing dependencies..."
apt-get update -qq
apt-get install -y -qq curl socat git openssl

# ── 2. Install Docker ─────────────────────────────────────────────────────────
if ! command -v docker &>/dev/null; then
    info "Docker not found, installing..."
    curl -fsSL https://get.docker.com | sh
    success "Docker installed: $(docker --version)"
else
    success "Docker already installed: $(docker --version)"
fi

# ── 3. Clone Marzban-node ─────────────────────────────────────────────────────
if [[ -d "$NODE_DIR" ]]; then
    warn "Directory $NODE_DIR already exists. Pulling latest changes..."
    git -C "$NODE_DIR" pull --quiet
else
    info "Cloning Marzban-node repository..."
    git clone --quiet https://github.com/Gozargah/Marzban-node "$NODE_DIR"
fi
success "Repository ready at $NODE_DIR"

# ── 4. Create data directory ──────────────────────────────────────────────────
mkdir -p "$DATA_DIR"

# ── 5. Generate self-signed SSL cert ─────────────────────────────────────────
if [[ -f "$CERT_FILE" && -f "$KEY_FILE" ]]; then
    warn "SSL certificate already exists, skipping generation."
    warn "Delete $CERT_FILE and $KEY_FILE to regenerate."
else
    info "Generating self-signed SSL certificate (10 years)..."
    SERVER_IP=$(curl -s --connect-timeout 5 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')
    
    # CN must be "Gozargah" — Marzban master checks ssl_target_name="Gozargah" during gRPC handshake
    openssl req -x509 \
        -newkey rsa:4096 \
        -keyout "$KEY_FILE" \
        -out "$CERT_FILE" \
        -days 3650 \
        -nodes \
        -subj "/CN=Gozargah" \
        2>/dev/null
    
    chmod 600 "$KEY_FILE"
    success "SSL certificate generated (CN=Gozargah)"
fi

# ── 6. Write docker-compose.yml ───────────────────────────────────────────────
info "Writing docker-compose.yml..."
cat > "${NODE_DIR}/docker-compose.yml" <<EOF
services:
  marzban-node:
    image: gozargah/marzban-node:latest
    restart: always
    network_mode: host
    environment:
      SSL_CERT_FILE: "${CERT_FILE}"
      SSL_KEY_FILE: "${KEY_FILE}"
      SSL_CLIENT_CERT_FILE: "${CLIENT_CERT_FILE}"
      SERVICE_PROTOCOL: "rest"
      SERVICE_PORT: "${SERVICE_PORT}"
      XRAY_API_PORT: "${XRAY_API_PORT}"
    volumes:
      - ${DATA_DIR}:${DATA_DIR}
EOF
success "docker-compose.yml configured"

# ── 7. Paste Client Certificate from Master panel ────────────────────────────
echo
echo -e "${BOLD}${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BOLD} ACTION REQUIRED: Paste Client Certificate from Master Panel${NC}"
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo
echo "  1. Go to your Master Marzban panel"
echo "  2. Navigate to: Node Settings → Add New Marzban Node"
echo "  3. Click 'Show Certificate' button"
echo "  4. Copy the entire certificate text"
echo
echo -e "${CYAN}Paste the certificate below and press Enter, then Ctrl+D:${NC}"
echo

if [[ -f "$CLIENT_CERT_FILE" ]]; then
    warn "Client cert file already exists at $CLIENT_CERT_FILE"
    read -r -p "Overwrite it? [y/N]: " overwrite
    if [[ ! "$overwrite" =~ ^[Yy]$ ]]; then
        info "Keeping existing client certificate."
        SKIP_CERT=true
    fi
fi

if [[ "${SKIP_CERT:-false}" != "true" ]]; then
    CLIENT_CERT_CONTENT=$(cat)
    
    if [[ -z "$CLIENT_CERT_CONTENT" ]]; then
        error "No certificate content provided. Exiting."
    fi
    
    echo "$CLIENT_CERT_CONTENT" > "$CLIENT_CERT_FILE"
    chmod 600 "$CLIENT_CERT_FILE"
    success "Client certificate saved to $CLIENT_CERT_FILE"
fi

# ── 8. Open firewall ports ─────────────────────────────────────────────────────
info "Configuring firewall (ufw)..."
if command -v ufw &>/dev/null && ufw status | grep -q "active"; then
    ufw allow "${SERVICE_PORT}/tcp" > /dev/null 2>&1 && success "Port ${SERVICE_PORT} opened"
    ufw allow "${XRAY_API_PORT}/tcp" > /dev/null 2>&1 && success "Port ${XRAY_API_PORT} opened"
else
    warn "ufw not active or not installed. Make sure ports ${SERVICE_PORT} and ${XRAY_API_PORT} are open in your VPS firewall/security group."
fi

# ── 9. Start the node ─────────────────────────────────────────────────────────
info "Starting Marzban node..."
cd "$NODE_DIR"
docker compose pull --quiet
docker compose up -d
success "Marzban node is running!"

# ── 10. Print summary ─────────────────────────────────────────────────────────
SERVER_IP=$(curl -s --connect-timeout 5 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')

echo
echo -e "${BOLD}${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BOLD}${GREEN} ✓  Setup complete! Add this node to your Master panel:${NC}"
echo -e "${BOLD}${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo
echo -e "  ${BOLD}Address:${NC}    ${SERVER_IP}"
echo -e "  ${BOLD}Port:${NC}       ${SERVICE_PORT}"
echo -e "  ${BOLD}API Port:${NC}   ${XRAY_API_PORT}"
echo
echo -e "  ${BOLD}Node SSL Certificate (copy to Master panel):${NC}"
echo -e "${CYAN}$(cat "$CERT_FILE")${NC}"
echo
echo -e "${YELLOW}Node certificate is also saved at: ${CERT_FILE}${NC}"
echo

# ── 11. Useful commands ────────────────────────────────────────────────────────
echo -e "${BOLD}Useful commands:${NC}"
echo "  docker compose -f ${NODE_DIR}/docker-compose.yml logs -f   # view logs"
echo "  docker compose -f ${NODE_DIR}/docker-compose.yml restart   # restart"
echo "  docker compose -f ${NODE_DIR}/docker-compose.yml down      # stop"
echo
