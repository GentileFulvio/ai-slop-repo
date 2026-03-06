#!/usr/bin/env bash
# =============================================================================
# manage-models.sh — Pull, list, or remove Qwen3 (and other) models in Ollama
# Usage:
#   bash manage-models.sh list
#   bash manage-models.sh pull qwen3:32b
#   bash manage-models.sh pull qwen3:14b
#   bash manage-models.sh remove qwen3:14b
#   bash manage-models.sh test qwen3:32b
# =============================================================================

set -euo pipefail

CYAN='\033[0;36m'; GREEN='\033[0;32m'; RED='\033[0;31m'; RESET='\033[0m'; BOLD='\033[1m'
OLLAMA_PORT="${OLLAMA_PORT:-11435}"

info()  { echo -e "${CYAN}[INFO]${RESET}  $*"; }
ok()    { echo -e "${GREEN}[OK]${RESET}    $*"; }
err()   { echo -e "${RED}[ERR]${RESET}   $*"; exit 1; }

check_ollama() {
  docker ps --filter "name=ollama" --format "{{.Names}}" | grep -q "^ollama$" \
    || err "Ollama container is not running. Start it with: docker start ollama"
  curl -sf "http://localhost:${OLLAMA_PORT}/api/tags" &>/dev/null \
    || err "Ollama API not responding on port ${OLLAMA_PORT}"
}

cmd="${1:-list}"
model="${2:-}"

case "${cmd}" in
  list)
    check_ollama
    info "Models currently available in Ollama:"
    docker exec ollama ollama list
    ;;

  pull)
    [[ -z "${model}" ]] && err "Usage: $0 pull <model>  e.g. qwen3:32b"
    check_ollama
    info "Pulling model: ${model}"
    docker exec ollama ollama pull "${model}"
    ok "Model ${model} ready"
    ;;

  remove)
    [[ -z "${model}" ]] && err "Usage: $0 remove <model>"
    check_ollama
    info "Removing model: ${model}"
    docker exec ollama ollama rm "${model}"
    ok "Model ${model} removed"
    ;;

  test)
    model="${model:-qwen3:32b}"
    check_ollama
    info "Running test generation with ${model}..."
    curl -s "http://localhost:${OLLAMA_PORT}/api/generate" \
      -d "{\"model\": \"${model}\", \"prompt\": \"Reply with exactly: OLLAMA_OK\", \"stream\": false}" \
      | python3 -c "import sys,json; r=json.load(sys.stdin); print(r.get('response','').strip())"
    ok "Test complete"
    ;;

  *)
    echo -e "${BOLD}Usage:${RESET} $0 {list|pull|remove|test} [model]"
    echo ""
    echo "  list               — Show all downloaded models"
    echo "  pull  <model>      — Download a model (e.g. qwen3:32b, qwen3:14b)"
    echo "  remove <model>     — Delete a model to free disk space"
    echo "  test  [model]      — Quick API test (default: qwen3:32b)"
    echo ""
    echo "  Available Qwen3 sizes:"
    echo "    qwen3:0.6b   ~0.5GB   (CPU-only testing)"
    echo "    qwen3:1.7b   ~1.1GB"
    echo "    qwen3:4b     ~2.6GB"
    echo "    qwen3:8b     ~5.2GB"
    echo "    qwen3:14b    ~9GB     (good autocomplete)"
    echo "    qwen3:32b    ~20GB    (recommended for RTX 5090)"
    ;;
esac
