#!/bin/bash
set -e

# Start the Ollama server in the background
ollama serve &
SERVER_PID=$!

# Wait for the API to be ready
echo "[entrypoint] Waiting for Ollama API..."
for i in $(seq 1 30); do
  if curl -sf http://localhost:11434/api/tags >/dev/null 2>&1; then
    echo "[entrypoint] Ollama API is ready"
    break
  fi
  if [ "$i" -eq 30 ]; then
    echo "[entrypoint] ERROR: Ollama API did not start in time"
    exit 1
  fi
  sleep 2
done

# Pull configured models (comma-separated QWEN_MODEL, e.g. "qwen3:32b,qwen3:14b")
IFS=',' read -ra MODELS <<< "${QWEN_MODEL:-qwen3:32b}"
for model in "${MODELS[@]}"; do
  model=$(echo "$model" | xargs)  # trim whitespace
  if ollama list 2>/dev/null | grep -q "${model}"; then
    echo "[entrypoint] Model ${model} already present — skipping pull"
  else
    echo "[entrypoint] Pulling model: ${model}"
    ollama pull "${model}"
    echo "[entrypoint] Model ${model} ready"
  fi
done

echo "[entrypoint] All models ready. Ollama is serving."

# Keep the server in the foreground
wait $SERVER_PID
