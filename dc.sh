#!/usr/bin/env bash
# Docker Compose helpers for dns01-proxy (replaces root package.json scripts).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

usage() {
  cat <<'EOF'
Usage: ./dc.sh <command>

  build              Build local image (_build.yml)
  push               Multi-arch build and push (_push.yml)
  up                 Start stack (docker compose up -d)
  down               Stop stack
  restart            down + up
  logs               Follow dns01-proxy logs

  dev                Hot-reload Nuxt (_dev.yml + optional _dev.override.yml)
  dev-down           Stop _dev.yml
  dev-restart        dev-down + dev

  vps                Bind :53 to PUBLIC_IP (_vps.yml)
  vps-down           Stop vps compose
  vps-restart        vps-down + vps

  macvlan            Dedicated LAN IP for :53 (_macvlan.yml → 192.168.2.2)
  macvlan-down       Stop macvlan compose
  macvlan-restart    macvlan-down + macvlan

  list-txt           bun script/list-txt.ts
  generate-password  bun script/generate-password.ts [length]

PUBLIC_IP for vps* defaults to the host IPv4 from `ip route get 1.1.1.1`.
EOF
}

public_ip() {
  if [[ -n "${PUBLIC_IP:-}" ]]; then
    printf '%s' "$PUBLIC_IP"
    return
  fi
  ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p'
}

compose_with_override() {
  local overlay="$1"
  shift
  local -a args=(-f docker-compose.yml)
  if [[ -f docker-compose.override.yml ]]; then
    args+=(-f docker-compose.override.yml)
  fi
  args+=(-f "$overlay")
  docker compose "${args[@]}" "$@"
}

vps_compose() {
  local ip
  ip="$(public_ip)"
  if [[ -z "$ip" ]]; then
    echo "dc.sh: could not detect PUBLIC_IP; set PUBLIC_IP=…" >&2
    exit 1
  fi
  PUBLIC_IP="$ip" compose_with_override _vps.yml "$@"
}

macvlan_compose() {
  compose_with_override _macvlan.yml "$@"
}

# Hot-reload dev stack: _dev.yml plus the optional _dev.override.yml.
dev_compose() {
  local -a args=(-f _dev.yml)
  if [[ -f _dev.override.yml ]]; then
    args+=(-f _dev.override.yml)
  fi
  docker compose "${args[@]}" "$@"
}

cmd="${1:-}"
if [[ -z "$cmd" || "$cmd" == "-h" || "$cmd" == "--help" || "$cmd" == "help" ]]; then
  usage
  exit 0
fi
shift || true

case "$cmd" in
  build)
    docker compose -f _build.yml build "$@"
    ;;
  push)
    docker compose -f _push.yml build --no-cache --push "$@"
    ;;
  up)
    docker compose up -d "$@"
    ;;
  down)
    docker compose down "$@"
    ;;
  restart)
    docker compose down "$@"
    docker compose up -d "$@"
    ;;
  logs)
    docker compose logs -f dns01-proxy "$@"
    ;;
  dev)
    dev_compose up -d --build "$@"
    ;;
  dev-down)
    dev_compose down "$@"
    ;;
  dev-restart)
    dev_compose down "$@"
    dev_compose up -d --build "$@"
    ;;
  vps)
    vps_compose up -d "$@"
    ;;
  vps-down)
    vps_compose down "$@"
    ;;
  vps-restart)
    vps_compose down "$@"
    vps_compose up -d "$@"
    ;;
  macvlan)
    macvlan_compose up -d "$@"
    ;;
  macvlan-down)
    macvlan_compose down "$@"
    ;;
  macvlan-restart)
    macvlan_compose down "$@"
    macvlan_compose up -d "$@"
    ;;
  list-txt)
    bun script/list-txt.ts "$@"
    ;;
  generate-password)
    bun script/generate-password.ts "$@"
    ;;
  *)
    echo "dc.sh: unknown command: $cmd" >&2
    usage >&2
    exit 1
    ;;
esac
