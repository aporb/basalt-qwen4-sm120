#!/bin/bash
# onstart-fast.sh -- Vast.ai provisioning for the prebuilt Basalt Qwen4 sm_120 tree.
#
# Fast path: download the release asset from this repo, install its Python
# requirements, download the 46 GB HF pack, and start the server.
# Fallback: build Basalt at the pinned commit (git + cmake + CUDA 13).
set -euo pipefail

WS=/workspace
mkdir -p "$WS"
# A fresh instance on the same machine can inherit an old /workspace; never let a
# stale READY from a previous rental make the control plane think this one is up.
rm -f "$WS/READY"
T0=$(date +%s)
TS(){ echo "$(date -u +%FT%TZ) +$(( $(date +%s)-T0 ))s $*" | tee -a "$WS/timeline.txt"; }
exec >>"$WS/provision.log" 2>&1
TS "onstart begin"

export DEBIAN_FRONTEND=noninteractive
export HF_HOME="$WS/hf"

REPO="aporb/basalt-qwen4-sm120"
TAG="v1"
ASSET="basalt-qwen4-sm120-cuda130.tar.gz"
SRC_REPO="https://github.com/jesdga95/basalt.git"
SRC_COMMIT="ecbc548c4b"
PACK_REPO="jesdga/Qwen4-35B-A3B-Basalt"
PACK_FILE="Qwen4-35B-A3B-NVFP4.basalt"
PACK_BYTES="46176601478"

apt-get update -qq
apt-get install -y -qq curl ca-certificates python3-venv python3-pip ffmpeg pciutils libjpeg-dev zlib1g-dev openssl >/dev/null
TS "deps"

# A host that cannot reach Hugging Face cannot finish this template; fail fast.
curl -fsSI --connect-timeout 15 --max-time 25 https://huggingface.co >/dev/null || { TS "huggingface unreachable"; exit 1; }
TS "huggingface reachable"

python3 -m venv "$WS/venv"
"$WS/venv/bin/pip" install -q --upgrade pip
TS "venv"

BASALT_ROOT=""
BASALT_BIN=""
if curl -fL --retry 3 --connect-timeout 20 -o "$WS/$ASSET" \
    "https://github.com/$REPO/releases/download/$TAG/$ASSET"; then
  rm -rf "$WS/basalt"
  mkdir -p "$WS/basalt"
  tar xzf "$WS/$ASSET" -C "$WS/basalt"
  rm -f "$WS/$ASSET"
  BASALT_ROOT="$WS/basalt"
  BASALT_BIN="$WS/basalt/bin/basalt"
  "$WS/venv/bin/pip" install -q -r "$WS/basalt/requirements.txt"
  TS "artifact installed"
else
  TS "artifact download failed; building from source"
  apt-get install -y -qq git cmake build-essential >/dev/null
  rm -rf "$WS/basalt-src"
  git clone --filter=blob:none "$SRC_REPO" "$WS/basalt-src"
  git -C "$WS/basalt-src" checkout "$SRC_COMMIT"
  cmake -S "$WS/basalt-src" -B "$WS/basalt-src/build" -DCMAKE_BUILD_TYPE=Release -DBASALT_MODELS=qwen4exp
  cmake --build "$WS/basalt-src/build" -j"$(nproc)"
  BASALT_ROOT="$WS/basalt-src"
  BASALT_BIN="$WS/basalt-src/bin/basalt"
  "$WS/venv/bin/pip" install -q -r "$WS/basalt-src/requirements.txt"
  TS "source build installed"
fi

[ -x "$BASALT_BIN" ] || { TS "basalt binary missing at $BASALT_BIN"; exit 1; }
"$BASALT_BIN" --version
TS "engine verified"

mkdir -p "$WS/models"
PACK="$WS/models/$PACK_FILE"
curl -fL --retry 5 --retry-delay 5 --connect-timeout 20 -C - -o "$PACK" \
  "https://huggingface.co/$PACK_REPO/resolve/main/$PACK_FILE"
SIZE=$(stat -c %s "$PACK")
[ "$SIZE" = "$PACK_BYTES" ] || { TS "pack size $SIZE, expected $PACK_BYTES"; exit 1; }
TS "model"

KEY=$(openssl rand -hex 24)
printf '%s\n' "$KEY" > "$WS/basalt-api-key.txt"
chmod 600 "$WS/basalt-api-key.txt"

cat > "$WS/basalt_config.json" <<JSON
{
  "version": 2,
  "models": [{
    "model": "$PACK",
    "gpu": "0",
    "max-context": 262144,
    "kv": "int8",
    "vision": "dynamic"
  }],
  "engine": {"mmap-experts": true},
  "server": {"host": "0.0.0.0", "port": 8080}
}
JSON

cd "$BASALT_ROOT"
setsid nohup env PATH="$WS/venv/bin:$PATH" "$BASALT_BIN" serve \
  --config "$WS/basalt_config.json" \
  --api-key-file "$WS/basalt-api-key.txt" \
  >>"$WS/basalt-server.log" 2>&1 </dev/null &
TS "server launched"

is_loaded(){ curl -sf -H "Authorization: Bearer $KEY" http://127.0.0.1:8080/v1/models | python3 -c 'import sys,json; d=json.load(sys.stdin); rows=d.get("data") or d.get("models") or []; raise SystemExit(0 if any((m.get("status") or {}).get("value") == "loaded" for m in rows) else 1)'; }
for _ in $(seq 1 360); do
  if is_loaded; then
    sleep 5
    if is_loaded; then
      TS "authenticated /v1/models loaded twice"
      touch "$WS/READY"
      TS "READY"
      exit 0
    fi
  fi
  sleep 5
done
TS "server did not become ready or died after ready"
tail -60 "$WS/basalt-server.log"
exit 1
