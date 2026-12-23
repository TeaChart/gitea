{{/* vim: set filetype=mustache: */}}
{{/*
Expand the name of the chart.
*/}}

{{- /* multiple replicas assertions */ -}}
{{- if gt .Values.replicaCount 1.0 -}}
  {{- fail "When using multiple replicas, a RWX file system is required" -}}
  {{- if eq (get (.Values.persistence.accessModes 0) "ReadWriteOnce") -}}
    {{- fail "When using multiple replicas, a RWX file system is required" -}}
  {{- end }}
  
  {{- if eq (get .Values.gitea.config.indexer "ISSUE_INDEXER_TYPE") "bleve" -}}
    {{- fail "When using multiple replicas, the repo indexer must be set to 'meilisearch' or 'elasticsearch'" -}}
  {{- end }}
  
  {{- if and (eq .Values.gitea.config.indexer.REPO_INDEXER_TYPE "bleve") (eq .Values.gitea.config.indexer.REPO_INDEXER_ENABLED "true") -}}
    {{- fail "When using multiple replicas, the repo indexer must be set to 'meilisearch' or 'elasticsearch'" -}}
  {{- end }}
  
  {{- if eq .Values.gitea.config.indexer.ISSUE_INDEXER_TYPE "bleve" -}}
    {{- (printf "DEBUG: When using multiple replicas, the repo indexer must be set to 'meilisearch' or 'elasticsearch'") | fail -}}
  {{- end }}
{{- end }}

{{- define "gitea.name" -}}
{{- default .TeaChart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "gitea.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .TeaChart.Name .Values.nameOverride -}}
{{- printf "%s" $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "gitea.chart" -}}
{{- printf "%s-%s" .TeaChart.Name .TeaChart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create image name and tag used by the deployment.
*/}}
{{- define "gitea.image" -}}
{{- $fullOverride := .Values.image.fullOverride | default "" -}}
{{- $registry := .Values.global.imageRegistry | default .Values.image.registry -}}
{{- $repository := .Values.image.repository -}}
{{- $separator := ":" -}}
{{- $tag := .Values.image.tag | default .TeaChart.AppVersion -}}
{{- $rootless := ternary "-rootless" "" (.Values.image.rootless) -}}
{{- $digest := "" -}}
{{- if .Values.image.digest }}
    {{- $digest = (printf "@%s" (.Values.image.digest | toString)) -}}
{{- end -}}
{{- if $fullOverride }}
    {{- printf "%s" $fullOverride -}}
{{- else if $registry }}
    {{- printf "%s/%s%s%s%s%s" $registry $repository $separator $tag $rootless $digest -}}
{{- else -}}
    {{- printf "%s%s%s%s%s" $repository $separator $tag $rootless $digest -}}
{{- end -}}
{{- end -}}

{{- define "postgresql.image" -}}
{{- $fullOverride := .Values.postgresql.image.fullOverride | default "" -}}
{{- $registry := .Values.global.imageRegistry | default .Values.postgresql.image.registry -}}
{{- $repository := .Values.postgresql.image.repository -}}
{{- $separator := ":" -}}
{{- $tag := .Values.postgresql.image.tag -}}
{{- $digest := "" -}}
{{- if .Values.postgresql.image.digest }}
    {{- $digest = (printf "@%s" (.Values.postgresql.image.digest | toString)) -}}
{{- end -}}
{{- if $fullOverride }}
    {{- printf "%s" $fullOverride -}}
{{- else if $registry }}
    {{- printf "%s/%s%s%s%s" $registry $repository $separator $tag $digest -}}
{{- else -}}
    {{- printf "%s%s%s%s" $repository $separator $tag $digest -}}
{{- end -}}
{{- end -}}

{{- define "runner.image" -}}
{{- $fullOverride := .Values.runner.image.fullOverride | default "" -}}
{{- $registry := .Values.global.imageRegistry | default .Values.runner.image.registry -}}
{{- $repository := .Values.runner.image.repository -}}
{{- $separator := ":" -}}
{{- $tag := .Values.runner.image.tag -}}
{{- $digest := "" -}}
{{- if .Values.runner.image.digest }}
    {{- $digest = (printf "@%s" (.Values.runner.image.digest | toString)) -}}
{{- end -}}
{{- if $fullOverride }}
    {{- printf "%s" $fullOverride -}}
{{- else if $registry }}
    {{- printf "%s/%s%s%s%s" $registry $repository $separator $tag $digest -}}
{{- else -}}
    {{- printf "%s%s%s%s" $repository $separator $tag $digest -}}
{{- end -}}
{{- end -}}

{{- define "gitea.pull_policy" -}}
{{- get (dict "IfNotPresent" "missing" "Always" "always" "Never" "never") (get . "pullPolicy" | toString) -}}
{{- end -}}

{{- define "gitea.extra_hosts" -}}
{{- range get .Values.global "hostAliases" | default list }}
{{- $ip := .ip }}
{{- range .hostnames }}
- {{ printf "%s=%s" . $ip | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{- /* Compose interpolates label values, so a literal "$" has to be doubled. */ -}}
{{- define "gitea.service_labels" -}}
{{- range $key, $value := get .Values.deployment "labels" | default dict }}
{{ $key | quote }}: {{ ternary $value (toJson $value) (kindIs "string" $value) | replace "$" "$$" | quote }}
{{- end }}
{{- end -}}

{{- /* Every template that reads a password includes this, because the render order is not fixed. */ -}}
{{- define "gitea.require_passwords" -}}
{{- $missing := list -}}
{{- $example := "" -}}
{{- if has (dig "admin" "password" "" .Values.gitea) (list nil "") -}}
  {{- $missing = append $missing "gitea.admin.password" -}}
  {{- $example = "\ngitea:\n  admin:\n    password: \"<password>\"" -}}
{{- end -}}
{{- if and .Values.postgresql.enabled (has (dig "auth" "password" "" .Values.postgresql) (list nil "")) -}}
  {{- $missing = append $missing "postgresql.auth.password" -}}
  {{- $example = printf "%s\npostgresql:\n  auth:\n    password: \"<password>\"" $example -}}
{{- end -}}
{{- if $missing -}}
  {{- fail (printf "missing required values: %s\nSet them in a values file, for example my-values.yaml, and pass it with -f my-values.yaml:\n%s\n\nTo upgrade an existing installation, use the passwords it already has." (join ", " $missing) $example) -}}
{{- end -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "gitea.labels" -}}
com.docker.compose.project: {{ include "gitea.name" . }}
com.docker.compose.service: gitea
{{- end -}}

{{- define "postgresql.dns" -}}
{{- if (index .Values "postgresql").enabled -}}
{{- printf "postgresql:%s" (.Values.postgresql.ports.postgresql | toString) -}}
{{- end -}}
{{- end -}}

{{- /* Expects one of gitea.ports, which may carry a host address such as "127.0.0.1:3000". */ -}}
{{- define "gitea.published_port" -}}
{{- . | toString | regexFind "[0-9]+$" -}}
{{- end -}}

{{- define "gitea.http_port" -}}
{{- include "gitea.inline_configuration.init" . -}}
{{- get .Values.gitea.config.server "HTTP_PORT" | default .Values.service.http.port | toString -}}
{{- end -}}

{{- /* Returns "true" or "". The accepted strings are those of Gitea's ini parser. */ -}}
{{- define "gitea.builtin_ssh" -}}
{{- include "gitea.inline_configuration.init" . -}}
{{- $start := get .Values.gitea.config.server "START_SSH_SERVER" -}}
{{- if or (not (hasKey .Values.gitea.config.server "START_SSH_SERVER")) (kindIs "invalid" $start) -}}
  {{- $start = .Values.image.rootless -}}
{{- end -}}
{{- if has ($start | toString) (list "1" "t" "T" "true" "TRUE" "True" "YES" "yes" "Yes" "y" "ON" "on" "On") -}}
true
{{- end -}}
{{- end -}}

{{- define "gitea.ssh_port" -}}
{{- $builtin := include "gitea.builtin_ssh" . -}}
{{- $port := get .Values.service.ssh "port" -}}
{{- if $builtin -}}
  {{- $port = get .Values.gitea.config.server "SSH_LISTEN_PORT" | default $port -}}
{{- end -}}
{{- $port | default (ternary "2222" "22" (or (ne $builtin "") .Values.image.rootless)) | toString -}}
{{- end -}}

{{- /* The rootful image always starts OpenSSH, so it must stay off the port of the built-in server. */ -}}
{{- define "gitea.openssh_port" -}}
{{- $port := include "gitea.ssh_port" . -}}
{{- if include "gitea.builtin_ssh" . -}}
  {{- $port = ternary "2222" "22" (eq $port "22") -}}
{{- end -}}
{{- $port -}}
{{- end -}}

{{- /* Hostname of a URL without port or IPv6 brackets, empty if it cannot be determined. */ -}}
{{- define "gitea.url_hostname" -}}
{{- regexReplaceAll "^(?:[^/]*//)?(?:[^@/]*@)?(\\[[^\\]]*\\]|[^:/?#%]*).*$" (. | toString) "${1}" | trimPrefix "[" | trimSuffix "]" -}}
{{- end -}}

{{- /* Strips the port from "host:port" and "[ipv6]:port". A bare IPv6 address has no port. */ -}}
{{- define "gitea.strip_port" -}}
{{- $host := regexReplaceAll "^\\[([^\\]]*)\\].*$" (. | toString) "${1}" -}}
{{- regexReplaceAll "^([^:]*):[0-9]*$" $host "${1}" -}}
{{- end -}}

{{- define "gitea.ldap_settings" -}}
{{- $idx := index . 0 }}
{{- $values := index . 1 }}

{{- if not (hasKey $values "bindDn") -}}
{{- $_ := set $values "bindDn" "" -}}
{{- end -}}

{{- if not (hasKey $values "bindPassword") -}}
{{- $_ := set $values "bindPassword" "" -}}
{{- end -}}

{{- $flags := list "notActive" "skipTlsVerify" "allowDeactivateAll" "synchronizeUsers" "attributesInBind" -}}
{{- range $key, $val := $values -}}
{{- if and (ne $key "enabled") (ne $key "existingSecret") -}}
{{- if eq $key "bindDn" -}}
{{- printf "--%s \"${GITEA_LDAP_BIND_DN_%d}\" " ($key | kebabcase) ($idx) -}}
{{- else if eq $key "bindPassword" -}}
{{- printf "--%s \"${GITEA_LDAP_PASSWORD_%d}\" " ($key | kebabcase) ($idx) -}}
{{- else if eq $key "port" -}}
{{- printf "--%s %d " $key ($val | int) -}}
{{- else if has $key $flags -}}
{{- printf "--%s " ($key | kebabcase) -}}
{{- else -}}
{{- printf "--%s %s " ($key | kebabcase) ($val | squote) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "gitea.oauth_settings" -}}
{{- $idx := index . 0 }}
{{- $values := index . 1 }}

{{- if not (hasKey $values "key") -}}
{{- $_ := set $values "key" (printf "${GITEA_OAUTH_KEY_%d}" $idx) -}}
{{- end -}}

{{- if not (hasKey $values "secret") -}}
{{- $_ := set $values "secret" (printf "${GITEA_OAUTH_SECRET_%d}" $idx) -}}
{{- end -}}

{{- range $key, $val := $values -}}
{{- if ne $key "existingSecret" -}}
{{- printf "--%s %s " ($key | kebabcase) ($val | quote) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "gitea.public_protocol" -}}
{{ .Values.gitea.config.server.PROTOCOL }}
{{- end -}}

{{- define "gitea.inline_configuration" -}}
  {{- include "gitea.inline_configuration.init" . -}}
  {{- include "gitea.inline_configuration.defaults" . -}}

  {{- $generals := dict -}}
  {{- $generals_content := list -}}
  {{- $inlines := dict -}}

  {{- range $key, $value := .Values.gitea.config  }}
    {{- if kindIs "map" $value }}
      {{- if gt (len $value) 0 }}
        {{- $section := dict -}}
        {{- $section_content := default list (get $inlines $key) -}}
        {{- range $n_key, $n_value := $value }}
          {{- $section_content = append $section_content (printf "%s=%v" $n_key $n_value) -}}
        {{- end }}
        {{- $_ := set $section "content" (join "\n" $section_content) -}}
        {{- $_ := set $inlines $key $section -}}
      {{- end -}}
    {{- else }}
      {{- if or (eq $key "APP_NAME") (eq $key "RUN_USER") (eq $key "RUN_MODE") -}}
        {{- $generals_content = append $generals_content (printf "%s=%s" $key $value) -}}
      {{- else -}}
        {{- (printf "Key %s cannot be on top level of configuration" $key) | fail -}}
      {{- end -}}
    {{- end }}
  {{- end }}

  {{- if gt (len $generals_content) 0 -}}
    {{- $_ := set $generals "content" (join "\n" $generals_content) -}}
    {{- $_ := set $inlines "_generals_" $generals -}}
  {{- end -}}
  {{- toYaml $inlines -}}
{{- end -}}

{{- define "gitea.configs_path" -}}
  {{- printf "/%s" "env-to-ini-mounts" -}}
{{- end -}}

{{- define "gitea.configs_path.inlines" -}}
  {{- printf "%s/%s" (include "gitea.configs_path" .) "inlines" -}}
{{- end -}}

{{- define "gitea.configs" -}}
  {{- include "gitea.inline_configuration.init" . -}}
  {{- include "gitea.inline_configuration.defaults" . -}}

  {{- $configs := list -}}
  {{- $generals := dict -}}

  {{- range $key, $value := .Values.gitea.config  }}
    {{- if kindIs "map" $value }}
      {{- if gt (len $value) 0 }}
        {{- $config := dict -}}
        {{- $_ := set $config "source" $key -}}
        {{- $_ := set $config "target" (printf "%s/%s" (include "gitea.configs_path.inlines" .) $key) -}}
        {{- $configs = append $configs $config -}}
      {{- end -}}
    {{- else }}
      {{- if or (eq $key "APP_NAME") (eq $key "RUN_USER") (eq $key "RUN_MODE") -}}
        {{- $_ := set $generals "source" "_generals_" -}}
        {{- $_ := set $generals "target" (printf "%s/%s" (include "gitea.configs_path.inlines" .) "_generals_") -}}
        {{- $configs = append $configs $generals -}}
      {{- else -}}
        {{- (printf "Key %s cannot be on top level of configuration" $key) | fail -}}
      {{- end -}}
    {{- end }}
  {{- end }}

  {{- toYaml $configs -}}
{{- end -}}

{{- define "gitea.inline_configuration.init" -}}
  {{- if not (get .Values.gitea "config") -}}
    {{- $_ := set .Values.gitea "config" dict -}}
  {{- end -}}
  {{- $config := .Values.gitea.config -}}
  {{- range list "cache" "server" "metrics" "database" "security" "repository" "oauth2" "session" "queue" "queue.issue_indexer" "indexer" -}}
    {{- if not (get $config .) -}}
      {{- $_ := set $config . dict -}}
    {{- end -}}
  {{- end -}}
{{- end -}}

{{- define "gitea.inline_configuration.defaults" -}}
  {{- include "gitea.inline_configuration.defaults.server" . -}}
  {{- include "gitea.inline_configuration.defaults.database" . -}}

  {{- if not (get .Values.gitea.config.repository "ROOT") -}}
    {{- $_ := set .Values.gitea.config.repository "ROOT" "/data/git/gitea-repositories" -}}
  {{- end -}}
  {{- if not (get .Values.gitea.config.security "INSTALL_LOCK") -}}
    {{- $_ := set .Values.gitea.config.security "INSTALL_LOCK" "true" -}}
  {{- end -}}
  {{- if not (hasKey .Values.gitea.config.metrics "ENABLED") -}}
    {{- $_ := set .Values.gitea.config.metrics "ENABLED" .Values.gitea.metrics.enabled -}}
  {{- end -}}
  {{- /* redis queue */ -}}
  {{- if (get (get .Values "redis-cluster" | default dict) "enabled") -}}
    {{- $_ := set .Values.gitea.config.queue "TYPE" "redis" -}}
    {{- $_ := set .Values.gitea.config.queue "CONN_STR" (include "redis.dns" .) -}}
    {{- $_ := set .Values.gitea.config.session "PROVIDER" "redis" -}}
    {{- $_ := set .Values.gitea.config.session "PROVIDER_CONFIG" (include "redis.dns" .) -}}
    {{- $_ := set .Values.gitea.config.cache "ADAPTER" "redis" -}}
    {{- $_ := set .Values.gitea.config.cache "HOST" (include "redis.dns" .) -}}
  {{- else -}}
    {{- if not (get .Values.gitea.config.session "PROVIDER") -}}
      {{- $_ := set .Values.gitea.config.session "PROVIDER" "memory" -}}
    {{- end -}}
    {{- if not (get .Values.gitea.config.session "PROVIDER_CONFIG") -}}
      {{- $_ := set .Values.gitea.config.session "PROVIDER_CONFIG" "" -}}
    {{- end -}}
    {{- if not (get .Values.gitea.config.queue "TYPE") -}}
      {{- $_ := set .Values.gitea.config.queue "TYPE" "level" -}}
    {{- end -}}
    {{- if not (get .Values.gitea.config.queue "CONN_STR") -}}
      {{- $_ := set .Values.gitea.config.queue "CONN_STR" "" -}}
    {{- end -}}
    {{- if not (get .Values.gitea.config.cache "ADAPTER") -}}
      {{- $_ := set .Values.gitea.config.cache "ADAPTER" "memory" -}}
    {{- end -}}
    {{- if not (get .Values.gitea.config.cache "HOST") -}}
      {{- $_ := set .Values.gitea.config.cache "HOST" "" -}}
    {{- end -}}
  {{- end -}}
  {{- if not (get .Values.gitea.config.indexer "ISSUE_INDEXER_TYPE") -}}
     {{- $_ := set .Values.gitea.config.indexer "ISSUE_INDEXER_TYPE" "db" -}}
  {{- end -}}
{{- end -}}

{{- define "gitea.inline_configuration.defaults.server" -}}
  {{- $_ := set .Values.gitea.config.server "HTTP_PORT" (include "gitea.http_port" .) -}}
  {{- if not (get .Values.gitea.config.server "PROTOCOL") -}}
    {{- $_ := set .Values.gitea.config.server "PROTOCOL" "http" -}}
  {{- end -}}
  {{- if not (get .Values.gitea.config.server "DOMAIN") -}}
    {{- if not (get .Values.gitea.config.server "ROOT_URL") -}}
      {{- $_ := set .Values.gitea.config.server "ROOT_URL" (printf "%s://127.0.0.1:%s/" (include "gitea.public_protocol" .) (include "gitea.published_port" .Values.gitea.ports.http)) -}}
    {{- end -}}
    {{- $_ := set .Values.gitea.config.server "DOMAIN" (include "gitea.url_hostname" .Values.gitea.config.server.ROOT_URL | default "127.0.0.1") -}}
  {{- end -}}
  {{- if not (get .Values.gitea.config.server "ROOT_URL") -}}
    {{- $host := regexReplaceAll "^([0-9a-fA-F.]*:[0-9a-fA-F.]*:[0-9a-fA-F:.]*)$" (.Values.gitea.config.server.DOMAIN | toString) "[${1}]" -}}
    {{- $_ := set .Values.gitea.config.server "ROOT_URL" (printf "%s://%s" (include "gitea.public_protocol" .) $host) -}}
  {{- end -}}
  {{- if not (get .Values.gitea.config.server "SSH_DOMAIN") -}}
    {{- $_ := set .Values.gitea.config.server "SSH_DOMAIN" (include "gitea.strip_port" .Values.gitea.config.server.DOMAIN) -}}
  {{- end -}}
  {{- if not (get .Values.gitea.config.server "SSH_PORT") -}}
    {{- $_ := set .Values.gitea.config.server "SSH_PORT" (include "gitea.published_port" .Values.gitea.ports.ssh) -}}
  {{- end -}}
  {{- $_ := set .Values.gitea.config.server "SSH_LISTEN_PORT" (include "gitea.ssh_port" .) -}}
  {{- if or (not (hasKey .Values.gitea.config.server "START_SSH_SERVER")) (kindIs "invalid" (get .Values.gitea.config.server "START_SSH_SERVER")) -}}
    {{- /* environment-to-ini never removes keys, so "false" has to replace the "true" of an earlier rootless install. */ -}}
    {{- $_ := set .Values.gitea.config.server "START_SSH_SERVER" (ternary "true" "false" .Values.image.rootless) -}}
  {{- end -}}
  {{- if not (hasKey .Values.gitea.config.server "APP_DATA_PATH") -}}
    {{- $_ := set .Values.gitea.config.server "APP_DATA_PATH" "/data" -}}
  {{- end -}}
  {{- if not (hasKey .Values.gitea.config.server "ENABLE_PPROF") -}}
    {{- $_ := set .Values.gitea.config.server "ENABLE_PPROF" false -}}
  {{- end -}}
{{- end -}}

{{- define "gitea.inline_configuration.defaults.database" -}}
  {{- if (index .Values "postgresql" "enabled") -}}
    {{- $_ := set .Values.gitea.config.database "DB_TYPE"   "postgres" -}}
    {{- if not (get .Values.gitea.config.database "HOST") -}}
      {{- $_ := set .Values.gitea.config.database "HOST"      (include "postgresql.dns" .) -}}
    {{- end -}}
    {{- $_ := set .Values.gitea.config.database "NAME"      .Values.postgresql.auth.database -}}
    {{- $_ := set .Values.gitea.config.database "USER"      .Values.postgresql.auth.username -}}
    {{- $_ := set .Values.gitea.config.database "PASSWD"    .Values.postgresql.auth.password -}}
  {{- end -}}
{{- end -}}

{{- define "gitea.init-additional-mounts" -}}
  {{- /* Honor the deprecated extraVolumeMounts variable when defined */ -}}
  {{- if gt (len .Values.extraInitVolumeMounts) 0 -}}
    {{- toYaml .Values.extraInitVolumeMounts -}}
  {{- else if gt (len .Values.extraVolumeMounts) 0 -}}
    {{- toYaml .Values.extraVolumeMounts -}}
  {{- end -}}
{{- end -}}

{{- define "gitea.container-additional-mounts" -}}
  {{- /* Honor the deprecated extraVolumeMounts variable when defined */ -}}
  {{- if gt (len .Values.extraContainerVolumeMounts) 0 -}}
    {{- toYaml .Values.extraContainerVolumeMounts -}}
  {{- else if gt (len .Values.extraVolumeMounts) 0 -}}
    {{- toYaml .Values.extraVolumeMounts -}}
  {{- end -}}
{{- end -}}

{{- define "gitea.serviceAccountName" -}}
{{ .Values.serviceAccount.name | default (include "gitea.fullname" .) }}
{{- end -}}
