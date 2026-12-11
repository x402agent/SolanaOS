#!/usr/bin/env bash
set -euo pipefail
umask 077

export SOLANAOS_HOME="${SOLANAOS_HOME:-/data/solanaos}"
export SOLANAOS_CONFIG="${SOLANAOS_CONFIG:-$SOLANAOS_HOME/config.json}"
export SOLANA_WALLET_KEY_PATH="${SOLANA_WALLET_KEY_PATH:-$SOLANAOS_HOME/wallet/agent-wallet.json}"
export SOLANAOS_SOUL_PATH="${SOLANAOS_SOUL_PATH:-/app/SOUL.md}"
export SOLANAOS_SKILLS_DIR="${SOLANAOS_SKILLS_DIR:-/app/skills}"

PORT="${PORT:-18800}"
WEB_FLAGS=(${SOLANAOS_WEB_FLAGS:-})
DAEMON_FLAGS=(${SOLANAOS_DAEMON_FLAGS:---no-ooda})
SOLANAOS_BIN="${SOLANAOS_BIN:-/app/solanaos}"
SOLANAOS_WEB_BIN="${SOLANAOS_WEB_BIN:-/app/solanaos-web}"

export GATEWAY_AUTH_MODE="${GATEWAY_AUTH_MODE:-token}"
case "$GATEWAY_AUTH_MODE" in
  token) : "${GATEWAY_AUTH_TOKEN:?Set GATEWAY_AUTH_TOKEN as a Fly secret before starting}" ;;
  password) : "${GATEWAY_AUTH_PASSWORD:?Set GATEWAY_AUTH_PASSWORD as a Fly secret before starting}" ;;
  *) echo '[fly-start] public console requires token or password authentication' >&2; exit 1 ;;
esac
export OODA_MODE="${OODA_MODE:-simulated}"

mkdir -p \
  "$SOLANAOS_HOME" \
  "$(dirname "$SOLANAOS_CONFIG")" \
  "$SOLANAOS_HOME/wallet" \
  "$SOLANAOS_HOME/registry" \
  "$SOLANAOS_HOME/workspace/vault/decisions" \
  "$SOLANAOS_HOME/workspace/vault/lessons" \
  "$SOLANAOS_HOME/workspace/vault/trades" \
  "$SOLANAOS_HOME/workspace/vault/research" \
  "$SOLANAOS_HOME/workspace/vault/inbox"

if [[ ! -f "$SOLANAOS_CONFIG" ]]; then
  printf '{"ooda":{"mode":"simulated"}}\n' > "$SOLANAOS_CONFIG"
fi

pids=()

cleanup() {
  for pid in "${pids[@]:-}"; do
    kill "$pid" 2>/dev/null || true
  done
  wait || true
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ "${SOLANAOS_FLY_START_DAEMON:-true}" == "true" ]]; then
  echo "[fly-start] starting SolanaOS daemon"
  "$SOLANAOS_BIN" daemon ${DAEMON_FLAGS[@]+"${DAEMON_FLAGS[@]}"} &
  pids+=("$!")
fi

if [[ "${SOLANAOS_FLY_START_GATEWAY:-false}" == "true" ]]; then
  echo "[fly-start] starting native TCP gateway on ${SOLANAOS_FLY_GATEWAY_BIND:-0.0.0.0}:${SOLANAOS_FLY_GATEWAY_PORT:-18790}"
  "$SOLANAOS_BIN" gateway start \
    --no-tailscale \
    --bind "${SOLANAOS_FLY_GATEWAY_BIND:-0.0.0.0}" \
    --port "${SOLANAOS_FLY_GATEWAY_PORT:-18790}" &
  pids+=("$!")
fi

echo "[fly-start] starting SolanaOS web console on 0.0.0.0:${PORT}"
"$SOLANAOS_WEB_BIN" --public --no-browser --port "${PORT}" ${WEB_FLAGS[@]+"${WEB_FLAGS[@]}"} "$SOLANAOS_CONFIG" &
pids+=("$!")

while true; do
  for pid in "${pids[@]}"; do
    if ! kill -0 "$pid" 2>/dev/null; then
      status=0
      wait "$pid" || status=$?
      echo "[fly-start] service exited (pid $pid, status $status); stopping remaining services" >&2
      if [[ "$status" -eq 0 ]]; then
        status=1
      fi
      exit "$status"
    fi
  done
  sleep 1
done
