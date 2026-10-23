#!/bin/sh
set -eu

IMAGE_NAME="${IMAGE_NAME:-dockuwiki:2026-07-14c-php8.4.27}"
PLATFORMS="${PLATFORMS:-linux/amd64}"
OUTPUT_MODE="${OUTPUT_MODE:---load}"

# For a registry build use, for example:
+# PLATFORMS=linux/amd64,linux/arm64 OUTPUT_MODE=--push IMAGE_NAME=registry/dockuwiki:tag ./build.sh
docker buildx build \
    --platform "$PLATFORMS" \
    "$OUTPUT_MODE" \
    --tag "$IMAGE_NAME" \
    .
