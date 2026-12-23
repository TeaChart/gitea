{{- include "gitea.require_passwords" . -}}
#!/usr/bin/env bash

set -euo pipefail

{{- if and .Values.runner.enabled }}
echo '==== GENERATE GITEA ACTION TOKEN ===='

token=$(wget -qO- --post-data='' http://{{ .Values.gitea.admin.username }}:{{ .Values.gitea.admin.password }}@gitea:{{ include "gitea.http_port" . }}/api/v1/admin/actions/runners/registration-token | grep -o '"token":[^"]*"[^"]*"' | sed -E 's/".*".*"(.*)"/\1/')
echo ${token} > /token

{{- end }}
