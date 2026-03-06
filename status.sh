#!/usr/bin/env bash
# =============================================================================
# status.sh — Check health of the entire Ollama + GPU + VSCode stack
# =============================================================================

set -uo pipefail

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

OLLAMA_PORT="${OLLAMA_PORT:-11435}"

pass() { echo -e "  ${GREEN}✔${RESET}  $*"; }
fail() { echo -e "  ${RED}✘${RESET}  $*"; FAILED=1; }
warn() { echo -e "  ${YELLOW}⚠${RESET}  $*"; }

FAILED=0

echo ""
echo -e "${BOLD}${CYAN}══ Stack Status ══════════════════════════════════════${RESET}"
echo ""

# ── GPU ───────────────────────────────────────────────────────────────────────
echo -e "${BOLD}GPU${RESET}"
if nvidia-smi &>/dev/null; then
  GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1)
  GPU_MEM=$(nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader | head -1)
  DRIVER=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1)
  pass "NVIDIA GPU detected: ${GPU_NAME}"
  pass "VRAM usage: ${GPU_MEM}"
  pass "Driver version: ${DRIVER}"
else
  fail "nvidia-smi not found or GPU not detected"
fi

# ── Docker ────────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}Docker${RESET}"
if systemctl is-active --quiet docker; then
  pass "Docker daemon is running"
else
  fail "Docker daemon is not running — run: sudo systemctl start docker"
fi

if docker run --rm --gpus all nvidia/cuda:12.4.0-base-ubuntu22.04 nvidia-smi &>/dev/null 2>&1; then
  pass "GPU accessible inside Docker containers"
else
  warn "GPU not accessible inside Docker — check nvidia-container-toolkit"
fi

# ── Ollama container ──────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}Ollama Container${RESET}"
if docker ps --filter "name=^ollama$" --format "{{.Status}}" | grep -q "Up"; then
  UPTIME=$(docker ps --filter "name=^ollama$" --format "{{.Status}}")
  pass "Container running — ${UPTIME}"
elif docker ps -a --filter "name=^ollama$" --format "{{.Names}}" | grep -q "ollama"; then
  fail "Container exists but is stopped — run: docker start ollama"
else
  fail "Container not found — run: sudo bash install.sh"
fi

if curl -sf "http://localhost:${OLLAMA_PORT}/api/tags" &>/dev/null; then
  pass "Ollama API responding on port ${OLLAMA_PORT}"
else
  fail "Ollama API not responding on port ${OLLAMA_PORT}"
fi

# ── Models ────────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}Models${RESET}"
if docker exec ollama ollama list &>/dev/null 2>&1; then
  MODEL_LIST=$(docker exec ollama ollama list 2>/dev/null | tail -n +2)
  if [[ -n "${MODEL_LIST}" ]]; then
    while IFS= read -r line; do
      pass "${line}"
    done <<< "${MODEL_LIST}"
  else
    warn "No models pulled yet — run: bash scripts/manage-models.sh pull qwen3:32b"
  fi
else
  fail "Could not list models (is Ollama running?)"
fi

# ── VSCode ────────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}VSCode + Continue${RESET}"
if command -v code &>/dev/null; then
  VSCODE_VER=$(code --version 2>/dev/null | head -1)
  pass "VSCode installed: v${VSCODE_VER}"
else
  fail "VSCode not found"
fi

if code --list-extensions 2>/dev/null | grep -qi "continue.continue"; then
  pass "Continue extension installed"
else
  warn "Continue extension not found — run: code --install-extension Continue.continue"
fi

CONTINUE_CONFIG="${HOME}/.continue/config.yaml"
if [[ -f "${CONTINUE_CONFIG}" ]]; then
  pass "Continue config found: ${CONTINUE_CONFIG}"
  if grep -q "ollama" "${CONTINUE_CONFIG}" 2>/dev/null; then
    pass "Config references Ollama provider"
  else
    warn "Config does not reference Ollama — check ${CONTINUE_CONFIG}"
  fi
else
  warn "Continue config not found at ${CONTINUE_CONFIG}"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}${CYAN}══ Summary ═══════════════════════════════════════════${RESET}"
if [[ $FAILED -eq 0 ]]; then
  echo -e "\n  ${GREEN}${BOLD}All checks passed ✔${RESET}"
  echo -e "  Open VSCode → Continue panel (Ctrl+Shift+L) to start coding\n"
else
  echo -e "\n  ${RED}${BOLD}Some checks failed ✘ — see above for details${RESET}\n"
fi
