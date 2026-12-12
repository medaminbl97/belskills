#!/bin/sh
# Expose a service that runs in Docker through a Cloudflare tunnel.
# cloudflared runs as its own container on the target's Docker network, so it
# reaches the service by its container or compose service name. Works the same
# when the Docker CLI talks to the host through a mounted socket.
#
#   tunnel.sh up   <name> <target-url> [network]   start, print the public URL
#   tunnel.sh url  <name>                           print the public URL again
#   tunnel.sh logs <name>                           follow cloudflared's log
#   tunnel.sh down <name>                           stop and remove
#   tunnel.sh list                                  list running tunnels
#
# Quick tunnel (default): no account, random https://<words>.trycloudflare.com,
# a new URL on every start. Named tunnel: set CLOUDFLARE_TUNNEL_TOKEN (from the
# Cloudflare dashboard); the hostname and target are then set in the dashboard
# and <target-url> is ignored.
#
# Env: CLOUDFLARED_IMAGE (default cloudflare/cloudflared:2025.11.1),
#      TUNNEL_WAIT (seconds to wait for the URL, default 40).
set -eu

IMAGE="${CLOUDFLARED_IMAGE:-cloudflare/cloudflared:2025.11.1}"
WAIT="${TUNNEL_WAIT:-40}"
PREFIX="cf-tunnel-"
LABEL="belskills.cloudflare-tunnel=1"

die() { echo "tunnel: $*" >&2; exit 1; }
usage() { sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

valid_name() {
  case "$1" in
    ''|*[!a-z0-9-]*) die "name must be lowercase letters, digits and dashes: '$1'" ;;
  esac
}

public_url() {
  docker logs "$1" 2>&1 | grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' | tail -n 1
}

cmd_up() {
  [ $# -ge 2 ] || usage
  name=$1; target=$2; network=${3:-}
  valid_name "$name"
  c="$PREFIX$name"
  docker inspect "$c" >/dev/null 2>&1 && die "$c already exists; run: $0 down $name"

  case "$target" in
    http://*|https://*) ;;
    *) die "target must be a URL such as http://gateway:80" ;;
  esac
  case "$target" in
    *://localhost*|*://127.0.0.1*)
      [ -z "$network" ] && echo "tunnel: note: localhost is cloudflared's own container; use the service name and its network, or network 'host' on a Linux Docker host" >&2 ;;
  esac

  set -- run -d --name "$c" --label "$LABEL" --restart no
  [ -n "$network" ] && set -- "$@" --network "$network"

  if [ -n "${CLOUDFLARE_TUNNEL_TOKEN:-}" ]; then
    # Token is passed through the environment, never on the command line.
    docker "$@" -e TUNNEL_TOKEN="$CLOUDFLARE_TUNNEL_TOKEN" "$IMAGE" \
      tunnel --no-autoupdate run >/dev/null
    echo "tunnel: named tunnel $c started; hostname and target come from the Cloudflare dashboard"
    return
  fi

  docker "$@" "$IMAGE" tunnel --no-autoupdate --url "$target" >/dev/null
  i=0
  while [ "$i" -lt "$WAIT" ]; do
    url=$(public_url "$c" || true)
    if [ -n "$url" ]; then
      echo "$url"
      return
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' "$c" 2>/dev/null)" != true ]; then
      docker logs "$c" 2>&1 | tail -n 20 >&2
      die "$c stopped before a URL appeared"
    fi
    sleep 1; i=$((i + 1))
  done
  docker logs "$c" 2>&1 | tail -n 20 >&2
  die "no URL after ${WAIT}s (outbound 443 or 7844 to Cloudflare blocked?)"
}

cmd_url()  { [ $# -eq 1 ] || usage; valid_name "$1"; u=$(public_url "$PREFIX$1" || true); [ -n "$u" ] || die "no quick-tunnel URL for $1"; echo "$u"; }
cmd_logs() { [ $# -eq 1 ] || usage; valid_name "$1"; docker logs -f "$PREFIX$1"; }
cmd_down() {
  [ $# -eq 1 ] || usage; valid_name "$1"
  docker inspect "$PREFIX$1" >/dev/null 2>&1 || die "no tunnel named $1"
  docker rm -f "$PREFIX$1" >/dev/null && echo "tunnel: removed $PREFIX$1"
}
cmd_list() { docker ps -a --filter "label=$LABEL" --format '{{.Names}}\t{{.Status}}\t{{.Networks}}'; }

[ $# -ge 1 ] || usage
command -v docker >/dev/null 2>&1 || die "docker CLI not found"
sub=$1; shift
case "$sub" in
  up) cmd_up "$@" ;;
  url) cmd_url "$@" ;;
  logs) cmd_logs "$@" ;;
  down) cmd_down "$@" ;;
  list) cmd_list ;;
  *) usage ;;
esac
