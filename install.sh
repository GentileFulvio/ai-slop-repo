#!/usr/bin/env bash
# =============================================================================
# install.sh — Full setup: NVIDIA drivers, Docker, Ollama container, VSCode,
#              Continue extension, and Qwen3 model
# Target: Ubuntu 24.04 + RTX 5090 (works for any RTX 40/50 series)
# =============================================================================

set -euo pipefail

# ── Colors ────────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'
BOLD='\033[1m'; RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET}  $*"; }
success() { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*"; exit 1; }
step()    { echo -e "\n${BOLD}${CYAN}══ $* ${RESET}"; }

# ── Config (edit these if needed) ────────────────────────────────────────────
NVIDIA_DRIVER_VERSION="${NVIDIA_DRIVER_VERSION:-570}"
OLLAMA_PORT="${OLLAMA_PORT:-11434}"
QWEN_MODEL="${QWEN_MODEL:-qwen3:32b}"
OLLAMA_VOLUME="${OLLAMA_VOLUME:-ollama_data}"
CONTINUE_CONFIG_DIR="${HOME}/.continue"

# ── Root check ────────────────────────────────────────────────────────────────
[[ $EUID -ne 0 ]] && error "Run this script with sudo: sudo bash install.sh"

# Store the calling user (not root)
REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME=$(eval echo "~${REAL_USER}")

# =============================================================================
step "Step 1 — System update"
# =============================================================================
apt-get update -qq
apt-get install -y -qq \
  curl wget git ca-certificates gnupg lsb-release \
  software-properties-common apt-transport-https
success "System packages updated"

# =============================================================================
step "Step 2 — NVIDIA Drivers (${NVIDIA_DRIVER_VERSION})"
# =============================================================================
if nvidia-smi &>/dev/null; then
  success "NVIDIA driver already installed — skipping"
  nvidia-smi --query-gpu=name,driver_version --format=csv,noheader
else
  info "Adding graphics-drivers PPA..."
  add-apt-repository -y ppa:graphics-drivers/ppa
  apt-get update -qq
  apt-get install -y "nvidia-driver-${NVIDIA_DRIVER_VERSION}"
  success "NVIDIA driver ${NVIDIA_DRIVER_VERSION} installed"
  warn "A reboot is required after this script completes. Re-run install.sh after reboot."
  NEEDS_REBOOT=true
fi

# =============================================================================
step "Step 3 — Docker Engine"
# =============================================================================
if command -v docker &>/dev/null; then
  success "Docker already installed — $(docker --version)"
else
  info "Installing Docker..."
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg

  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" \
    > /etc/apt/sources.list.d/docker.list

  apt-get update -qq
  apt-get install -y docker-ce docker-ce-cli containerd.io \
    docker-buildx-plugin docker-compose-plugin

  # Add real user to docker group (no sudo needed going forward)
  usermod -aG docker "${REAL_USER}"
  success "Docker installed and ${REAL_USER} added to docker group"
fi

systemctl enable --now docker

# =============================================================================
step "Step 4 — NVIDIA Container Toolkit"
# =============================================================================
if dpkg -l | grep -q nvidia-container-toolkit; then
  success "NVIDIA Container Toolkit already installed — skipping"
else
  info "Installing NVIDIA Container Toolkit..."
  curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
    | gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg

  curl -sL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
    | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
    > /etc/apt/sources.list.d/nvidia-container-toolkit.list

  apt-get update -qq
  apt-get install -y nvidia-container-toolkit
  nvidia-ctk runtime configure --runtime=docker
  systemctl restart docker
  success "NVIDIA Container Toolkit installed and Docker configured"
fi

# =============================================================================
step "Step 5 — Ollama Docker container"
# =============================================================================
# Create volume
docker volume inspect "${OLLAMA_VOLUME}" &>/dev/null \
  || docker volume create "${OLLAMA_VOLUME}"

if docker ps -a --format '{{.Names}}' | grep -q "^ollama$"; then
  success "Ollama container already exists"
  docker start ollama 2>/dev/null || true
else
  info "Starting Ollama container (GPU-enabled, port ${OLLAMA_PORT})..."
  docker run -d \
    --name ollama \
    --restart always \
    --gpus all \
    -v "${OLLAMA_VOLUME}:/root/.ollama" \
    -p "${OLLAMA_PORT}:11434" \
    ollama/ollama
  success "Ollama container started"
fi

# Wait for Ollama to be ready
info "Waiting for Ollama API to be ready..."
for i in $(seq 1 20); do
  if curl -sf "http://localhost:${OLLAMA_PORT}/api/tags" &>/dev/null; then
    success "Ollama API is up"
    break
  fi
  sleep 2
done

# =============================================================================
step "Step 6 — Pull Qwen3 model (${QWEN_MODEL})"
# =============================================================================
if docker exec ollama ollama list 2>/dev/null | grep -q "${QWEN_MODEL%%:*}"; then
  success "Model ${QWEN_MODEL} already pulled — skipping"
else
  info "Pulling ${QWEN_MODEL} (this may take a while)..."
  docker exec ollama ollama pull "${QWEN_MODEL}"
  success "Model ${QWEN_MODEL} pulled successfully"
fi

# =============================================================================
step "Step 7 — VSCode"
# =============================================================================
if command -v code &>/dev/null; then
  success "VSCode already installed — $(code --version | head -1)"
else
  info "Installing VSCode..."
  wget -qO- https://packages.microsoft.com/keys/microsoft.asc \
    | gpg --dearmor > /etc/apt/keyrings/packages.microsoft.gpg
  echo "deb [arch=amd64,arm64,armhf signed-by=/etc/apt/keyrings/packages.microsoft.gpg] \
https://packages.microsoft.com/repos/code stable main" \
    > /etc/apt/sources.list.d/vscode.list
  apt-get update -qq
  apt-get install -y code
  success "VSCode installed"
fi

# =============================================================================
step "Step 8 — Continue VSCode extension"
# =============================================================================
if sudo -u "${REAL_USER}" code --list-extensions 2>/dev/null | grep -qi "continue.continue"; then
  success "Continue extension already installed — skipping"
else
  info "Installing Continue extension..."
  sudo -u "${REAL_USER}" code --install-extension Continue.continue --force
  success "Continue extension installed"
fi

# =============================================================================
step "Step 9 — Continue config (~/.continue/config.json)"
# =============================================================================
CONTINUE_CONFIG="${REAL_HOME}/.continue/config.json"
mkdir -p "${REAL_HOME}/.continue"

if [[ -f "${CONTINUE_CONFIG}" ]]; then
  cp "${CONTINUE_CONFIG}" "${CONTINUE_CONFIG}.bak.$(date +%Y%m%d%H%M%S)"
  warn "Existing config backed up"
fi

cat > "${CONTINUE_CONFIG}" <<EOF
{
  "models": [
    {
      "title": "Qwen3 32B (Local)",
      "provider": "ollama",
      "model": "${QWEN_MODEL}",
      "apiBase": "http://localhost:${OLLAMA_PORT}"
    }
  ],
  "tabAutocompleteModel": {
    "title": "Qwen3 14B (Autocomplete)",
    "provider": "ollama",
    "model": "qwen3:14b",
    "apiBase": "http://localhost:${OLLAMA_PORT}"
  },
  "allowAnonymousTelemetry": false
}
EOF

chown -R "${REAL_USER}:${REAL_USER}" "${REAL_HOME}/.continue"
success "Continue config written to ${CONTINUE_CONFIG}"

# =============================================================================
step "Step 10 — docker-compose.yml (for future use)"
# =============================================================================
COMPOSE_FILE="$(dirname "$0")/docker-compose.yml"
if [[ ! -f "${COMPOSE_FILE}" ]]; then
  cp "$(dirname "$0")/docker-compose.yml" "${COMPOSE_FILE}" 2>/dev/null || true
fi

# =============================================================================
step "Verification"
# =============================================================================
echo ""
info "Running smoke tests..."

# GPU in container
if docker run --rm --gpus all nvidia/cuda:12.4.0-base-ubuntu22.04 nvidia-smi &>/dev/null; then
  success "GPU is accessible inside Docker containers"
else
  warn "GPU not yet accessible in Docker — a reboot may be required"
fi

# Ollama API
if curl -sf "http://localhost:${OLLAMA_PORT}/api/tags" &>/dev/null; then
  success "Ollama API is responding on port ${OLLAMA_PORT}"
else
  warn "Ollama API not responding — check: docker logs ollama"
fi

# Model list
echo ""
info "Available models in Ollama:"
docker exec ollama ollama list 2>/dev/null || warn "Could not list models"

# =============================================================================
echo ""
echo -e "${GREEN}${BOLD}╔═══════════════════════════════════════════════════╗${RESET}"
echo -e "${GREEN}${BOLD}║          Installation complete! 🎉                ║${RESET}"
echo -e "${GREEN}${BOLD}╚═══════════════════════════════════════════════════╝${RESET}"
echo ""
echo -e "  ${BOLD}Ollama API:${RESET}     http://localhost:${OLLAMA_PORT}"
echo -e "  ${BOLD}Model loaded:${RESET}   ${QWEN_MODEL}"
echo -e "  ${BOLD}Continue config:${RESET} ${CONTINUE_CONFIG}"
echo ""
echo -e "  ${BOLD}Next steps in VSCode:${RESET}"
echo -e "  1. Open VSCode → Continue panel (Ctrl+Shift+L)"
echo -e "  2. Select '${QWEN_MODEL%%:*}' from the model dropdown"
echo -e "  3. Toggle 'Agent' mode in the chat panel"
echo ""
if [[ "${NEEDS_REBOOT:-false}" == "true" ]]; then
  echo -e "  ${YELLOW}${BOLD}⚠  Reboot required for NVIDIA driver to activate!${RESET}"
  echo -e "  ${YELLOW}Run: sudo reboot${RESET}"
  echo -e "  ${YELLOW}Then re-run: sudo bash install.sh  (to resume remaining steps)${RESET}"
  echo ""
fi
