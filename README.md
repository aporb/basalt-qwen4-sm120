# basalt-qwen4-sm120

Prebuilt **Basalt** engine for **Qwen4-35B-A3B** on an **RTX 5090 (sm_120, CUDA 13)**, packaged as a 97 MB release asset for fast Vast.ai cold starts.

This is the same pattern as [`aporb/qwen4-strata-sm86`](https://github.com/aporb/qwen4-strata-sm86): a small public repo whose release asset is the compiled engine, while the model pack stays on Hugging Face.

## Why

The Basalt `v0.6.2` release binary predates Qwen4 support. The Qwen4 pack loads with the current source build, but the prebuilt v0.6.2 engine stops with:

```
error: expert layout: layer 0 blob is 1769488 B but its formats make 2764816
```

This artifact is built from Basalt `main` at commit `ecbc548c4b` (2026-12-04), with `-DBASALT_MODELS=qwen4exp`, and tested on an RTX 5090 32 GB.

## Asset

| | |
|---|---|
| Release | `v1` |
| Asset | `basalt-qwen4-sm120-cuda130.tar.gz` |
| Size | 97 MB |
| SHA-256 | `eb8a8ed55ee43d66f27be36bd4ff5c8679a1352dd6455d90dae86714405d315c` |
| Build | Basalt `ecbc548c4b`, CUDA 13.0.1, `BASALT_MODELS=qwen4exp` |
| Contents | `bin/{basalt,basalt-bench,basalt-probe,basalt-vision}`, `serve/`, `data/`, `tools/`, `requirements.txt` |

The model pack is separate: [`jesdga/Qwen4-35B-A3B-Basalt`](https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt), `Qwen4-35B-A3B-NVFP4.basalt`, **46,176,601,478 bytes**.

## Vast.ai template

Template name: `qwen4-5090-basalt` (template id 826630 at the time of writing). Image:

```
nvidia/cuda:13.0.1-devel-ubuntu24.04
```

Port map: `-p 8080:8080`; launch as SSH; disk 150 GB.

The onstart is [`onstart-fast.sh`](onstart-fast.sh). It downloads this release asset, installs the Python requirements, downloads the HF pack, generates a fresh API key, starts Basalt with `--max-context 262144 --kv int8 --vision dynamic`, and waits for an authenticated `GET /v1/models` before touching `/workspace/READY`.

If the release asset is unavailable, the script falls back to building the pinned commit from source. That path needs `git`, `cmake`, and `build-essential`, and adds several minutes.

## Measured cold start

On a South Korea RTX 5090 host with ~630 Mbps down:

| Phase | Time |
|---|---:|
| onstart begin → deps + artifact | ~1 min |
| 46 GB pack download | ~10 min |
| server ready | ~11 min 30 s total |

The artifact removes the source compile; the 46 GB pack is still the dominant cost.

## License

Provisioner and packaging scripts: MIT. Basalt is MIT. The model files are derived from Qwen4 and remain under the Qwen licence.
