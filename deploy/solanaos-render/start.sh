#!/bin/sh
set -eu
port=${PORT:-10000}
case "$port" in ''|*[!0-9]*) echo 'invalid PORT' >&2; exit 2;; esac
# Do not expose the upstream control API directly.
unset OPENROUTER_API_KEY
sed "s/RENDER_LISTEN_PORT/$port/" /etc/solanaos-preview.conf.template >/etc/nginx/conf.d/default.conf
nginx -t
solanaos-control-api -addr 127.0.0.1:18789 &
api=$!
nginx -g 'daemon off;' &
proxy=$!
trap 'kill "$api" "$proxy" 2>/dev/null || true' EXIT
trap 'exit 143' TERM
trap 'exit 130' INT
while kill -0 "$api" 2>/dev/null && kill -0 "$proxy" 2>/dev/null; do sleep 1; done
exit 1
