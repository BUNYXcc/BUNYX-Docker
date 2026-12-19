#!/usr/bin/env bash
# Run from services/gaming/palworld on the local Docker host.
set -euo pipefail
umask 077
fail() { echo "$1" >&2; exit 1; }
[[ $# == 3 && ( $1 == up || $1 == down ) ]] || fail 'Expected up|down LAB PRIVATE'
TRIAL_LAB=$(realpath -m "$2")
TRIAL_PRIVATE=$(realpath -m "$3")
[[ $(basename "$TRIAL_LAB") =~ ^palworld-test-[A-Za-z0-9]+$ &&
   $TRIAL_LAB != *:* && $TRIAL_PRIVATE != *:* ]] || fail 'Use an isolated trial and private paths'
export TRIAL_LAB TRIAL_PRIVATE
here="$(realpath -e paltools/deploy)"
compose=(docker compose --env-file /dev/null -p bunyx-paltools-trial -f "$here/dashboard.compose")
if [[ $1 == down ]]; then
  # Teardown must also work after the trial stops or NetBird disconnects.
  export TRIAL_UID=65532 TRIAL_GID=65532 PALTOOLS_NAME=offline.example.com
  export PALTOOLS_NETBIRD_IP=127.0.0.1 PALTOOLS_AUTHENTIK_UID=offline TRIAL_OWNER=offline
  exec "${compose[@]}" down
fi

for dir in "$TRIAL_PRIVATE" "$TRIAL_LAB"; do
  [[ -d $dir && $(stat -c '%a:%u' "$dir") == "700:$EUID" ]] || fail 'Require private mode 700 directories owned by the operator'
done
[[ -d $TRIAL_PRIVATE/art && ! -L $TRIAL_PRIVATE/art ]] || fail "Prepare a private art directory (may be empty)"
for file in dashboard.env fullchain.pem privkey.pem outpost-ca.pem; do
  [[ -s $TRIAL_PRIVATE/$file && -f $TRIAL_PRIVATE/$file && ! -L $TRIAL_PRIVATE/$file ]] || fail "Missing private $file"
done
setting() {
  sed -n "s/^$1=//p" "$TRIAL_PRIVATE/dashboard.env"
}
PALTOOLS_NAME=$(setting PALTOOLS_NAME)
PALTOOLS_NETBIRD_IP=$(setting PALTOOLS_NETBIRD_IP)
PALTOOLS_AUTHENTIK_UID=$(setting PALTOOLS_AUTHENTIK_UID)
interface=$(setting PALTOOLS_NETBIRD_INTERFACE)
outpost=$(setting OUTPOST_IP)
port=$(setting OUTPOST_PORT)
name=$(setting OUTPOST_NAME)
export PALTOOLS_NAME PALTOOLS_NETBIRD_IP PALTOOLS_AUTHENTIK_UID

valid_dns() { [[ $1 =~ ^[a-z0-9-]+(\.[a-z0-9-]+)+$ ]]; }
valid_ipv4() {
  [[ $1 =~ ^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$ ]] || return 1
  local a b c d
  IFS=. read -r a b c d <<< "$1"
  (( a <= 255 && b <= 255 && c <= 255 && d <= 255 ))
}
netbird_ip() {
  valid_ipv4 "$1" && [[ $1 =~ ^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\. ]]
}
valid_dns "$PALTOOLS_NAME" && valid_dns "$name" &&
  [[ $PALTOOLS_AUTHENTIK_UID =~ ^[A-Za-z0-9_-]{1,128}$ && $interface =~ ^[A-Za-z0-9_.-]+$ ]] || fail 'Check DNS names, owner UID and interface'
netbird_ip "$PALTOOLS_NETBIRD_IP" || fail 'Require the host NetBird 100.64.0.0/10 address'
ip -o -4 addr show dev "$interface" | grep -F " inet $PALTOOLS_NETBIRD_IP/" >/dev/null || fail 'NetBird address absent'
valid_ipv4 "$outpost" && [[ $port =~ ^[1-9][0-9]{0,4}$ && $port -le 65535 ]] &&
  { netbird_ip "$outpost" || [[ $outpost =~ ^(10|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\. ]]; } || fail 'Require private outpost address'

game_setting() {
  docker inspect -f '{{range .Config.Env}}{{if eq (index (split . "=") 0) "'"$1"'"}}{{println .}}{{end}}{{end}}' palworld-trial | cut -d= -f2-
}
mount=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/bridge"}}{{.Source}}{{end}}{{end}}' palworld-trial)
[[ $(docker inspect -f '{{.State.Running}}' palworld-trial) == true &&
   $(game_setting PALTOOLS_TRIAL) == true && $(game_setting PALTOOLS_BRIDGE) == /bridge &&
   $mount == "$TRIAL_LAB/bridge" && -d $mount && ! -L $mount ]] || fail 'Require the matching dashboard-enabled trial'
TRIAL_UID=$(game_setting PUID)
TRIAL_GID=$(game_setting PGID)
TRIAL_OWNER=$(game_setting PALWORLD_PALLADIUM_ADMINS)
export TRIAL_UID TRIAL_GID TRIAL_OWNER
[[ $TRIAL_UID =~ ^[1-9][0-9]*$ && $TRIAL_GID =~ ^[1-9][0-9]*$ &&
   $TRIAL_OWNER =~ ^[0-9a-fA-F]{32}$ && ! $TRIAL_OWNER =~ ^0+$ &&
   $(stat -c '%a:%u:%g' "$mount") == "700:$TRIAL_UID:$TRIAL_GID" ]] || fail 'Check trial user, mailbox and sole owner ID'

cd "$TRIAL_LAB"
if [[ ! -e state ]]; then
  mkdir -m 700 state
  chown "$TRIAL_UID:$TRIAL_GID" state
fi
[[ -d state && ! -L state && $(stat -c '%a:%u:%g' state) == "700:$TRIAL_UID:$TRIAL_GID" ]] || fail 'Check private ledger ownership'
# A fresh gateway credential per run. Avoid argv, environment, logs and Git.
work=$(mktemp -d .render-XXXXXX)
trap 'rm -f "$work/gateway" "$work/nginx.conf"; rmdir "$work"' EXIT
openssl rand -hex 32 > "$work/gateway"
sed -f - "$here/nginx.conf.in" > "$work/nginx.conf" <<SED
s/__NAME__/$PALTOOLS_NAME/g
s/__OUTPOST_NAME__/$name/g
s/__OUTPOST__/$outpost:$port/g
s/__KEY__/$(cat "$work/gateway")/g
SED
chmod 400 "$work/gateway" "$work/nginx.conf"
chown "$TRIAL_UID:$TRIAL_GID" "$work/gateway" "$work/nginx.conf"
mv -fT "$work/gateway" gateway
mv -fT "$work/nginx.conf" nginx.conf
"${compose[@]}" config --quiet
"${compose[@]}" run --rm --no-deps gateway -t
"${compose[@]}" up -d --build --force-recreate
"${compose[@]}" ps
