#!/bin/bash
# Build the release asset on a working RTX 5090 instance, then upload it from
# the machine that holds the GitHub credentials.
#
# On the instance:
#   cd /workspace/basalt-src
#   tar czf /workspace/basalt-qwen4-sm120-cuda130.tar.gz \
#       bin serve data tools requirements.txt LICENSE THIRD_PARTY_LICENSES README.md
#
# From the workstation:
#   scp -P <ssh-port> root@<host>:/workspace/basalt-qwen4-sm120-cuda130.tar.gz .
#   gh release create v1 basalt-qwen4-sm120-cuda130.tar.gz \
#       --repo aporb/basalt-qwen4-sm120 \
#       --title "Basalt Qwen4 sm_120 build (CUDA 13)" \
#       --notes "Basalt ecbc548c4b, BASALT_MODELS=qwen4exp, CUDA 13.0.1, RTX 5090."
#
# The asset is intentionally not committed to git; it is a release asset.
set -euo pipefail
echo "See the header comments for the build and upload commands."
