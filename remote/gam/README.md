# gam

| Host | Address | Role |
|---|---|---|
| gam | gam.home.arpa | GEEKOM A9 Mega (Ryzen AI Max+ 395, 128 GB unified memory, Radeon 8060S, 2 TB NVMe, Ubuntu 26.10): [llama.cpp](https://github.com/ggml-org/llama.cpp) (Vulkan) serving two builds of DeepSeek V4.1 Flash 1214, picked per request ([Models](#models)) |

- OpenAI-compatible API: `http://gam.home.arpa:8080/v1` (`/v1/chat/completions`, `/v1/responses`)
- Anthropic-compatible API: `http://gam.home.arpa:8080` (`/v1/messages`)
- Web UI: <http://gam.home.arpa:8080/>, with a model selector
- Models: `deepseek-v4.1-flash` and `deepseek-v4.1-flash-uncensored`. Every request names one and needs the API key (`mise run gam:api-key`).

On Ubuntu Desktop, `mb remote gam` sends this directory ([`mise.toml`](mise.toml)) to gam and runs `mise bootstrap` there: `[bootstrap.remote]` and the `gam:*` tasks are in [`conf.d/desktop`](../../conf.d/desktop/mise.desktop.toml). gam itself is not one of mb's machines and has no `~/.config/mise`: `mise bootstrap` there would load it as well, and mb's guard and Ubuntu module would then join this run.

## Apply

```bash
mb remote gam --ask-sudo-password --dry-run
mb remote gam --ask-sudo-password

mise run gam:status
```

## First setup

1. `mb remote gam --ask-sudo-password`. It installs the Vulkan driver and llama.cpp, creates a 1 TiB LV for the models at `/srv/models`, sets `ttm.pages_limit`, creates the API key, and starts downloading the models in the background (463 GB for the two, about 100 minutes).
2. Reboot gam into the BIOS (`ssh -t gam.home.arpa sudo reboot`, then press Del or F2 at the GEEKOM logo). In Aptio Setup, open GFX Configuration and set Dedicated Graphics Memory to its minimum, 0.5G. It is 64GB as shipped, and the OS sees only 61 GiB of the 128 GB. The same reboot applies `ttm.pages_limit`; afterwards `free -g` shows 122 GiB.
3. The download resumes at boot, and llama-server starts when every model is there. Follow both with `mise run gam:logs`.
4. `mise run gam:test [model]` asks for a tool call and prints the speed.

## Use it from a coding agent

OpenAI-compatible agents (Codex CLI, OpenCode, Aider, ...):

```bash
export OPENAI_BASE_URL=http://gam.home.arpa:8080/v1
export OPENAI_API_KEY="$(mise run gam:api-key)"
# model: deepseek-v4.1-flash or deepseek-v4.1-flash-uncensored
```

Claude Code: on Ubuntu Desktop, `mclaude` is set up for gam by `setup:mclaude` ([`conf.d/desktop/tasks/setup/mclaude`](../../conf.d/desktop/tasks/setup/mclaude)), with the key from `mise run gam:api-key` through `apiKeyHelper`. By hand:

```bash
ANTHROPIC_BASE_URL=http://gam.home.arpa:8080 ANTHROPIC_AUTH_TOKEN="$(mise run gam:api-key)" \
  ANTHROPIC_MODEL=deepseek-v4.1-flash ANTHROPIC_DEFAULT_HAIKU_MODEL=deepseek-v4.1-flash claude
```

Claude Code also sends requests for a small model in the background. Without `ANTHROPIC_DEFAULT_HAIKU_MODEL` they ask for a Claude model name and fail with 400; naming the other model of gam there would swap the two back and forth.

The server has one slot (`--parallel 1`): requests wait for each other.

## Speed

Measured on 2026-12-27 with llama.cpp b13494 and ISTA-DASLab's IQ1_M build of 1214. Their 1017 build and AtomicChat's uncensored build measured the same:

| | Tokens per second |
|---|---|
| Prompt processing (2,300 and 7,600 token prompts) | about 230 |
| Generation | about 20 |

1214 returns several tool calls in one response: asked for the weather in three cities, it called `get_weather` three times at once.

A request that starts like the one before it reuses the cached prefix: the second of two requests with the same 7,600 token system prompt processed 4 new tokens in 0.1 s. A coding agent's first turn, with a system prompt of tens of thousands of tokens, takes minutes; later turns process only what is new.

If generation drops to about 10 tokens per second and `nvtop` shows no GPU load, llama.cpp is running on the CPU. The unit waits for udev and passes `--device Vulkan0` so that this fails the start instead: the router checks the device too, exits, and `Restart=` tries again 30 s later.

## Memory

The weights of the IQ1_M build (121.0 GB) live in the iGPU's GTT, which `ttm.pages_limit` lets grow to 120 GiB of the 128 GB. The Engram table (110.6 GB) stays on the SSD: llama.cpp reads only the rows each token needs (`--lazy-mode on`). The IQ2_XXS build (138.8 GB of weights) does not fit. The IQ1_S build (103.8 GB) leaves room for the 8.5 GB DSpark draft model, which IQ1_M does not.

`llama-server.service` has `ConditionMemory=>=110G`, so it stays off while the BIOS still reserves 64 GB.

Tune in [`mise.toml`](mise.toml) `[vars]`, then apply. Both apply to every model:

- `ctx_size`: 131072 tokens (the model takes up to 1M). Lower it if llama-server runs out of memory at load.
- `extra_args`: e.g. `--reasoning-effort medium` (the template default is high; less thinking means shorter turns) or `--cache-type-k q8_0`.

## Upgrade llama.cpp

Set `llama_cpp` in [`mise.toml`](mise.toml) to a newer `bNNNNN` [release](https://github.com/ggml-org/llama.cpp/releases), at least 7 days old (the `vX.Y.Z` releases have no binaries), then apply. The unit's path changes, so mise restarts llama-server.

## Models

llama-server runs in router mode: the request's `model` picks a section of `/etc/llama-server/models.ini`, which mise writes from `models` in [`mise.toml`](mise.toml).

| `model` | Build (DeepSeek V4.1 Flash 1214, IQ1_M) | Notes |
|---|---|---|
| `deepseek-v4.1-flash` | [ISTA-DASLab](https://huggingface.co/ISTA-DASLab/DeepSeek-V4.1-Flash-1214-GSQ-RCO-GGUF) | Loads at start. Benchmarked level with the base model |
| `deepseek-v4.1-flash-uncensored` | [AtomicChat uncensored](https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF) | The refusal direction removed. AtomicChat's own quantization, not benchmarked; in a few prompts it answered Japanese and Russian in kind and did not repeat itself |

Only one fits in memory (`--models-max 1`). A request for the other waits while the loaded one exits (under a second) and the other loads, so clients that alternate between the two keep waiting. Measured on 2026-12-27:

- The uncensored build loaded in 72 s each time. ISTA-DASLab's took 81 s at start, but 160 to 165 s after the uncensored one; the cause is not known (no swap, and the SSD stayed at 37 °C).
- A request for the other model while one is generating is queued, not refused: it waits for that generation to end, then the swap starts. In the test the request for the uncensored build came 8 s into a 73 s generation and returned after 141 s. A request without `model` gets 400 `model name is missing from the request`, and one with an unknown name 400 `model '...' not found`.

To add a model, add an id to `models` and set its five values: `<id>_name` (the `model` requests use), `<id>_repo` and `<id>_revision` on Hugging Face, `<id>_file` and `<id>_engram`, from the repository's file list at that revision:

- `<id>_file` is the first shard (`...-00001-of-0000N.gguf`). llama-model.service downloads every shard of that name, and llama.cpp opens the others next to the first.
- `<id>_engram` is the Engram file, passed with `--ple`. Leave it empty for a repository whose shards hold the Engram table.

The files go to `/srv/models/<repository name>`. A new model has no `.complete` marker yet, so llama-model.service downloads it and llama-server stays off until every model has one (about 50 minutes for 230 GB). The first model in `models` loads at start. To drop a model, remove its id, apply, and delete its directory from `/srv/models` by hand.

## Notes

- `/srv/models` is the LV `ubuntu-vg/models`. Grow it with `sudo lvextend -r -L +500G ubuntu-vg/models`.
- The API key is in `/etc/llama-server/api-keys`, one key per line. To change it, edit the file and `sudo systemctl restart llama-server`.
- With the key, the router's API can also load, unload and download models (`/models`). Keep port 8080 on the home network.
- `nvtop` on gam shows the iGPU's memory and load.
