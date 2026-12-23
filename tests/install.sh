#!/usr/bin/env bash
# Usage: tests/install.sh rootless|rootful|custom-ports|switch-to-rootful
# TEACHART selects the CLI. DIAGNOSTICS_FILE receives container logs on failure instead of stderr.

set -euo pipefail

die() {
  echo "ERROR: $*" >&2
  exit 1
}

case_name=${1:-}
http_port=3000
ssh_port=2222
case_values=
rootful_values='image:
  rootless: false'
case "$case_name" in
  rootless | switch-to-rootful) ;;
  rootful) case_values=$rootful_values ;;
  custom-ports)
    http_port=8080
    ssh_port=2200
    case_values='service:
  http:
    port: 8000
  ssh:
    port: 2022'
    ;;
  *) die "usage: $0 rootless|rootful|custom-ports|switch-to-rootful" ;;
esac

teachart=${TEACHART:-teachart}
chart_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
for tool in "$teachart" docker curl git jq ssh ssh-keygen timeout; do
  command -v "$tool" >/dev/null || die "$tool is required"
done

random_hex() {
  od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'
}

admin_user=gitea_admin
admin_password="Ci9$(random_hex 16)"
db_password="Ci9$(random_hex 16)"
project_name="gitea-test-$case_name-$(random_hex 4)"
base_url="http://127.0.0.1:$http_port"

work=$(mktemp -d "${TMPDIR:-/tmp}/gitea-test.XXXXXXXX")
project_dir="$work/project"
installed=false
replaced_volumes=

# The passwords reach sed, curl and git through 0600 files because arguments are visible in ps.
mask() {
  sed -u -f "$work/mask.sed"
}

project_containers() {
  docker ps -a --filter "label=com.docker.compose.project=$project_name" "$@"
}

diagnostics() {
  local id name
  echo "Containers of $project_name:"
  project_containers --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
  while read -r id name; do
    echo "--- logs: $name"
    docker logs --timestamps --tail 300 "$id"
  done < <(project_containers --format '{{.ID}} {{.Names}}')
}

cleanup() {
  local status=$? image='' ids
  trap - EXIT
  trap '' INT TERM
  set +e
  if [ "$installed" = true ]; then
    if [ "$status" -ne 0 ]; then
      if [ -n "${DIAGNOSTICS_FILE:-}" ]; then
        diagnostics 2>&1 | mask >"$DIAGNOSTICS_FILE"
      else
        diagnostics 2>&1 | mask >&2
      fi
    fi
    image=$(project_containers --filter label=com.docker.compose.service=postgresql --format '{{.Image}}' | head -n 1)
    if ! "$teachart" uninstall --project-directory "$project_dir" -p "$project_name" --volumes --timeout 10 2>&1 | mask; then
      echo "WARNING: uninstall failed, removing the containers of $project_name directly" >&2
      ids=$(project_containers -q)
      # shellcheck disable=SC2086
      [ -z "$ids" ] || docker rm -f -v $ids >/dev/null
      docker network rm "${project_name}_gitea" >/dev/null 2>&1
    fi
    # shellcheck disable=SC2086
    [ -z "$replaced_volumes" ] || docker volume rm $replaced_volumes >/dev/null 2>&1
  fi
  if ! rm -rf -- "$work" 2>/dev/null; then
    # Containers leave files in the bind mounts that only root can delete.
    [ -z "$image" ] || docker run --rm --pull never --network none --entrypoint rm \
      -v "$work:/work" "$image" -rf /work/project
    rm -rf -- "$work" || echo "WARNING: could not remove $work" >&2
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir "$project_dir"
# A script-wide umask would also make the generated chart scripts unreadable inside the containers.
(
  umask 077
  printf 's/%s/***/g\n' "$admin_password" "$db_password" >"$work/mask.sed"
  printf 'user = "%s:%s"\n' "$admin_user" "$admin_password" >"$work/curlrc"
  printf 'http://%s:%s@127.0.0.1:%s\n' "$admin_user" "$admin_password" "$http_port" >"$work/git-credentials"
  {
    printf 'gitea:\n  admin:\n    password: "%s"\n' "$admin_password"
    if [ "$case_name" = custom-ports ]; then
      printf '  ports:\n    http: %s\n    ssh: %s\n' "$http_port" "$ssh_port"
    fi
    printf 'postgresql:\n  auth:\n    password: "%s"\n' "$db_password"
    [ -z "$case_values" ] || printf '%s\n' "$case_values"
  } >"$work/values.yaml"
)

retry() {
  local attempts=$1 delay=$2 i
  shift 2
  for ((i = 1; i <= attempts; i++)); do
    if "$@"; then
      return 0
    fi
    [ "$i" -eq "$attempts" ] || sleep "$delay"
  done
  return 1
}

api() {
  local method=$1 path=$2
  shift 2
  curl -q --config "$work/curlrc" --noproxy '*' --silent --show-error --fail-with-body --max-time 30 \
    -X "$method" -H 'Content-Type: application/json' "$@" "$base_url/api/v1/$path"
}

web_responds() {
  curl -q --noproxy '*' --silent --fail --max-time 10 --output /dev/null "$base_url/"
}

admin_can_log_in() {
  api GET user >/dev/null 2>&1
}

runner_online() {
  api GET admin/actions/runners 2>/dev/null |
    jq -e 'any(.runners[]?; .status == "online" and (.disabled | not))' >/dev/null 2>&1
}

wait_for_gitea() {
  echo "==> Waiting for $base_url"
  retry 60 5 web_responds || die "$base_url did not respond"
  retry 30 5 admin_can_log_in || die 'the admin user cannot log in with the configured password'
}

latest_commit() {
  local commits
  commits=$(api GET "repos/$admin_user/$repo_name/commits?limit=1") || die "listing commits failed: $commits"
  jq -er '.[0].sha' <<<"$commits" || die 'the repository has no commits'
}

echo "==> Installing $project_name ($case_name)"
installed=true
"$teachart" install --dir "$chart_dir" --project-directory "$project_dir" -p "$project_name" \
  --quiet-pull -f "$work/values.yaml" 2>&1 | mask || die 'teachart install failed'

wait_for_gitea

echo '==> Waiting for the runner'
retry 60 5 runner_online || die 'the runner did not come online'

echo '==> Creating a repository'
repo_name=clone-test
repo=$(api POST user/repos --data \
  "$(jq -n --arg name "$repo_name" '{name: $name, private: true, auto_init: true, default_branch: "main"}')") ||
  die "creating the repository failed: $repo"
clone_url=$(jq -er .clone_url <<<"$repo") || die 'the API returned no clone_url'
ssh_url=$(jq -er .ssh_url <<<"$repo") || die 'the API returned no ssh_url'
commit=$(latest_commit)

echo "clone_url: $clone_url"
echo "ssh_url: $ssh_url"
[[ "$clone_url" == "http://127.0.0.1:$http_port/"* ]] || die "clone_url must use 127.0.0.1:$http_port"
[[ "$ssh_url" =~ ^ssh://[^@/]+@127\.0\.0\.1:$ssh_port/ ]] || die "ssh_url must use 127.0.0.1:$ssh_port"

ssh-keygen -q -t ed25519 -N '' -C "$project_name" -f "$work/id_ed25519"
key=$(api POST user/keys --data "$(jq -n --rawfile key "$work/id_ed25519.pub" '{title: "clone-test", key: $key}')") ||
  die "uploading the SSH key failed: $key"

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
GIT_SSH_COMMAND="ssh -F /dev/null -i '$work/id_ed25519' -o IdentitiesOnly=yes -o IdentityAgent=none"
GIT_SSH_COMMAND+=" -o UserKnownHostsFile='$work/known_hosts' -o GlobalKnownHostsFile=/dev/null"
GIT_SSH_COMMAND+=" -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o ConnectTimeout=10"
export GIT_SSH_COMMAND

clone() {
  rm -rf -- "$2"
  timeout 60 git -c "credential.helper=store --file='$work/git-credentials'" clone --quiet "$1" "$2" 2>&1 | mask
}

check_clone() {
  local transport=$1 url=$2 dir="$work/clone-$1"
  echo "==> Cloning over $transport"
  retry 5 5 clone "$url" "$dir" || die "cloning $url failed"
  [ "$(git -C "$dir" rev-parse HEAD)" = "$commit" ] || die "the $transport clone is not at the initial commit $commit"
  [ -s "$dir/README.md" ] || die "the $transport clone has no README.md"
}

check_clone http "$clone_url"
check_clone ssh "$ssh_url"

inspect_service() {
  local id
  id=$(project_containers -q --filter "label=com.docker.compose.service=$1")
  [ -n "$id" ] || die "there is no $1 container"
  docker inspect --format "$2" "$id"
}

configuration_finished() {
  [ "$(inspect_service gitea-config '{{.State.Status}} {{.State.ExitCode}}')" = 'exited 0' ]
}

push_commit() {
  local dir=$1
  git -C "$dir" -c user.name=test -c user.email=test@example.com commit --quiet --allow-empty -m 'Test push'
  timeout 60 git -C "$dir" push --quiet origin HEAD 2>&1 | mask || die 'pushing over ssh failed'
  [ "$(latest_commit)" = "$(git -C "$dir" rev-parse HEAD)" ] || die 'the pushed commit did not arrive'
}

switch_to_rootful() {
  local rootless_image image restarts state
  rootless_image=$(inspect_service gitea '{{.Config.Image}}')
  [[ "$rootless_image" == *-rootless ]] || die "expected a rootless image before the switch, got $rootless_image"
  # uninstall --volumes misses the anonymous volumes of containers that the upgrade replaced.
  replaced_volumes=$(project_containers -q |
    xargs docker inspect --format '{{range .Mounts}}{{if eq .Type "volume"}}{{println .Name}}{{end}}{{end}}')

  echo '==> Upgrading to the rootful image'
  printf '%s\n' "$rootful_values" >>"$work/values.yaml"
  "$teachart" upgrade --project-directory "$project_dir" -p "$project_name" \
    --quiet-pull -f "$work/values.yaml" 2>&1 | mask || die 'teachart upgrade failed'
  wait_for_gitea
  retry 60 5 configuration_finished || die 'gitea-config did not finish successfully'

  image=$(inspect_service gitea '{{.Config.Image}}')
  [ "$image" = "${rootless_image%-rootless}" ] || die "expected the rootful image after the switch, got $image"
  restarts=$(inspect_service gitea '{{.RestartCount}}')

  # The rootful image has its own SSH host key.
  rm -f -- "$work/known_hosts"
  check_clone http "$clone_url"
  check_clone ssh "$ssh_url"
  echo '==> Pushing over ssh'
  push_commit "$work/clone-ssh"

  state=$(inspect_service gitea '{{.State.Status}} {{.RestartCount}}')
  [ "$state" = "running $restarts" ] || die "the gitea container is not stable: $state, had $restarts restarts"
}

if [ "$case_name" = switch-to-rootful ]; then
  switch_to_rootful
fi

echo "PASS: $case_name"
