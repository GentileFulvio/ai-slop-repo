# ollama-local-ai

Run **Qwen3** locally on an **RTX 5090** (or any RTX 40/50 series GPU) using a containerised **Ollama**, integrated with **VSCode** and the **Continue** extension in agent mode.

> **Target OS:** Ubuntu 24.04 LTS  
> **GPU:** NVIDIA RTX 5090 (32 GB VRAM) — also works on RTX 4090, 4080, etc.

---

## What this sets up

```
VSCode (Continue extension — Agent mode)
        │  HTTP → localhost:11434
        ▼
Docker container  (ollama/ollama — GPU-enabled)
        │
        ▼
RTX 5090  ◄──►  Qwen3 32B model weights
```

| Component | Role |
|---|---|
| NVIDIA driver 570+ | Host GPU access |
| NVIDIA Container Toolkit | Lets Docker containers use the GPU |
| Docker + Compose | Isolated, reproducible Ollama runtime |
| Ollama container | Model server (API on port 11434) |
| Qwen3 32B | The LLM (fits in 32 GB VRAM) |
| VSCode + Continue | IDE integration with agent/chat/autocomplete |

---

## Quick start (clean install)

```bash
# 1. Clone the repo
git clone https://github.com/YOUR_USERNAME/ollama-local-ai.git
cd ollama-local-ai

# 2. (Optional) edit .env to change model size or port
nano .env

# 3. Run the installer
sudo bash install.sh

# 4. If NVIDIA driver was just installed for the first time → reboot, then re-run:
sudo reboot
sudo bash install.sh   # safe to re-run — already-done steps are skipped

# 5. Verify everything is green
bash scripts/status.sh
```

That's it. Open VSCode → `Ctrl+Shift+L` → select **Qwen3 32B (Local)** → toggle **Agent**.

---

## Repository layout

```
ollama-local-ai/
├── install.sh                  ← Host-only setup (NVIDIA driver, Docker, VSCode, Continue)
├── Dockerfile                  ← Extends ollama/ollama with auto model pull
├── entrypoint.sh               ← Container entrypoint: starts Ollama + pulls models
├── docker-compose.yml          ← Compose file for Ollama (GPU-enabled, builds from Dockerfile)
├── .env                        ← Config: driver version, port, model size
├── .gitignore
├── config/
│   └── continue-config.json    ← Template written to ~/.continue/config.json
└── scripts/
    ├── manage-models.sh        ← Pull / list / remove / test models
    └── status.sh               ← Health-check the full stack
```

---

## Configuration

All tuneable values live in `.env`:

| Variable | Default | Description |
|---|---|---|
| `NVIDIA_DRIVER_VERSION` | `570` | Driver version (570+ for RTX 50 series) |
| `OLLAMA_PORT` | `11434` | Host port for the Ollama API |
| `QWEN_MODEL` | `qwen3:32b` | Model(s) pulled on container start (comma-separated for multiple) |

Pass them directly to override without editing:

```bash
sudo QWEN_MODEL=qwen3:14b bash install.sh
```

---

## Managing models

```bash
# List downloaded models
bash scripts/manage-models.sh list

# Pull a different Qwen3 size
bash scripts/manage-models.sh pull qwen3:14b

# Quick generation test
bash scripts/manage-models.sh test qwen3:32b

# Free up disk space
bash scripts/manage-models.sh remove qwen3:14b
```

### Qwen3 size reference

| Model | Disk | Min VRAM | Notes |
|---|---|---|---|
| `qwen3:0.6b` | ~0.5 GB | 2 GB | CPU testing |
| `qwen3:1.7b` | ~1.1 GB | 4 GB | |
| `qwen3:4b` | ~2.6 GB | 6 GB | |
| `qwen3:8b` | ~5.2 GB | 8 GB | |
| `qwen3:14b` | ~9 GB | 12 GB | Good autocomplete |
| `qwen3:32b` | ~20 GB | 24 GB | **Recommended for RTX 5090** |

---

## Checking stack health

```bash
bash scripts/status.sh
```

Checks: GPU detected · Docker running · GPU in Docker · Ollama container up · API responding · models present · VSCode + Continue installed · config valid.

---

## Docker Compose (day-to-day management)

The `docker-compose.yml` builds a custom image from the `Dockerfile` that auto-pulls configured models on startup:

```bash
# Start Ollama (builds image if needed, pulls models automatically)
docker compose up -d

# Start with a different model
QWEN_MODEL=qwen3:14b docker compose up -d

# Pull multiple models on startup
QWEN_MODEL="qwen3:32b,qwen3:14b" docker compose up -d

# Rebuild after Dockerfile/entrypoint changes
docker compose up -d --build

# Stop without removing
docker compose stop

# Tail logs (see model pull progress)
docker compose logs -f

# Full teardown (keeps model data in the volume)
docker compose down

# Full cleanup — removes container, image, and model data
docker compose down --rmi local --volumes
```

---

## Updating Ollama

```bash
# Rebuild with the latest ollama/ollama base image
docker compose build --pull
docker compose up -d
```

---

## VSCode / Continue setup (manual steps)

The installer handles these automatically, but for reference:

1. Install the **Continue** extension (`Continue.continue`)
2. Open `~/.continue/config.json` — template is in `config/continue-config.json`
3. In VSCode, open the Continue panel (`Ctrl+Shift+L`)
4. Select **Qwen3 32B (Local)** from the model dropdown
5. Click the **Agent** toggle to enable autonomous file editing and terminal use

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `nvidia-smi` not found | Reboot after driver install, then re-run `install.sh` |
| GPU not accessible in Docker | `sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker` |
| Ollama API not responding | `docker start ollama` or `docker compose up -d` |
| Continue can't connect | Confirm `OLLAMA_PORT` in `.env` matches `apiBase` in `~/.continue/config.json` |
| Model OOM / slow | Switch to a smaller size: `bash scripts/manage-models.sh pull qwen3:14b` |
| Port 11434 already in use | Change `OLLAMA_PORT=11435` in `.env` and update `~/.continue/config.json` |

---

## License

MIT
