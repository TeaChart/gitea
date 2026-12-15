# Gitea for TeaChart
English | [简体中文](README.zh-CN.md) | [日本語](README.ja.md)

Deploy Gitea with Docker Compose using [TeaChart](https://github.com/TeaChart/teachart/blob/main/README.md). The chart includes PostgreSQL and Gitea Runner for Gitea Actions by default.

| Service | Role |
| --- | --- |
| `gitea-init` | Prepares the data directories and writes `app.ini`. |
| `gitea-config` | Runs database migrations and creates the administrator or updates the existing administrator's password. |
| `gitea` | Serves the web UI, API and Git over HTTP and SSH. |
| `postgresql` | Hosts the Gitea database. With `postgresql.enabled: false`, the chart omits this service and its automatic connection settings. Configure your own database under `gitea.config.database`. |
| `runner` | Requests a registration token using the administrator account and runs Actions jobs through Docker. With `runner.enabled: false`, the chart provides no runner. Jobs need another compatible runner. |

The first two services exit after successful setup. The other enabled services keep running.

## Prerequisites

Use a Linux host with TeaChart and Docker installed. The three Gitea services mount `/etc/timezone` and `/etc/localtime`. The runner needs `/var/run/docker.sock`, which grants access to the host Docker daemon. Verify these paths exist before installing. Only Linux hosts are supported. Docker Desktop on macOS and Windows is unverified.

## Install

Work in a dedicated project directory. Register the chart repository once.

```sh
teachart repo add gitea https://github.com/TeaChart/gitea
```

**Both default passwords are public. You must override `gitea.admin.password` and `postgresql.auth.password` before installing.** Save the following as `my-values.yaml` and replace both placeholders with different long, randomly generated passwords. Use letters and digits for the admin password because the runner script embeds it directly in a URL. Keep this file and the generated `.teachart/` directory private.

```yaml
gitea:
  admin:
    password: "REPLACE_WITH_RANDOM_ADMIN_PASSWORD"
postgresql:
  auth:
    password: "REPLACE_WITH_RANDOM_DATABASE_PASSWORD"
```

```sh
teachart install gitea -f my-values.yaml
```

Once Gitea is ready, open <http://localhost:3000> and sign in as `gitea_admin` with your new admin password. If you changed `gitea.admin.username`, use that name instead. Under **Site Administration > Actions > Runners**, check that `gitea_runner` is online.

## Uninstall

Run this command from the same project directory.

```sh
teachart uninstall
```

TeaChart removes the containers and cleans up `.teachart/` by default. The host data and configuration directories remain.

## Configuration reference

The tables list the settings in [values.yaml](values.yaml). Password entries link to their exact public defaults. Settings marked unused have no effect on the generated Compose services.

### Global

| Key | Default | Description |
| --- | --- | --- |
| `global.imageRegistry` | `""` | Overrides the registry for all three images unless an image has a full override. |
| `global.imagePullSecrets` | `[]` | Registry credentials list (unused). |
| `global.storageClass` | `""` | Storage class (unused). |
| `global.hostAliases` | `[]` | Extra host mappings (unused). |

### Service

| Key | Default | Description |
| --- | --- | --- |
| `service.http.port` | `3000` | Container HTTP port and default Gitea HTTP listener. |
| `service.ssh.port` | `22` | Container target for the host SSH port. |

### Image

| Key | Default | Description |
| --- | --- | --- |
| `image.registry` | `""` | Gitea registry. |
| `image.repository` | `gitea/gitea` | Repository for all three Gitea services. |
| `image.tag` | `""` | Falls back to `appVersion` in [Chart.yaml](Chart.yaml), currently `28.4.0`. |
| `image.digest` | `""` | Digest appended after `@` to pin the image. |
| `image.pullPolicy` | `IfNotPresent` | Pull policy (unused). |
| `image.rootless` | `true` | Adds `-rootless` to the generated tag and selects rootless setup and SSH defaults. |
| `image.fullOverride` | `""` | Complete image reference. Match `image.rootless` to this image separately. |

### Deployment

| Key | Default | Description |
| --- | --- | --- |
| `deployment.env` | `[]` | Extra `NAME=value` entries for `gitea-init` and `gitea-config` only. |
| `deployment.terminationGracePeriodSeconds` | `60` | Shutdown grace period in seconds (unused). |
| `deployment.labels` | `{}` | Deployment labels (unused). |
| `deployment.annotations` | `{}` | Deployment annotations (unused). |

### Signing

| Key | Default | Description |
| --- | --- | --- |
| `signing.enabled` | `false` | Sets `GNUPGHOME` in both setup services. The chart does not import a key. |
| `signing.gpgHome` | `/data/git/.gnupg` | GPG directory when enabled. |
| `signing.privateKey` | `""` | Inline signing key (unused). |
| `signing.existingSecret` | `""` | Signing secret name (unused). |

### Gitea

| Key | Default | Description |
| --- | --- | --- |
| `gitea.volumes.data` | `./gitea` | Host directory mounted at `/data`. |
| `gitea.ports.http` | `3000` | Published HTTP port on the host. |
| `gitea.ports.ssh` | `2222` | Published SSH port on the host. |
| `gitea.admin.username` | `gitea_admin` | Administrator login used for setup and runner registration. |
| `gitea.admin.password` | [values.yaml#L96](https://github.com/TeaChart/gitea/blob/514cea7cb98ea78f7dc04e65c5d15443975af972/values.yaml#L96) | Administrator password synchronized during setup. Override it. |
| `gitea.admin.email` | `"gitea@local.domain"` | Email used when creating the administrator. |
| `gitea.metrics.enabled` | `false` | Default for `ENABLED` in `[metrics]`. |
| `gitea.metrics.serviceMonitor.enabled` | `false` | ServiceMonitor switch (unused). |
| `gitea.config.server.SSH_PORT` | `22` | SSH port advertised in clone URLs. |
| `gitea.config.server.SSH_LISTEN_PORT` | `2222` | Port for the built-in SSH listener. |
| `gitea.ssh.logLevel` | `"INFO"` | OpenSSH log level (unused). |
| `gitea.ssh.image.repository` | `gitea/gitea` | SSH image repository (unused). |
| `gitea.ssh.image.tag` | `nightly` | SSH image tag (unused). |
| `gitea.ssh.image.rootless` | `false` | SSH image rootless mode (unused). |

#### How `gitea.config` becomes `app.ini`

Each mapping under `gitea.config` names an INI section. Its entries become `KEY=value` lines. For example, `gitea.config.server.SSH_PORT` produces `SSH_PORT=22` in `[server]` by default. Only `APP_NAME`, `RUN_USER` and `RUN_MODE` are allowed as top-level scalar keys. They go in the INI root.

[The template helpers](templates/_helpers.tpl) fill in defaults and mount each nonempty section as a Compose config. With PostgreSQL enabled, they set the database type, name, user and password and supply a host if missing. [The initialization script](templates/scripts/gitea/config_environment.sh) converts entries to uppercase `GITEA__SECTION__KEY` variables (`GITEA____KEY` at the root), restores preset `GITEA__` variables with higher priority and runs `environment-to-ini` to write `/data/gitea/conf/app.ini`.

### PostgreSQL

| Key | Default | Description |
| --- | --- | --- |
| `postgresql.enabled` | `true` | Includes the database service and configures Gitea to use PostgreSQL. |
| `postgresql.image.registry` | `""` | PostgreSQL registry. |
| `postgresql.image.repository` | `postgres` | PostgreSQL image repository. |
| `postgresql.image.tag` | `"19.0"` | PostgreSQL image tag. |
| `postgresql.image.digest` | `""` | Digest to pin the image. |
| `postgresql.image.pullPolicy` | `IfNotPresent` | Pull policy (unused). |
| `postgresql.image.fullOverride` | `""` | Complete PostgreSQL image reference. |
| `postgresql.auth.password` | [values.yaml#L146](https://github.com/TeaChart/gitea/blob/514cea7cb98ea78f7dc04e65c5d15443975af972/values.yaml#L146) | Database password for initialization and Gitea connections. Override it. |
| `postgresql.auth.database` | `gitea` | Initial database name. |
| `postgresql.auth.username` | `gitea` | Database user for Gitea. |
| `postgresql.ports.postgresql` | `5432` | Port in Gitea's default database address and `POSTGRES_PORT`. No host port is published. |
| `postgresql.primary.persistence.size` | `10Gi` | Storage request (unused). |
| `postgresql.volumes.data` | `./postgresql/data` | Host directory mounted at `/var/lib/postgresql`. |

### Gitea Runner

After conversion to Helm, the runner uses `runner.kubernetes.labels` (for example, `ubuntu-latest:kubernetes://node:24-bookworm`) to run each job in a separate pod in the release namespace. The chart grants the `runner` service account the [required permissions](https://docs.gitea.com/runner/installation/kubernetes#job-pods). This requires Kubernetes 1.30 or later and no Docker daemon. Docker Compose ignores `x-kubernetes` and continues to use `runner.labels`.

**Upgrading from chart 0.0.2.** Only if the runner logs show that it cannot load or use its previous registration, delete `./runner/data/.runner` and restart the runner container. Once it re-registers, go to **Site Administration > Actions > Runners** in Gitea and remove the old offline entry matching `runner.name` (default `gitea_runner`).

| Key | Default | Description |
| --- | --- | --- |
| `runner.enabled` | `true` | Includes the Actions runner. |
| `runner.name` | `gitea_runner` | Name shown in Gitea after registration. |
| `runner.image.registry` | `""` | Runner registry. |
| `runner.image.repository` | `gitea/runner` | Runner image repository. |
| `runner.image.tag` | `"6.2.0"` | Runner image tag. |
| `runner.image.digest` | `""` | Digest to pin the image. |
| `runner.image.pullPolicy` | `IfNotPresent` | Pull policy (unused). |
| `runner.image.fullOverride` | `""` | Complete runner image reference. |
| `runner.volumes.data` | `./runner/data` | Host directory for runner state at `/data`. |
| `runner.volumes.config` | `./runner/config` | Host directory for `/config`. Startup regenerates `/config/config.yaml`. |
| `runner.labels` | `ubuntu-latest:docker://node:24-bookworm,ubuntu-24.04:docker://node:24-bookworm,ubuntu-22.04:docker://node:24-bookworm` | Comma-separated mappings from workflow labels to job images. |

## Known issues

- **Runner and public HTTP URLs.** Keep `service.http.port` at `3000` because the runner uses `http://gitea:3000` for token retrieval and registration. Changing `gitea.ports.http` alone leaves public links and HTTP clone URLs on port `3000` because the default `DOMAIN` and `ROOT_URL` derive from the internal port. Set `gitea.config.server.ROOT_URL` to the URL users can reach, for example `http://git.example.com:8080/` when publishing port `8080` directly.
- **Schema mismatch.** [values.schema.json](values.schema.json) describes `gitea.admin_username`, `gitea.admin_password` and `mysql`. The chart uses nested `gitea.admin` settings and PostgreSQL. Follow [values.yaml](values.yaml) for available settings.
- **Relative paths.** `./gitea`, `./postgresql/data`, `./runner/data` and `./runner/config` resolve against the TeaChart project directory, which defaults to the working directory. Reuse that directory to retain access to your data.
- **Rootless SSH.** The default port mapping targets container port `22`, while the built-in SSH server listens on `2222`. For the default rootless image, set `service.ssh.port` and `gitea.config.server.SSH_PORT` to `2222` to match the listener and published port. `SSH_DOMAIN` inherits `DOMAIN`, which includes the HTTP port by default. For valid SSH clone URLs, set `gitea.config.server.SSH_DOMAIN` to a reachable hostname without a port, such as `git.example.com` or `localhost` for local access.
