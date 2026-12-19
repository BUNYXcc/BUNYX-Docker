#!/usr/bin/env bash
# Run from the Palworld module with the same project as the running service.
set -euo pipefail
umask 077
[[ $# == 2 && ( $1 == backup || $1 == update ) && $2 == /* && -d $2 ]] || {
  echo "Usage: bash maintenance.sh backup|update /absolute/private/backup-directory" >&2
  exit 2
}
compose=(docker compose -f "${PALWORLD_COMPOSE_FILE:-app.yaml}")
id=$("${compose[@]}" ps -aq palworld)
[[ -n $id ]] || { echo "No Palworld container in this project" >&2; exit 1; }
volume=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' "$id")
server=$(docker volume inspect -f '{{.Options.device}}' "$volume")
[[ -d $server/Pal/Saved/SaveGames && -f $server/PalServer.sh && -f $server/steamapps/appmanifest_2394010.acf ]] || {
  echo "Check the mounted installation and save path before maintenance" >&2
  exit 1
}
case "$(realpath "$2")/" in
  "$(realpath "$server")/"*) echo "Store backups outside the server directory" >&2; exit 1 ;;
esac
archive=$(mktemp "$2/palworld-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX.tar.gz")
"${compose[@]}" stop palworld
[[ $(docker inspect -f '{{.State.Running}}' "$id") == false ]]
tar -C "$server" --exclude='./backups' -czf "$archive" .
tar -tzf "$archive" ./Pal/Saved/SaveGames/ >/dev/null
echo "Verified offline archive $archive"
if [[ $1 == update ]]; then
  "${compose[@]}" run --rm --no-deps -T -e UPDATE_ON_BOOT=true -e SETUP_ONLY=true palworld
fi
echo "Server remains stopped. Review logs and build ID before starting."
