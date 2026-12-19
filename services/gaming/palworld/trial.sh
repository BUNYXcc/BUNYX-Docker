#!/usr/bin/env bash
# Run beside app.yaml. Keep the original container stopped and intact.
set -euo pipefail
umask 077
mode=${1:?Expected loader, palladium or admin}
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

[[ $mode == loader || $mode == palladium || $mode == admin ]] || { echo "Use loader, palladium or admin" >&2; exit 2; }
export PALWORLD_MODE="$mode" PALWORLD_VERSION=v2.8.2-linux
export PALWORLD_MEMORY=8g PALWORLD_CPUS=3
export PALWORLD_TRIAL_PATH="$root/server"
export PALWORLD_TRIAL_VOLUME="$(basename "$root")"
dir=$PALWORLD_TRIAL_PATH
[[ -d $dir && ! -L $dir ]]
original=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/palworld"}}{{.Name}}{{end}}{{end}}' palworld)
device=$(docker volume inspect -f '{{.Options.device}}' "$original")
[[ -d $device && $original != "$PALWORLD_TRIAL_VOLUME" && ! $dir -ef $device ]]
if docker volume inspect "$PALWORLD_TRIAL_VOLUME" >/dev/null 2>&1; then
  mount=$(docker volume inspect -f '{{.Options.device}}' "$PALWORLD_TRIAL_VOLUME")
  [[ $mount == "$dir" ]] || { echo "Trial volume points elsewhere" >&2; exit 1; }
fi

[[ -d $dir/Pal/Saved/SaveGames && -s $dir/steamapps/appmanifest_2394010.acf && -x $dir/PalServer.sh ]]
grep -Eq '"buildid"[[:space:]]+"27199143"' "$dir/steamapps/appmanifest_2394010.acf" || {
  echo "This trial targets Steam build 27199143. Review loader compatibility for the installed build." >&2
  exit 1
}
compose=(docker compose -f app.yaml -f overrides/trial.yaml)
"${compose[@]}" build palworld
docker run --rm -i --network none --user steam --entrypoint python3 bunyx-palworld-trial:local - < config/check-loader.py
"${compose[@]}" run -d --no-deps --service-ports --name palworld-trial palworld
