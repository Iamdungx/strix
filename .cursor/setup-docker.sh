#!/usr/bin/env bash
# Cursor Cloud: nested Docker (DinD) helper for OSS Strix scans.
set -euo pipefail

STRIX_IMAGE="${STRIX_IMAGE:-ghcr.io/usestrix/strix-sandbox:1.4.2}"
DOCKERD_LOG="${DOCKERD_LOG:-/tmp/dockerd.log}"

docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  else
    sudo docker "$@"
  fi
}

ensure_daemon_json() {
  if [[ ! -f /etc/docker/daemon.json ]]; then
    sudo mkdir -p /etc/docker
    printf '%s\n' '{"storage-driver":"fuse-overlayfs"}' | sudo tee /etc/docker/daemon.json >/dev/null
  fi
}

docker_ready() {
  docker_cmd info >/dev/null 2>&1
}

start_dockerd() {
  ensure_daemon_json
  if docker_ready; then
    return 0
  fi
  sudo mkdir -p /run/docker
  if command -v service >/dev/null 2>&1; then
    sudo service docker start >/dev/null 2>&1 || true
  fi
  if ! docker_ready; then
    sudo nohup dockerd >"$DOCKERD_LOG" 2>&1 &
  fi
  for _ in $(seq 1 60); do
    if docker_ready; then
      return 0
    fi
    sleep 1
  done
  echo "Docker daemon did not become ready; see $DOCKERD_LOG" >&2
  return 1
}

pull_sandbox_image() {
  if docker_cmd image inspect "$STRIX_IMAGE" >/dev/null 2>&1; then
    echo "Sandbox image already present: $STRIX_IMAGE"
    return 0
  fi
  echo "Pulling sandbox image: $STRIX_IMAGE"
  docker_cmd pull "$STRIX_IMAGE"
}

usage() {
  echo "Usage: $0 {start|warm|pull|info}" >&2
  exit 2
}

cmd="${1:-}"
case "$cmd" in
  start)
    start_dockerd
    ;;
  warm)
    start_dockerd
    pull_sandbox_image
    ;;
  pull)
    start_dockerd
    pull_sandbox_image
    ;;
  info)
    start_dockerd
    docker_cmd info | head -20
    docker_cmd image ls --filter "reference=$STRIX_IMAGE"
    ;;
  *)
    usage
    ;;
esac