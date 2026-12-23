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

**`gitea.admin.password` and `postgresql.auth.password` have no defaults, so you must set both.** If one is missing, `teachart install`, `upgrade`, `lint` and `convert` stop with a message naming it. With `postgresql.enabled: false`, only the admin password is required. Save the following as `my-values.yaml` and replace both placeholders with different long, randomly generated passwords. Use only letters and digits, because the runner script embeds the admin password directly in a URL. Keep the quotes, because an unquoted all-digit password is read as a number and can change: `12345678` becomes `1.2345678e+07`. Keep this file and the generated `.teachart/` directory private.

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

Once Gitea is ready, open <http://127.0.0.1:3000> and sign in as `gitea_admin` with your new admin password. If you changed `gitea.admin.username`, use that name instead. Under **Site Administration > Actions > Runners**, check that `gitea_runner` is online. An online runner without a job is shown as **Idle**.

The default addresses only work on the host itself. If other machines need access, set `gitea.config.server.ROOT_URL` as described in [Addresses and ports](#addresses-and-ports).

To update an existing installation, read [Upgrading to 0.1.0](#upgrading-to-010) first.

## Upgrading to 0.1.0

Run every command from the project directory you installed from. If you installed with `-p`, `--project-directory` or `--temp-dir-name`, pass the same flags again.

### 1. Keep the current passwords and upgrade

Earlier versions had public default passwords, and 0.1.0 has none. `teachart upgrade` reuses the values you supplied before, but not the old chart defaults. If you relied on a default password, write the old value into `my-values.yaml` before upgrading. Keep any settings already in the file, and keep any password you had set yourself.

```yaml
gitea:
  admin:
    password: "r8sA8CPHD9!bt6d"
postgresql:
  auth:
    password: "gitea"
```

Fetch the new chart, then upgrade.

```sh
teachart repo update gitea
teachart upgrade -f my-values.yaml
```

- `upgrade` takes no chart name. It uses the chart recorded at installation. Skip `repo update` if you installed from a local chart directory, and update that directory instead.
- If you installed with `--commit`, add `--version latest` to leave that commit.
- If `upgrade` reports that there is no install record, the installation predates install records. Run `teachart install gitea -f my-values.yaml` in the same directory instead.
- If a password is missing, the upgrade stops before it touches any container. The running containers and your data stay as they are.
- If your file has an all-digit password without quotes, leave it exactly as written. Gitea and PostgreSQL already use the converted form, for example `1.2345678e+07` for `12345678`, so adding quotes changes the password. Add them only when you change the password in the next step.

**These two old passwords are public.** If you used either one, change it next.

### 2. Change the passwords

**Admin password.** Set a new `gitea.admin.password` in `my-values.yaml` and upgrade. Setup applies it to the existing account.

```sh
teachart upgrade -f my-values.yaml
```

**Database password.** PostgreSQL reads `postgresql.auth.password` only when it creates the database. **Changing only the values breaks Gitea's database connection**, so change the password in the database first.

1. Find the `postgresql` container in the `CONTAINER` column of `teachart status`. Its name is normally `PROJECT-postgresql-1`, where `PROJECT` is the name of the project directory, or the name you gave with `-p`.

   ```sh
   teachart status
   ```

2. Open a database session in that container. `-n` stops `psql` from saving a command history. If you changed `postgresql.auth.username` or `postgresql.auth.database`, use your own names here and in the next step.

   ```sh
   docker exec -it PROJECT-postgresql-1 psql -n -U gitea -d gitea
   ```

3. At the `psql` prompt, set the new password and leave. Typing it here keeps it out of your shell history. `ALTER ROLE` confirms the change.

   ```sql
   ALTER USER gitea WITH PASSWORD 'REPLACE_WITH_NEW_DATABASE_PASSWORD';
   \q
   ```

4. Set the same password as `postgresql.auth.password` in `my-values.yaml` and upgrade right away. `--force-recreate` is needed here because Gitea otherwise keeps running with the old password.

   ```sh
   teachart upgrade -f my-values.yaml --force-recreate
   ```

If you already changed only the values, run steps 1 to 3 with the password now in `my-values.yaml`. Gitea can then connect again.

**Rolling back past a database password change.** `teachart rollback` restores the old password in the configuration but not in PostgreSQL, so Gitea can no longer connect. Before rolling back, set the old password in the database again with `ALTER USER`, then run `teachart rollback --force-recreate`. If you have already rolled back, you can instead return to the new password with `teachart upgrade -f my-values.yaml --force-recreate`.

### 3. Remove `SSH_PORT: 22` from a full copy of the old values

If your file is a full copy of the old `values.yaml`, delete `SSH_PORT: 22` under `gitea.config.server`. Otherwise SSH clone URLs still show port 22. The other old lines can stay.

Deleting the line is not enough after an earlier install or upgrade, because `upgrade` also reuses the recorded values. Add `--reset-values` once to discard them. Only the values you pass in this command then apply, so make sure the file contains all your settings, including any you previously passed with `--set`.

```sh
teachart upgrade -f my-values.yaml --reset-values --force-recreate
```

### 4. Check the other changes

**Removed options.** Files that still contain these keys are accepted, but the keys are ignored.

- `global.imagePullSecrets` and `global.storageClass`
- `deployment.annotations`
- `gitea.metrics.serviceMonitor`
- `gitea.ssh.image.repository`, `gitea.ssh.image.tag` and `gitea.ssh.image.rootless`
- `postgresql.primary.persistence.size`
- `signing.privateKey` and `signing.existingSecret`

**Stricter types.** [values.schema.json](values.schema.json) now matches `values.yaml`. The following were accepted before and are now rejected. Unquoted numeric passwords are still accepted.

- `"true"` or `"false"` in quotes for `postgresql.enabled` and `signing.enabled`. `"false"` used to count as true. Remove the quotes.
- `1` or `0` for `postgresql.enabled` and `signing.enabled`. Write `true` or `false`.
- `0` for `gitea.ports.http` and `gitea.ports.ssh`, which made Docker choose a random port. Set the port explicitly, because clone URLs use it.
- A protocol suffix in `service.ssh.port`, such as `"22/tcp"`. Write only the number.
- `pullPolicy` values other than `IfNotPresent`, `Always` and `Never`. They used to be ignored.
- Wrong types in other settings that used to be ignored: `deployment.terminationGracePeriodSeconds` must be a whole number without a unit, `deployment.labels` a mapping, `global.hostAliases` a list of entries with `ip` and `hostnames`, and `gitea.ssh.logLevel` a string.

**Newly accepted ports.** `gitea.ports.http` and `gitea.ports.ssh` now accept quoted numbers and a host address, such as `"127.0.0.1:3000"`. Before, they accepted only unquoted numbers. Quoted numbers now also work for `service.http.port` and `postgresql.ports.postgresql`, where they used to produce invalid addresses.

**Behaviour changes.**

- Web and clone addresses now follow `gitea.ports.http` and `gitea.ports.ssh`. Values you set for `ROOT_URL`, `DOMAIN`, `SSH_DOMAIN` or `SSH_PORT` still take precedence. The old workaround of setting both `service.ssh.port` and `SSH_PORT` to `2222` keeps working.
- If you set only `ROOT_URL`, `DOMAIN` is now its hostname. `SSH_DOMAIN` no longer inherits a port from `DOMAIN`.
- `service.ssh.port` now sets the listener as well as the port mapping.
- Stopping Gitea now allows 60 seconds for a clean shutdown (`deployment.terminationGracePeriodSeconds`). Compose's default of 10 seconds applied before.
- These settings had no effect before and now apply, so check any values you already have: the three `pullPolicy` keys, `deployment.labels`, `global.hostAliases` and `gitea.ssh.logLevel`.
- `signing.enabled` now also sets `GNUPGHOME` in the running `gitea` service.

## Uninstall

Run this command from the same project directory.

```sh
teachart uninstall
```

TeaChart removes the containers and cleans up `.teachart/` by default. The host data and configuration directories remain.

## Configuration reference

The tables list the settings in [values.yaml](values.yaml).

### Global

| Key | Default | Description |
| --- | --- | --- |
| `global.imageRegistry` | `""` | Overrides the registry for all three images unless an image has a full override. |
| `global.hostAliases` | `[]` | Extra host names for the three Gitea services. Each entry has an `ip` and a list of `hostnames`. |

### Service

| Key | Default | Description |
| --- | --- | --- |
| `service.http.port` | `3000` | HTTP port inside the container. The runner follows it. See [Addresses and ports](#addresses-and-ports). |
| `service.ssh.port` | `""` | SSH port inside the container. Empty selects `2222` for the rootless image and `22` for the rootful image. A value changes both the listener and the port mapping. |

### Image

| Key | Default | Description |
| --- | --- | --- |
| `image.registry` | `""` | Gitea registry. |
| `image.repository` | `gitea/gitea` | Repository for all three Gitea services. |
| `image.tag` | `""` | Falls back to `appVersion` in [Chart.yaml](Chart.yaml), currently `28.4.0`. |
| `image.digest` | `""` | Digest appended after `@` to pin the image. |
| `image.pullPolicy` | `IfNotPresent` | `IfNotPresent`, `Always` or `Never`. Becomes `missing`, `always` or `never` in Compose's `pull_policy`. |
| `image.rootless` | `true` | Adds `-rootless` to the generated tag and selects rootless setup and SSH defaults. Changing it on an existing installation changes the SSH host key, so clients must remove the old entry from `known_hosts`. |
| `image.fullOverride` | `""` | Complete image reference. Match `image.rootless` to this image separately. |

### Deployment

| Key | Default | Description |
| --- | --- | --- |
| `deployment.env` | `[]` | Extra `NAME=value` entries for `gitea-init` and `gitea-config` only. |
| `deployment.terminationGracePeriodSeconds` | `60` | Seconds the `gitea` service has to shut down before it is killed. |
| `deployment.labels` | `{}` | Labels for the `gitea` service. |

### Signing

| Key | Default | Description |
| --- | --- | --- |
| `signing.enabled` | `false` | Sets `GNUPGHOME` in the three Gitea services. The chart does not import a key. Place your keys in `signing.gpgHome` yourself. |
| `signing.gpgHome` | `/data/git/.gnupg` | GPG directory when enabled. |

### Gitea

| Key | Default | Description |
| --- | --- | --- |
| `gitea.volumes.data` | `./gitea` | Host directory mounted at `/data`. |
| `gitea.ports.http` | `3000` | Published HTTP port on the host. Also used in the default `ROOT_URL`. Add a host address to listen only there, for example `"127.0.0.1:3000"`. |
| `gitea.ports.ssh` | `2222` | Published SSH port on the host. Also the default port in SSH clone URLs. Accepts a host address in the same way. |
| `gitea.admin.username` | `gitea_admin` | Administrator login used for setup and runner registration. |
| `gitea.admin.password` | `""` | **Required.** Administrator password synchronized during setup. Use letters and digits. |
| `gitea.admin.email` | `"gitea@local.domain"` | Email used when creating the administrator. |
| `gitea.metrics.enabled` | `false` | Default for `ENABLED` in `[metrics]`. |
| `gitea.config` | `{}` | Gitea settings written to `app.ini`. |
| `gitea.ssh.logLevel` | `"INFO"` | OpenSSH log level. Applies only to the rootful image using OpenSSH. |

#### Addresses and ports

The chart fills in the following keys under `gitea.config.server`. Values you set yourself take precedence.

| Key | Automatic value |
| --- | --- |
| `ROOT_URL` | `http://127.0.0.1:<port>/` with the port from `gitea.ports.http`. If you set only `DOMAIN`, it is `http://<DOMAIN>` with no port added. |
| `DOMAIN` | `127.0.0.1`. If you set only `ROOT_URL`, it is the hostname from that URL. |
| `SSH_DOMAIN` | `DOMAIN` without its port. |
| `SSH_PORT` | The port from `gitea.ports.ssh`. |

**Access from other machines.** Set `ROOT_URL` to the URL users open. HTTP and SSH clone URLs then use its hostname.

```yaml
gitea:
  config:
    server:
      ROOT_URL: "http://git.example.com:3000/"
```

To apply changes under `gitea.config` to an existing installation, run `teachart upgrade -f my-values.yaml --force-recreate`. Without `--force-recreate`, the running Gitea may keep its old settings.

**SSH server.** The rootless image uses Gitea's built-in SSH server, and the rootful image uses OpenSSH. Setting `gitea.config.server.START_SSH_SERVER` to `true` with the rootful image selects the built-in server, which listens on `2222` by default. With the built-in server, `gitea.config.server.SSH_LISTEN_PORT` takes precedence over `service.ssh.port`.

**HTTP port inside the container.** If you set `gitea.config.server.HTTP_PORT`, it takes precedence over `service.http.port` as the container port. The runner stores the server address when it registers. After changing the container port on an existing installation, delete `./runner/data/.runner` and restart the runner container. Once it re-registers, go to **Site Administration > Actions > Runners** in Gitea and remove the old offline entry matching `runner.name`.

#### How `gitea.config` becomes `app.ini`

Each mapping under `gitea.config` names an INI section. Its entries become `KEY=value` lines. For example, setting `gitea.config.server.LANDING_PAGE` to `explore` produces `LANDING_PAGE=explore` in `[server]`. Only `APP_NAME`, `RUN_USER` and `RUN_MODE` are allowed as top-level scalar keys. They go in the INI root.

[The template helpers](templates/_helpers.tpl) fill in defaults and mount each nonempty section as a Compose config. With PostgreSQL enabled, they set the database type, name, user and password and supply a host if missing. [The initialization script](templates/scripts/gitea/config_environment.sh) converts entries to uppercase `GITEA__SECTION__KEY` variables (`GITEA____KEY` at the root), restores preset `GITEA__` variables with higher priority and runs `environment-to-ini` to write `/data/gitea/conf/app.ini`.

### PostgreSQL

| Key | Default | Description |
| --- | --- | --- |
| `postgresql.enabled` | `true` | Includes the database service and configures Gitea to use PostgreSQL. |
| `postgresql.image.registry` | `""` | PostgreSQL registry. |
| `postgresql.image.repository` | `postgres` | PostgreSQL image repository. |
| `postgresql.image.tag` | `"19.0"` | PostgreSQL image tag. |
| `postgresql.image.digest` | `""` | Digest to pin the image. |
| `postgresql.image.pullPolicy` | `IfNotPresent` | Pull policy, with the same values as `image.pullPolicy`. |
| `postgresql.image.fullOverride` | `""` | Complete PostgreSQL image reference. |
| `postgresql.auth.password` | `""` | **Required** unless `postgresql.enabled` is `false`. Database password for initialization and Gitea connections. Use letters and digits. To change it later, follow [Change the passwords](#2-change-the-passwords). |
| `postgresql.auth.database` | `gitea` | Initial database name. |
| `postgresql.auth.username` | `gitea` | Database user for Gitea. |
| `postgresql.ports.postgresql` | `5432` | Port PostgreSQL listens on and Gitea connects to. No host port is published. |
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
| `runner.image.pullPolicy` | `IfNotPresent` | Pull policy, with the same values as `image.pullPolicy`. |
| `runner.image.fullOverride` | `""` | Complete runner image reference. |
| `runner.volumes.data` | `./runner/data` | Host directory for runner state at `/data`. |
| `runner.volumes.config` | `./runner/config` | Host directory for `/config`. Startup regenerates `/config/config.yaml`. |
| `runner.labels` | `ubuntu-latest:docker://node:24-bookworm,ubuntu-24.04:docker://node:24-bookworm,ubuntu-22.04:docker://node:24-bookworm` | Comma-separated mappings from workflow labels to job images. |
| `runner.kubernetes.labels` | `ubuntu-latest:kubernetes://node:24-bookworm,ubuntu-24.04:kubernetes://node:24-bookworm,ubuntu-22.04:kubernetes://node:24-bookworm` | Label mappings used instead of `runner.labels` after conversion to Helm. |

## Known issues

- **Relative paths.** `./gitea`, `./postgresql/data`, `./runner/data` and `./runner/config` resolve against the TeaChart project directory, which defaults to the working directory. Reuse that directory to retain access to your data.
