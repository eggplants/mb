# gam / GEEKOM A9 Mega

- Web UI: <http://gam.home.arpa:8080/>
- API key: `mise run gam:api-key`

## Spec

<https://geekom.jp/products/geekom-ai-minipc-a9-mega>

- Ryzen AI Max+ 395
- 128 GB unified memory
- Radeon 8060S
- 2 TB NVMe
- Ubuntu Server 26.10
- [llama.cpp](https://github.com/ggml-org/llama.cpp) with Vulkan backend

## Installed models

| `model` | Build |
|---|---|
| `deepseek-v4.1-flash` | [ISTA-DASLab](https://huggingface.co/ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF) |
| `deepseek-v4.1-flash-uncensored` | [AtomicChat](https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF) |

## Apply

On Ubuntu Desktop, `mb remote gam` uploads this directory and runs `mise bootstrap` in it on gam. `[bootstrap.remote]` and the `gam:*` tasks are in [`conf.d/desktop`](../../conf.d/desktop/mise.desktop.toml).

```bash
mb remote gam --ask-sudo-password --dry-run
mb remote gam --ask-sudo-password

mise run gam:status
mise run gam:logs
mise run gam:test [model]
```

## First setup

```bash
# 1. Setup
mb remote gam --ask-sudo-password

# 2. Reboot gam
ssh -t gam.home.arpa sudo reboot

# 3. At BIOS, set GFX Configuration > Dedicated Graphics Memory to `0.5G`
```

## Use

```bash
export OPENAI_BASE_URL=http://gam.home.arpa:8080/v1
export OPENAI_API_KEY="$(mise run gam:api-key)"
```

[opencode](https://opencode.ai) on macOS, Ubuntu Desktop and Windows: [`opencode.json`](../../dotfiles/opencode/opencode.json) defines the provider `gam`, and [`setup:opencode`](../../shared/tasks/opencode/setup/opencode) fetches the API key into `~/.config/opencode/gam-api-key`.

```bash
opencode
opencode run -m gam/deepseek-v4.1-flash 'Explain this repository'
```

Claude Code:

```bash
ANTHROPIC_BASE_URL=http://gam.home.arpa:8080 ANTHROPIC_AUTH_TOKEN="$(mise run gam:api-key)" \
  ANTHROPIC_MODEL=deepseek-v4.1-flash ANTHROPIC_DEFAULT_HAIKU_MODEL=deepseek-v4.1-flash claude
```

## Tuning

### Configure

Edit `[vars]` in [`mise.toml`](mise.toml), then apply. llama-server restarts and reloads the model.

- `ctx_size`: 131072 tokens (the model takes up to 1M). Lower it if llama-server runs out of memory at load. `limit.context` in [`opencode.json`](../../dotfiles/opencode/opencode.json) repeats it.
- `extra_args`: for every model, e.g. `--reasoning-effort medium` (the template default is high) or `--cache-type-k q8_0`.
- `llama_cpp`: a `bNNNNN` [release](https://github.com/ggml-org/llama.cpp/releases), at least 7 days old.
- `models`: the ids of the models; the first loads at start. Each id needs `<id>_name` (the `model` requests use), `<id>_repo`, `<id>_revision`, `<id>_file` (the first shard, `...-00001-of-0000N.gguf`) and `<id>_engram` (empty if the shards hold the Engram table). llama-server stays off while a new model downloads (about 50 minutes for 230 GB). After removing an id, delete its directory from `/srv/models` by hand. opencode lists the models of [`opencode.json`](../../dotfiles/opencode/opencode.json), so change them there too.

### Speed and memory benchmarks

Measured on 2026-12-27 with llama.cpp b13494, the same for both builds:

- Prompt processing: about 230 tokens per second. A request that starts like the one before it reuses the cached prefix, so only a coding agent's first turn takes minutes.
- Generation: about 20 tokens per second. About 10 with no GPU load in `nvtop` means llama.cpp is running on the CPU.
- Model swap: 72 to 165 s. Only one model fits in memory, so a request for the other waits for the running generation, then for the swap.
- One slot (`--parallel 1`): requests wait for each other.

The IQ1_M weights (121.0 GB) live in the iGPU's GTT, which `ttm.pages_limit` lets grow to 120 GiB. The Engram table (110.6 GB) stays on the SSD. IQ2_XXS (138.8 GB) does not fit; IQ1_S (103.8 GB) would leave room for the 8.5 GB DSpark draft model.

## Notes

- Grow `/srv/models` with `sudo lvextend -r -L +500G ubuntu-vg/models`.
- The API key is in `/etc/llama-server/api-keys`, one key per line. After editing it, `sudo systemctl restart llama-server`.
- With the key, a client can also load, unload and download models (`/models`). Keep port 8080 on the home network.
