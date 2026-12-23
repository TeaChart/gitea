#!/usr/bin/env bash
# Renders the chart with different values and checks the resulting Compose project.
# Usage: [TEACHART=/path/to/teachart] tests/render.sh

set -euo pipefail

TEACHART=${TEACHART:-teachart}
TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CHART_DIR=$(dirname "$TESTS_DIR")

WORK_DIR=$(mktemp -d)
trap 'rm -rf "$WORK_DIR"' EXIT

random_hex() {
  od -An -N16 -tx1 /dev/urandom | tr -d ' \n'
}

ADMIN_PASSWORD="admin$(random_hex)"
DB_PASSWORD="db$(random_hex)"

cat >"$WORK_DIR/admin.yaml" <<EOF
gitea:
  admin:
    password: "$ADMIN_PASSWORD"
EOF
cat >"$WORK_DIR/db.yaml" <<EOF
postgresql:
  auth:
    password: "$DB_PASSWORD"
EOF
BOTH=(-f "$WORK_DIR/admin.yaml" -f "$WORK_DIR/db.yaml")

case_name=''

begin() {
  case_name=$1
  echo "=== $case_name"
}

redact() {
  sed -e "s/$ADMIN_PASSWORD/***/g" -e "s/$DB_PASSWORD/***/g"
}

fail() {
  echo "FAIL: $case_name: $1" | redact >&2
  exit 1
}

lint() {
  "$TEACHART" lint --format json "$@" >"$WORK_DIR/stdout" 2>"$WORK_DIR/stderr"
}

# Leaves the Compose project in project.json. The CLI prints one line before and one after it.
render() {
  if ! lint "$@" "$CHART_DIR"; then
    redact <"$WORK_DIR/stderr" >&2
    fail "the chart was rejected"
  fi
  sed '1d;$d' "$WORK_DIR/stdout" >"$WORK_DIR/project.json"
  jq -e '.services.gitea' "$WORK_DIR/project.json" >/dev/null ||
    fail "the output of $TEACHART lint is not a Compose project"
}

# Usage: rejected TEXT ARGS... The error must contain the extended regular expression TEXT.
rejected() {
  local text=$1
  shift
  if lint "$@" "$CHART_DIR"; then
    fail "the chart was accepted, expected an error matching '$text'"
  fi
  if ! cat "$WORK_DIR/stdout" "$WORK_DIR/stderr" | grep -Eq -- "$text"; then
    redact <"$WORK_DIR/stderr" >&2
    fail "the error does not match '$text'"
  fi
}

# Usage: expect DESCRIPTION EXPECTED JQ_FILTER
expect() {
  local actual
  actual=$(jq -r "$3" "$WORK_DIR/project.json") || fail "$1: cannot be read"
  [[ $actual == "$2" ]] || fail "$1: expected '$2', got '$actual'"
}

expect_server() {
  expect "[server] $1" "$2" \
    ".configs.server.content | split(\"\\n\")[] | select(startswith(\"$1=\")) | ltrimstr(\"$1=\")"
}

# Usage: expect_port PUBLISHED CONTAINER
expect_port() {
  expect "mapping of host port $1" "$1:$2" \
    ".services.gitea.ports[] | select((.published | tostring) == \"$1\") | \"\\(.published):\\(.target)\""
}

expect_env() {
  expect "$1 of service $2" "$3" ".services[\"$2\"].environment[\"$1\"]"
}

begin 'missing passwords are reported by key'
rejected 'missing required values: gitea\.admin\.password$' -f "$WORK_DIR/db.yaml"
rejected 'missing required values: postgresql\.auth\.password$' -f "$WORK_DIR/admin.yaml"
rejected 'missing required values: gitea\.admin\.password, postgresql\.auth\.password$'

begin 'external database needs only the admin password'
render -f "$WORK_DIR/admin.yaml" --set postgresql.enabled=false
expect 'postgresql service' false '.services | has("postgresql")'
expect 'dependencies of gitea' 'gitea-config gitea-init' '.services.gitea.depends_on | keys | join(" ")'

begin 'Gitea waits for gitea-init to finish'
render "${BOTH[@]}"
expect 'gitea-config on gitea-init' service_completed_successfully '.services["gitea-config"].depends_on["gitea-init"].condition'
expect 'gitea on gitea-init' service_completed_successfully '.services.gitea.depends_on["gitea-init"].condition'
expect 'gitea on gitea-config' service_started '.services.gitea.depends_on["gitea-config"].condition'
expect 'gitea on postgresql' service_started '.services.gitea.depends_on.postgresql.condition'

begin 'SSH mapping, rootless'
render "${BOTH[@]}"
expect_port 2222 2222
expect_server SSH_LISTEN_PORT 2222
expect_server START_SSH_SERVER true

begin 'SSH mapping, rootful'
render "${BOTH[@]}" --set image.rootless=false
expect_port 2222 22
expect_server SSH_LISTEN_PORT 22
expect_server START_SSH_SERVER false
expect_env SSH_LISTEN_PORT gitea 22

begin 'SSH mapping, rootful with the built-in server'
render "${BOTH[@]}" --set image.rootless=false,gitea.config.server.START_SSH_SERVER=true
expect_port 2222 2222
expect_server SSH_LISTEN_PORT 2222
expect_env SSH_LISTEN_PORT gitea 22

# Usage: regenerates_keys ARGS... Tells whether configure_gitea.sh writes the keys for OpenSSH.
regenerates_keys() {
  "$TEACHART" template "${BOTH[@]}" "$@" "$CHART_DIR" >"$WORK_DIR/templates" 2>"$WORK_DIR/stderr" ||
    fail "the templates cannot be rendered"
  sed -n '/^gitea\/templates\/scripts\/gitea\/configure_gitea\.sh$/,/^gitea\/templates\//{/^gitea admin regenerate keys$/p}' \
    "$WORK_DIR/templates" >"$WORK_DIR/regenerate"
  [[ -s $WORK_DIR/regenerate ]]
}

begin 'authorized_keys is written only for OpenSSH'
regenerates_keys --set image.rootless=false || fail "missing for the rootful image"
regenerates_keys --set image.rootless=false,gitea.admin.username= || fail "missing without an admin username"
if regenerates_keys; then
  fail "present for the rootless image"
fi
if regenerates_keys --set image.rootless=false,gitea.config.server.START_SSH_SERVER=true; then
  fail "present for the built-in server"
fi

begin 'published ports set with --set'
render "${BOTH[@]}" --set gitea.ports.http=8080,gitea.ports.ssh=2200
expect_port 8080 3000
expect_port 2200 2222
expect_server ROOT_URL http://127.0.0.1:8080/
expect_server SSH_PORT 2200
expect_server SSH_DOMAIN 127.0.0.1

begin 'ports render the same from numbers, strings and --set'
PORT_KEYS=(gitea.ports.http=8080 gitea.ports.ssh=2200 service.http.port=8000 service.ssh.port=2022 postgresql.ports.postgresql=5433)
port_values() {
  cat <<EOF
gitea: {ports: {http: ${1}8080$1, ssh: ${1}2200$1}}
service: {http: {port: ${1}8000$1}, ssh: {port: ${1}2022$1}}
postgresql: {ports: {postgresql: ${1}5433$1}}
EOF
}
# The CLI renders into a new temporary directory each time.
without_temp_dir() {
  sed -E 's#[^"]*/teachart-lint[0-9]+#TEMP#g' "$WORK_DIR/project.json"
}
render "${BOTH[@]}" --set "$(IFS=,; echo "${PORT_KEYS[*]}")"
expect_port 8080 8000
expect_port 2200 2022
expect 'database address' true '.configs.database.content | contains("HOST=postgresql:5433\n")'
expect_env GITEA_INSTANCE_URL runner http://gitea:8000
without_temp_dir >"$WORK_DIR/from-set.json"
for quote in '' '"'; do
  port_values "$quote" >"$WORK_DIR/ports.yaml"
  render "${BOTH[@]}" -f "$WORK_DIR/ports.yaml"
  without_temp_dir | cmp -s - "$WORK_DIR/from-set.json" ||
    fail "ports from a file (quote: '$quote') differ from --set"
done

begin 'PostgreSQL port'
render "${BOTH[@]}" --set postgresql.ports.postgresql=5433
expect_env PGPORT postgresql 5433
expect 'exposed port of postgresql' 5433 '.services.postgresql.expose | map(tostring) | join(" ")'
expect 'database address' postgresql:5433 \
  '.configs.database.content | split("\n")[] | select(startswith("HOST=")) | ltrimstr("HOST=")'

begin 'only ROOT_URL'
render "${BOTH[@]}" --set gitea.config.server.ROOT_URL=http://git.example.com:8080/
expect_server ROOT_URL http://git.example.com:8080/
expect_server DOMAIN git.example.com
expect_server SSH_DOMAIN git.example.com

begin 'only DOMAIN'
render "${BOTH[@]}" --set gitea.config.server.DOMAIN=git.example.com
expect_server ROOT_URL http://git.example.com
expect_server SSH_DOMAIN git.example.com

begin 'DOMAIN with a port'
render "${BOTH[@]}" --set gitea.config.server.DOMAIN=git.example.com:8080
expect_server ROOT_URL http://git.example.com:8080
expect_server SSH_DOMAIN git.example.com

begin 'options reach their services'
cat >"$WORK_DIR/options.yaml" <<'EOF'
global:
  hostAliases:
    - ip: 192.0.2.10
      hostnames: [one.example.com, two.example.com]
image:
  pullPolicy: Always
  rootless: false
deployment:
  terminationGracePeriodSeconds: 90
  labels:
    com.example.text: 'a "quoted" $value: #1'
    com.example.number: 12345678
signing:
  enabled: true
  gpgHome: /data/custom/.gnupg
gitea:
  ssh:
    logLevel: DEBUG
postgresql:
  image:
    pullPolicy: Never
runner:
  image:
    pullPolicy: IfNotPresent
EOF
render "${BOTH[@]}" -f "$WORK_DIR/options.yaml"
for service in gitea-init gitea-config gitea; do
  expect "pull_policy of $service" always ".services[\"$service\"].pull_policy"
  expect "extra_hosts of $service" true \
    ".services[\"$service\"].extra_hosts | tostring | contains(\"one.example.com\") and contains(\"two.example.com\") and contains(\"192.0.2.10\")"
  expect_env GNUPGHOME "$service" /data/custom/.gnupg
done
expect 'pull_policy of postgresql' never '.services.postgresql.pull_policy'
expect 'pull_policy of runner' missing '.services.runner.pull_policy'
expect 'stop_grace_period' 1m30s '.services.gitea.stop_grace_period'
# "$$" is how Compose writes a literal "$".
expect 'text label' 'a "quoted" $value: #1' '.services.gitea.labels["com.example.text"] | gsub("\\$\\$"; "$")'
expect 'number label' 12345678 '.services.gitea.labels["com.example.number"]'
expect_env SSH_LOG_LEVEL gitea DEBUG

begin 'complete values.yaml of 0.0.3'
render -f "$TESTS_DIR/fixtures/values-0.0.3.yaml"
expect_port 2222 2222

begin 'SSH settings suggested by the README of 0.0.3'
render "${BOTH[@]}" --set service.ssh.port=2222,gitea.config.server.SSH_PORT=2222
expect_port 2222 2222
expect_server SSH_PORT 2222

begin 'numeric passwords'
cat >"$WORK_DIR/numeric.yaml" <<EOF
gitea: {admin: {password: $((10000000 + RANDOM * RANDOM % 90000000))}}
postgresql: {auth: {password: $((10000000 + RANDOM * RANDOM % 90000000))}}
EOF
render -f "$WORK_DIR/numeric.yaml"
expect 'same database password in Gitea and PostgreSQL' true \
  '.services.postgresql.environment.POSTGRES_PASSWORD as $p | .configs.database.content | split("\n") | index("PASSWD=" + $p) != null'

begin 'value types accepted by 0.0.3'
# YAML reads an unquoted yes as true.
for pair in 'true=true' '"false"=false' 'yes=true' '1=1'; do
  echo "gitea: {metrics: {enabled: ${pair%=*}}}" >"$WORK_DIR/metrics.yaml"
  render "${BOTH[@]}" -f "$WORK_DIR/metrics.yaml"
  expect "[metrics] ENABLED from ${pair%=*}" "ENABLED=${pair#*=}" '.configs.metrics.content'
done
render "${BOTH[@]}" --set runner.labels=1 --set-json 'deployment.env={}'
expect_env GITEA_RUNNER_LABELS runner 1

begin 'values.yaml and values.schema.json have the same keys'
# Lets the CLI parse values.yaml, so that no YAML tool is needed.
mkdir -p "$WORK_DIR/keys/templates"
cp "$CHART_DIR/Chart.yaml" "$CHART_DIR/values.yaml" "$WORK_DIR/keys/"
cat >"$WORK_DIR/keys/templates/compose.yaml" <<'EOF'
services:
  values:
    image: values
    labels:
      values: {{ toJson .Values | replace "$" "$$" | quote }}
EOF
lint "$WORK_DIR/keys" || fail "values.yaml cannot be read"
sed '1d;$d' "$WORK_DIR/stdout" |
  jq -r '.services.values.labels.values | gsub("\\$\\$"; "$") | fromjson
    | paths | select(all(type == "string")) | join(".")' |
  sort >"$WORK_DIR/values.keys"
jq -r 'def keys_of($path): (.properties // {}) | to_entries[]
    | ($path + [.key]) as $p | ($p | join(".")), (.value | keys_of($p));
  keys_of([])' "$CHART_DIR/values.schema.json" | sort >"$WORK_DIR/schema.keys"
[[ -s $WORK_DIR/values.keys ]] || fail "no keys found in values.yaml"
if ! diff "$WORK_DIR/values.keys" "$WORK_DIR/schema.keys" >"$WORK_DIR/keys.diff"; then
  cat "$WORK_DIR/keys.diff" >&2
  fail "keys differ (< only in values.yaml, > only in values.schema.json)"
fi

begin 'image.rootless must be a boolean'
rejected '/image/rootless.*want boolean' "${BOTH[@]}" --set-string image.rootless=false

echo 'All render tests passed.'
