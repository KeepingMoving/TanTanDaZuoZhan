#!/bin/bash
set -eu
umask 077

app_dir=$(cd "$(dirname "$0")" && pwd)
wallet_dir=${TANTAN_WALLET_DIR:-/mnt/workspace/tantan-wallets}
runtime_dir=$(mktemp -d)
game_pid=
proxy_pid=
cleanup() {
    trap - EXIT TERM INT HUP
    if [[ -n "$proxy_pid" ]]; then kill -TERM "$proxy_pid" 2>/dev/null || true; fi
    if [[ -n "$game_pid" ]]; then kill -TERM "$game_pid" 2>/dev/null || true; fi
    wait || true
}
trap cleanup EXIT
trap 'exit 143' TERM HUP
trap 'exit 130' INT

install -d -m 700 "$wallet_dir"
game_user=()
if (( EUID == 0 )); then
    chown 1000:1000 "$wallet_dir" "$runtime_dir"
    game_user=(setpriv --reuid=1000 --regid=1000 --clear-groups env USER=tantan LOGNAME=tantan)
fi
export XDG_CONFIG_HOME="$runtime_dir/config" XDG_DATA_HOME="$runtime_dir/data" XDG_CACHE_HOME="$runtime_dir/cache"
"${game_user[@]}" "$app_dir/server" --headless -- --transport=websocket \
    --bind=127.0.0.1 --port=24681 --profile-dir="$wallet_dir" "$@" &
game_pid=$!
nginx -p "$app_dir/" -c "$app_dir/nginx.conf" -g 'daemon off;' &
proxy_pid=$!

# Stop the companion process when the game or the public proxy exits.
wait -n "$game_pid" "$proxy_pid"
exit 1
