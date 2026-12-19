#!/usr/bin/env bash
# Run beside app.yaml. Keep the original container stopped and intact.
set -euo pipefail
umask 077
mode=${1:?Expected loader, palladium, paltools or admin}
[[ $# == 2 || ( $# == 3 && $mode == paltools && $3 == dashboard ) ]] || {
  echo "Usage: bash trial.sh MODE LAB [dashboard] (dashboard requires paltools)" >&2
  exit 2
}
root=$(realpath -e "${2:?Expected private trial directory}")
[[ $(basename "$root") =~ ^palworld-test-[a-zA-Z0-9]+$ ]] || {
  echo "Use the mktemp directory described in the runbook" >&2
  exit 1
}
[[ $(docker inspect -f '{{.State.Status}}' palworld) == exited ]] || {
  echo "Stop the original Palworld container first" >&2
  exit 1
}
if docker container inspect palworld-trial >/dev/null 2>&1; then
  echo "Collect logs and remove the previous trial container first" >&2
  exit 1
fi

[[ $mode == loader || $mode == palladium || $mode == paltools || $mode == admin ]] || { echo "Use loader, palladium, paltools or admin" >&2; exit 2; }
export PALWORLD_MODE="$mode" PALWORLD_VERSION=v2.8.2-linux
export PALWORLD_MEMORY=8g PALWORLD_RESERVATION=4g PALWORLD_CPUS=3
export PALWORLD_TRIAL_PATH="$root/server"
export PALWORLD_TRIAL_VOLUME="$(basename "$root")"
dir=$PALWORLD_TRIAL_PATH
[[ -d $dir && ! -L $dir ]]
original=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld)
device=$(docker volume inspect -f '{{.Options.device}}' "$original")
[[ -d $device && $original != "$PALWORLD_TRIAL_VOLUME" && ! $dir -ef $device ]]
live=$(realpath -e "$device")
if [[ $dir/ == "$live/"* || $live/ == "$dir/"* || -L $dir/Pal || -L $dir/Pal/Saved ]]; then
  echo "Keep the trial tree separate from production and copy the save directories directly." >&2
  exit 1
fi
if docker volume inspect "$PALWORLD_TRIAL_VOLUME" >/dev/null 2>&1; then
  mount=$(docker volume inspect -f '{{.Options.device}}' "$PALWORLD_TRIAL_VOLUME")
  [[ $mount == "$dir" ]] || { echo "Trial volume points elsewhere" >&2; exit 1; }
fi

[[ -d $dir/Pal/Saved/SaveGames && -s $dir/steamapps/appmanifest_2394010.acf && -x $dir/PalServer.sh ]]
linked=$(find "$dir/Pal/Saved" \( -type l -o \( -type f -links +1 \) \) -print -quit)
[[ -z $linked ]] || { echo "Trial saves must be independent copies without symlinks or hard links." >&2; exit 1; }
grep -Eq '"buildid"[[:space:]]+"27199143"' "$dir/steamapps/appmanifest_2394010.acf" || {
  echo "This trial targets Steam build 27199143. Review loader compatibility for the installed build." >&2
  exit 1
}
# A user-defined bridge retains its IPAM settings. Never recreate it or infer
# port bindings from the base Compose file, which may lack host overrides.
fail_network() {
  echo "Cannot safely reuse Palworld's UDP bindings or dedicated bridge. Inspect the stopped original." >&2
  exit 1
}
network=$(docker inspect -f '{{range $name, $_ := .NetworkSettings.Networks}}{{println $name}}{{end}}' palworld)
[[ $network =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ && $network != bridge ]] || fail_network
[[ $(docker network inspect -f '{{.Driver}}' "$network") == bridge ]] || fail_network
export PALWORLD_TRIAL_NETWORK="$network"

# Read only the two port settings from the original environment.
port_setting() {
  docker inspect -f '{{range .Config.Env}}{{if eq (index (split . "=") 0) "'"$1"'"}}{{println .}}{{end}}{{end}}' palworld
}
valid_port() {
  [[ $1 =~ ^[1-9][0-9]{0,4}$ && $1 -le 65535 ]]
}
query=$(port_setting QUERY_PORT)
public=$(port_setting PUBLIC_PORT)
export PALWORLD_QUERY_PORT="${query#QUERY_PORT=}" PALWORLD_PORT="${public#PUBLIC_PORT=}"
valid_port "$PALWORLD_QUERY_PORT" && valid_port "$PALWORLD_PORT" || fail_network
[[ $PALWORLD_QUERY_PORT != 8211 ]] || fail_network

# Accept only RFC1918, loopback or shared address space (NetBird). Existing
# wildcard bindings are supported for legacy modes only.
private_ip() {
  [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
  local a b c d
  IFS=. read -r a b c d <<< "$1"
  (( 10#$b <= 255 && 10#$c <= 255 && 10#$d <= 255 &&
     (10#$a == 10 || 10#$a == 127 || (10#$a == 192 && 10#$b == 168) ||
      (10#$a == 172 && 10#$b >= 16 && 10#$b <= 31) ||
      (10#$a == 100 && 10#$b >= 64 && 10#$b <= 127)) ))
}
bindings=$(docker inspect -f '{{range $port, $list := .HostConfig.PortBindings}}{{range $list}}{{printf "%s|%s|%s\n" $port .HostIp .HostPort}}{{end}}{{end}}' palworld)
options=()
game=0
query=0
while IFS='|' read -r target ip published; do
  valid_port "$published" || fail_network
  case "$target" in
    8211/udp) [[ $game == 0 ]] || fail_network; game=1 ;;
    "$PALWORLD_QUERY_PORT/udp") [[ $query == 0 ]] || fail_network; query=1 ;;
    *) fail_network ;;
  esac
  if [[ $mode != paltools && ( -z $ip || $ip == 0.0.0.0 ) ]]; then
    options+=(--publish "${ip:+$ip:}$published:$target")
  else
    private_ip "$ip" || fail_network
    options+=(--publish "$ip:$published:$target")
  fi
done <<< "$bindings"
[[ $game == 1 ]] || fail_network
if [[ $mode == paltools ]]; then
  options+=(-e PALTOOLS_TRIAL=true)
  if [[ ${3:-} == dashboard ]]; then
    # Mount a fresh private mailbox only. Never mount the game's control
    # bridge, logs, saves or credentials into the dashboard.
    uid=$(sed -n 's/^PUID=//p' .env)
    gid=$(sed -n 's/^PGID=//p' .env)
    [[ $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[1-9][0-9]*$ && $root != *:* &&
       $(stat -c %a "$root") == 700 && ! -e $root/bridge && ! -L $root/bridge ]] || {
      echo "Use a fresh mode-700 trial and explicit numeric PUID/PGID in .env" >&2
      exit 1
    }
    export PALTOOLS_MAILBOX="$root/bridge"
    export PALTOOLS_BRIDGE_KEY="$root/bridge.key"
    [[ ! -e $PALTOOLS_BRIDGE_KEY && ! -L $PALTOOLS_BRIDGE_KEY ]] || exit 1
  else
    options+=(-e PALTOOLS_BRIDGE=)
  fi
else
  export PALWORLD_TRIAL_GAMEDATA=false
fi

compose=(docker compose -f app.yaml -f overrides/trial.yaml)
if [[ ${3:-} == dashboard ]]; then
  compose+=(-f paltools/deploy/bridge.compose)
fi
"${compose[@]}" build palworld
docker run --rm -i --network none --user steam --entrypoint python3 bunyx-palworld-trial:local - < config/check-loader.py
[[ $(docker inspect -f '{{.State.Status}}' palworld) == exited ]] || fail_network
if [[ ${3:-} == dashboard ]]; then
  mkdir -m 700 "$root/bridge"
  chown "$uid:$gid" "$root/bridge"
  openssl rand -hex 32 > "$PALTOOLS_BRIDGE_KEY"
  chmod 400 "$PALTOOLS_BRIDGE_KEY"
  chown "$uid:$gid" "$PALTOOLS_BRIDGE_KEY"
fi
"${compose[@]}" run -d --no-deps "${options[@]}" --name palworld-trial palworld
