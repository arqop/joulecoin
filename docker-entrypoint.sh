#!/usr/bin/env bash
set -euo pipefail

DATA_DIR="${JOULECOIN_DATA_DIR:-${COIND_DATA_DIR:-/home/joulecoin/.joulecoin}}"
CONF_FILE="${JOULECOIN_CONF:-${COIND_CONF:-$DATA_DIR/joulecoin.conf}}"

RPC_USER="${JOULECOIN_RPC_USER:-${COIND_RPC_USER:-joulecoinrpc}}"
RPC_PASSWORD="${JOULECOIN_RPC_PASSWORD:-${COIND_RPC_PASSWORD:-changeme}}"
P2P_PORT="${JOULECOIN_P2P_PORT:-${COIND_P2P_PORT:-26789}}"
RPC_PORT="${JOULECOIN_RPC_PORT:-${COIND_RPC_PORT:-8844}}"
RPC_ALLOW_IP="${JOULECOIN_RPC_ALLOW_IP:-${COIND_RPC_ALLOW_IP:-172.16.0.0/12}}"
MAXCONNECTIONS="${JOULECOIN_MAXCONNECTIONS:-${COIND_MAXCONNECTIONS:-125}}"
EXTRA_ARGS="${JOULECOIN_EXTRA_ARGS:-${COIND_EXTRA_ARGS:-}}"

mkdir -p "${DATA_DIR}"
chown -R joulecoin:joulecoin /home/joulecoin

if [[ ! -f "${CONF_FILE}" ]]; then
  cat > "${CONF_FILE}" <<EOF
server=1
daemon=0
listen=1
printtoconsole=1

rpcuser=${RPC_USER}
rpcpassword=${RPC_PASSWORD}
rpcallowip=${RPC_ALLOW_IP}
rpcport=${RPC_PORT}

port=${P2P_PORT}
maxconnections=${MAXCONNECTIONS}

# addnode=s1.joulecrypto.net
# addnode=s2.joulecrypto.net
# addnode=s3.joulecrypto.net
# addnode=s4.joulecrypto.net
# addnode=s5.joulecrypto.net
# addnode=s6.joulecrypto.net
# addnode=s7.joulecrypto.net
# addnode=s8.joulecrypto.net
EOF
  chown joulecoin:joulecoin "${CONF_FILE}"
  chmod 600 "${CONF_FILE}"
fi

extra_args=()
if [[ -n "${EXTRA_ARGS}" ]]; then
  read -r -a extra_args <<< "${EXTRA_ARGS}"
fi

if [[ "${1:-}" == "joulecoind" ]]; then
  exec gosu joulecoin joulecoind \
    -datadir="${DATA_DIR}" \
    -conf="${CONF_FILE}" \
    "${extra_args[@]}"
fi

exec "$@"