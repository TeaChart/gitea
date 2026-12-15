#!/usr/bin/env bash

set -euo pipefail

echo '==== BEGIN GITEA RUNNER CONFIGURATION ===='

gitea-runner --config "$CONFIG_FILE" config init --force
gitea-runner --config "$CONFIG_FILE" config set container.network "{{ .TeaChart.ProjectName }}_gitea"

echo '==== END GITEA RUNNER CONFIGURATION ===='
