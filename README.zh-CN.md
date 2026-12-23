# 使用 TeaChart 部署 Gitea
[English](README.md) | 简体中文 | [日本語](README.ja.md)

通过 [TeaChart](https://github.com/TeaChart/teachart/blob/main/README.md) 使用 Docker Compose 部署 Gitea。此 chart 默认包含 PostgreSQL 和一个用于 Gitea Actions 的 Gitea Runner。

| 服务 | 作用 |
| --- | --- |
| `gitea-init` | 准备数据目录并写入 `app.ini`。 |
| `gitea-config` | 执行数据库迁移，创建管理员账号或更新已有管理员的密码。 |
| `gitea` | 提供网页界面、API 以及通过 HTTP 和 SSH 访问 Git 的服务。 |
| `postgresql` | 托管 Gitea 数据库。设置 `postgresql.enabled: false` 后，chart 会省略此服务及其自动连接配置。请在 `gitea.config.database` 下配置自己的数据库。 |
| `runner` | 使用管理员账号获取注册令牌，通过 Docker 执行 Actions 任务。设置 `runner.enabled: false` 后，chart 不提供运行器，需要其他兼容的运行器来执行任务。 |

前两个服务在初始化成功后退出。其余已启用的服务会持续运行。

## 前置条件

请使用已安装 TeaChart 和 Docker 的 Linux 宿主机。三个 Gitea 服务会挂载 `/etc/timezone` 和 `/etc/localtime`。运行器需要挂载 `/var/run/docker.sock`，这会授予它访问宿主机 Docker 守护进程的权限。安装前请确认这些路径存在。仅支持 Linux 宿主机，尚未验证 macOS 和 Windows 上的 Docker Desktop。

## 安装

在专用的项目目录中操作。只需注册一次 chart 仓库。

```sh
teachart repo add gitea https://github.com/TeaChart/gitea
```

**`gitea.admin.password` 和 `postgresql.auth.password` 没有默认值，必须自行设置。** 缺少任何一项时，`teachart install`、`upgrade`、`lint` 和 `convert` 都会停止，并提示缺少的键名。设置 `postgresql.enabled: false` 后，只需填写管理员密码。将以下内容保存为 `my-values.yaml`，用两个不同的随机长密码替换占位符。运行器脚本会将管理员密码直接嵌入 URL，因此密码请只使用字母和数字。请保留引号，因为不加引号的纯数字密码会被当作数字读取，内容可能改变，例如 `12345678` 会变成 `1.2345678e+07`。请妥善保管此文件和生成的 `.teachart/` 目录，避免泄露。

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

Gitea 就绪后，打开 <http://127.0.0.1:3000>，使用 `gitea_admin` 和新设置的管理员密码登录。如果修改了 `gitea.admin.username`，请使用修改后的用户名。进入**站点管理 > Actions > 运行器**，确认 `gitea_runner` 在线。在线但没有任务的运行器会显示为**空闲**（Idle）。

默认地址只能在宿主机本机使用。如需从其他机器访问，请按[地址和端口](#地址和端口)中的说明设置 `gitea.config.server.ROOT_URL`。

如需更新已有的安装，请先阅读[升级到 0.1.0](#升级到-010)。

## 升级到 0.1.0

所有命令都在当初安装时使用的项目目录中执行。如果安装时使用了 `-p`、`--project-directory` 或 `--temp-dir-name`，请继续带上相同的参数。

### 1. 沿用现有密码并升级

旧版本带有公开的默认密码，0.1.0 已将其移除。`teachart upgrade` 会沿用你以前设置过的值，但不会沿用旧 chart 的默认值。如果一直在使用默认密码，请在升级前把旧密码写进 `my-values.yaml`。文件中已有的其他配置和自己设置过的密码请保持不变。

```yaml
gitea:
  admin:
    password: "r8sA8CPHD9!bt6d"
postgresql:
  auth:
    password: "gitea"
```

获取新版 chart，然后升级。

```sh
teachart repo update gitea
teachart upgrade -f my-values.yaml
```

- `upgrade` 不需要填写 chart 名称，它会使用安装时记录的 chart。如果是从本地 chart 目录安装的，请跳过 `repo update`，直接更新该目录。
- 如果安装时指定了 `--commit`，请加上 `--version latest`，否则会停留在原来的提交。
- 如果 `upgrade` 提示找不到安装记录，说明安装时的 TeaChart 版本还没有这项功能。请改为在同一目录中执行 `teachart install gitea -f my-values.yaml`。
- 如果缺少密码，升级会在改动任何容器之前停止，运行中的容器和数据都不受影响。
- 如果文件中有不加引号的纯数字密码，请原样保留。Gitea 和 PostgreSQL 实际使用的已经是转换后的内容，例如 `12345678` 对应 `1.2345678e+07`，补上引号等于换了密码。请等到下一步更换密码时再加引号。

**这两个旧密码是公开的。** 只要用过其中任何一个，请接着更换。

### 2. 更换密码

**管理员密码。** 在 `my-values.yaml` 中将 `gitea.admin.password` 改为新密码，然后升级。初始化服务会更新已有账号的密码。

```sh
teachart upgrade -f my-values.yaml
```

**数据库密码。** PostgreSQL 只在首次创建数据库时读取 `postgresql.auth.password`。**只改配置会使 Gitea 连不上数据库**，因此要先在数据库中修改密码。

1. 在 `teachart status` 输出的 `CONTAINER` 列中找到 `postgresql` 容器。名称通常是 `PROJECT-postgresql-1`，其中 `PROJECT` 是项目目录的名称，或用 `-p` 指定的名称。

   ```sh
   teachart status
   ```

2. 在该容器中打开数据库会话。`-n` 可避免 `psql` 保存命令历史。如果修改过 `postgresql.auth.username` 或 `postgresql.auth.database`，请在这一步和下一步中换成自己的名称。

   ```sh
   docker exec -it PROJECT-postgresql-1 psql -n -U gitea -d gitea
   ```

3. 在 `psql` 提示符下设置新密码并退出。在这里输入，密码就不会留在 shell 历史中。看到 `ALTER ROLE` 即表示修改成功。

   ```sql
   ALTER USER gitea WITH PASSWORD 'REPLACE_WITH_NEW_DATABASE_PASSWORD';
   \q
   ```

4. 将 `my-values.yaml` 中的 `postgresql.auth.password` 改为同一个密码，并立即升级。这里必须加上 `--force-recreate`，否则 Gitea 会继续使用旧密码运行。

   ```sh
   teachart upgrade -f my-values.yaml --force-recreate
   ```

如果已经只改了配置，请用 `my-values.yaml` 中现在的密码执行第 1 到第 3 步，Gitea 就能重新连接。

**回滚到更换数据库密码之前的版本。** `teachart rollback` 会恢复配置中的旧密码，但不会恢复 PostgreSQL 中的密码，因此 Gitea 会连不上数据库。回滚前，请先用 `ALTER USER` 将数据库密码改回旧密码，再执行 `teachart rollback --force-recreate`。如果已经回滚，也可以执行 `teachart upgrade -f my-values.yaml --force-recreate`，重新使用新密码。

### 3. 从整份复制的旧配置中删除 `SSH_PORT: 22`

如果配置文件是从旧 `values.yaml` 整份复制来的，请删除 `gitea.config.server` 下的 `SSH_PORT: 22`，否则 SSH 克隆 URL 仍会显示端口 22。其他旧内容可以保留。

如果已经用这份文件安装或升级过，只删除这一行还不够，因为 `upgrade` 还会沿用已记录的值。请加一次 `--reset-values` 来清除这些记录。此时只有本次命令传入的值会生效，因此请确认文件包含全部配置，包括以前通过 `--set` 传入的内容。

```sh
teachart upgrade -f my-values.yaml --reset-values --force-recreate
```

### 4. 检查其他变化

**已删除的配置项。** 旧文件中保留这些键也能正常升级，但它们会被忽略。

- `global.imagePullSecrets` 和 `global.storageClass`
- `deployment.annotations`
- `gitea.metrics.serviceMonitor`
- `gitea.ssh.image.repository`、`gitea.ssh.image.tag` 和 `gitea.ssh.image.rootless`
- `postgresql.primary.persistence.size`
- `signing.privateKey` 和 `signing.existingSecret`

**更严格的类型检查。** [values.schema.json](values.schema.json) 现已与 `values.yaml` 一致。以下写法以前可以通过检查，现在会被拒绝。不加引号的纯数字密码仍可使用。

- 在 `postgresql.enabled` 和 `signing.enabled` 中写带引号的 `"true"` 或 `"false"`。以前 `"false"` 会被当成真。请去掉引号。
- 在 `postgresql.enabled` 和 `signing.enabled` 中写 `1` 或 `0`。请改为 `true` 或 `false`。
- 将 `gitea.ports.http` 或 `gitea.ports.ssh` 设为 `0`。以前 Docker 会随机选择端口。克隆 URL 会用到这个端口，因此现在必须明确指定。
- 在 `service.ssh.port` 中带上协议后缀，例如 `"22/tcp"`。请只写数字。
- `pullPolicy` 不是 `IfNotPresent`、`Always` 或 `Never`。以前这些值会被忽略。
- 其他以前会被忽略的配置项写错了类型：`deployment.terminationGracePeriodSeconds` 必须是不带单位的整数，`deployment.labels` 必须是映射，`global.hostAliases` 必须是列表且每项包含 `ip` 和 `hostnames`，`gitea.ssh.logLevel` 必须是字符串。

**新支持的端口写法。** `gitea.ports.http` 和 `gitea.ports.ssh` 现在可以使用加引号的数字，也可以带上宿主机地址，例如 `"127.0.0.1:3000"`。以前只接受不加引号的数字。`service.http.port` 和 `postgresql.ports.postgresql` 现在也可以使用加引号的数字，以前这样写会生成无效的地址。

**行为变化。**

- 网页地址和克隆地址现在跟随 `gitea.ports.http` 和 `gitea.ports.ssh`。自己设置的 `ROOT_URL`、`DOMAIN`、`SSH_DOMAIN` 或 `SSH_PORT` 仍然优先。以前将 `service.ssh.port` 和 `SSH_PORT` 都设为 `2222` 的做法继续有效。
- 只设置 `ROOT_URL` 时，`DOMAIN` 现在取其中的主机名。`SSH_DOMAIN` 不再从 `DOMAIN` 继承端口。
- `service.ssh.port` 现在会同时改变监听端口和端口映射。
- 停止 Gitea 时，现在最多等待 60 秒让它正常退出（`deployment.terminationGracePeriodSeconds`）。以前使用的是 Compose 默认的 10 秒。
- 以下配置项以前不起作用，现在会生效，请检查已有的设置：三个 `pullPolicy`、`deployment.labels`、`global.hostAliases` 和 `gitea.ssh.logLevel`。
- `signing.enabled` 现在也会在运行中的 `gitea` 服务中设置 `GNUPGHOME`。

## 卸载

在同一项目目录中执行以下命令。

```sh
teachart uninstall
```

TeaChart 默认会移除容器并清理 `.teachart/`，宿主机上的数据和配置目录会保留。

## 配置项参考

下表列出 [values.yaml](values.yaml) 中的配置项。

### 全局设置

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `global.imageRegistry` | `""` | 覆盖三种镜像的仓库地址，已指定完整镜像引用的除外。 |
| `global.hostAliases` | `[]` | 为三个 Gitea 服务添加的主机名映射。每项包含一个 `ip` 和一个 `hostnames` 列表。 |

### 服务

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `service.http.port` | `3000` | 容器内的 HTTP 端口，运行器会自动跟随。参见[地址和端口](#地址和端口)。 |
| `service.ssh.port` | `""` | 容器内的 SSH 端口。留空时，无根镜像使用 `2222`，有根镜像使用 `22`。填写后，监听端口和端口映射会一起改变。 |

### 镜像

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `image.registry` | `""` | Gitea 镜像仓库地址。 |
| `image.repository` | `gitea/gitea` | 三个 Gitea 服务共用的镜像仓库名称。 |
| `image.tag` | `""` | 留空时使用 [Chart.yaml](Chart.yaml) 中的 `appVersion`，当前为 `28.4.0`。 |
| `image.digest` | `""` | 追加在 `@` 后的摘要，用于锁定镜像。 |
| `image.pullPolicy` | `IfNotPresent` | 镜像拉取策略，可选 `IfNotPresent`、`Always` 或 `Never`，分别对应 Compose `pull_policy` 的 `missing`、`always` 和 `never`。 |
| `image.rootless` | `true` | 在生成的标签后追加 `-rootless`，并采用无根模式的初始化和 SSH 默认设置。在已有安装上切换此项会改变 SSH 主机密钥，客户端需要从 `known_hosts` 中删除旧记录。 |
| `image.fullOverride` | `""` | 完整镜像引用。请另行设置 `image.rootless` 以匹配此镜像。 |

### 部署

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `deployment.env` | `[]` | 仅传给 `gitea-init` 和 `gitea-config` 的额外 `NAME=value` 环境变量。 |
| `deployment.terminationGracePeriodSeconds` | `60` | 停止 `gitea` 服务时，强制终止前等待的秒数。 |
| `deployment.labels` | `{}` | `gitea` 服务的标签。 |

### 签名

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `signing.enabled` | `false` | 在三个 Gitea 服务中设置 `GNUPGHOME`。chart 不会导入密钥，请自行将密钥放入 `signing.gpgHome`。 |
| `signing.gpgHome` | `/data/git/.gnupg` | 启用时使用的 GPG 目录。 |

### Gitea

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `gitea.volumes.data` | `./gitea` | 挂载到 `/data` 的宿主机目录。 |
| `gitea.ports.http` | `3000` | 宿主机对外开放的 HTTP 端口，也用于默认的 `ROOT_URL`。可带上宿主机地址，只在该地址上监听，例如 `"127.0.0.1:3000"`。 |
| `gitea.ports.ssh` | `2222` | 宿主机对外开放的 SSH 端口，也是 SSH 克隆 URL 的默认端口。同样可以带上宿主机地址。 |
| `gitea.admin.username` | `gitea_admin` | 初始化和注册运行器时使用的管理员用户名。 |
| `gitea.admin.password` | `""` | **必填。** 初始化时同步的管理员密码。请使用字母和数字。 |
| `gitea.admin.email` | `"gitea@local.domain"` | 创建管理员账号时使用的邮箱。 |
| `gitea.metrics.enabled` | `false` | `[metrics]` 中 `ENABLED` 的默认值。 |
| `gitea.config` | `{}` | 写入 `app.ini` 的 Gitea 配置。 |
| `gitea.ssh.logLevel` | `"INFO"` | OpenSSH 日志级别，仅对使用 OpenSSH 的有根镜像生效。 |

#### 地址和端口

chart 会自动填写 `gitea.config.server` 下的以下键。自己设置的值优先。

| 键 | 自动填写的值 |
| --- | --- |
| `ROOT_URL` | `http://127.0.0.1:<port>/`，端口取自 `gitea.ports.http`。只设置了 `DOMAIN` 时为 `http://<DOMAIN>`，不追加端口。 |
| `DOMAIN` | `127.0.0.1`。只设置了 `ROOT_URL` 时，取该 URL 中的主机名。 |
| `SSH_DOMAIN` | 去掉端口的 `DOMAIN`。 |
| `SSH_PORT` | `gitea.ports.ssh` 中的端口。 |

**从其他机器访问。** 请将 `ROOT_URL` 设为用户实际打开的 URL，HTTP 和 SSH 克隆 URL 都会使用其中的主机名。

```yaml
gitea:
  config:
    server:
      ROOT_URL: "http://git.example.com:3000/"
```

在已有安装上修改 `gitea.config` 后，请执行 `teachart upgrade -f my-values.yaml --force-recreate` 使其生效。不加 `--force-recreate` 时，运行中的 Gitea 可能仍使用旧配置。

**SSH 服务。** 无根镜像使用 Gitea 内置的 SSH 服务，有根镜像使用 OpenSSH。在有根镜像中将 `gitea.config.server.START_SSH_SERVER` 设为 `true` 会改用内置服务，默认监听 `2222`。使用内置服务时，`gitea.config.server.SSH_LISTEN_PORT` 优先于 `service.ssh.port`。

**容器内的 HTTP 端口。** 如果设置了 `gitea.config.server.HTTP_PORT`，容器端口以它为准，而不是 `service.http.port`。运行器会在注册时保存服务器地址，因此在已有安装上修改容器端口后，请删除 `./runner/data/.runner` 并重启运行器容器。重新注册成功后，在 Gitea 的**站点管理 > Actions > 运行器**中找到名称与 `runner.name` 一致的运行器，删除已离线的旧记录。

#### 如何将 `gitea.config` 写入 `app.ini`

`gitea.config` 下每个映射的名称对应一个 INI 节，映射中的每个键值对写成一行 `KEY=value`。例如，将 `gitea.config.server.LANDING_PAGE` 设为 `explore`，会在 `[server]` 节中生成 `LANDING_PAGE=explore`。顶层只允许 `APP_NAME`、`RUN_USER` 和 `RUN_MODE` 这三个标量键，它们会写入 INI 文件的根级别。

[模板辅助函数](templates/_helpers.tpl) 补齐默认值，将每个非空节作为一项 Compose 配置挂载。启用 PostgreSQL 时，辅助函数会设置数据库类型、名称、用户和密码，并在未指定主机时补上主机地址。[初始化脚本](templates/scripts/gitea/config_environment.sh) 将配置项转换为大写的 `GITEA__SECTION__KEY` 环境变量（根级别为 `GITEA____KEY`），然后恢复优先级更高的预设 `GITEA__` 变量，最后运行 `environment-to-ini` 写入 `/data/gitea/conf/app.ini`。

### PostgreSQL

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `postgresql.enabled` | `true` | 启用数据库服务并配置 Gitea 使用 PostgreSQL。 |
| `postgresql.image.registry` | `""` | PostgreSQL 镜像仓库地址。 |
| `postgresql.image.repository` | `postgres` | PostgreSQL 镜像仓库名称。 |
| `postgresql.image.tag` | `"19.0"` | PostgreSQL 镜像标签。 |
| `postgresql.image.digest` | `""` | 用于锁定镜像的摘要。 |
| `postgresql.image.pullPolicy` | `IfNotPresent` | 镜像拉取策略，可选值与 `image.pullPolicy` 相同。 |
| `postgresql.image.fullOverride` | `""` | 完整的 PostgreSQL 镜像引用。 |
| `postgresql.auth.password` | `""` | **必填**，`postgresql.enabled` 为 `false` 时除外。初始化数据库和 Gitea 连接数据库时使用的密码。请使用字母和数字。以后更换时，请按[更换密码](#2-更换密码)操作。 |
| `postgresql.auth.database` | `gitea` | 初始数据库名称。 |
| `postgresql.auth.username` | `gitea` | Gitea 使用的数据库用户。 |
| `postgresql.ports.postgresql` | `5432` | PostgreSQL 监听的端口，Gitea 也通过它连接数据库。不会在宿主机上开放端口。 |
| `postgresql.volumes.data` | `./postgresql/data` | 挂载到 `/var/lib/postgresql` 的宿主机目录。 |

### Gitea Runner

转换为 Helm chart 后，Runner 使用 `runner.kubernetes.labels`（例如 `ubuntu-latest:kubernetes://node:24-bookworm`），在 Helm 发布所在的命名空间中为每个任务创建独立的 Pod。Chart 会为 `runner` 服务账号授予[所需权限](https://docs.gitea.com/runner/installation/kubernetes#job-pods)。此模式需要 Kubernetes 1.30 或更高版本，无需 Docker 守护进程。Docker Compose 会忽略 `x-kubernetes`，继续使用 `runner.labels`。

**从 chart 0.0.2 升级。** 仅当运行器日志显示无法加载或使用原有注册信息时，才删除 `./runner/data/.runner` 并重启运行器容器。重新注册成功后，在 Gitea 的**站点管理 > Actions > 运行器**中找到名称与 `runner.name`（默认为 `gitea_runner`）一致的运行器，删除已离线的旧记录。

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `runner.enabled` | `true` | 启用 Actions 运行器。 |
| `runner.name` | `gitea_runner` | 注册后在 Gitea 中显示的名称。 |
| `runner.image.registry` | `""` | 运行器镜像仓库地址。 |
| `runner.image.repository` | `gitea/runner` | 运行器镜像仓库名称。 |
| `runner.image.tag` | `"6.2.0"` | 运行器镜像标签。 |
| `runner.image.digest` | `""` | 用于锁定镜像的摘要。 |
| `runner.image.pullPolicy` | `IfNotPresent` | 镜像拉取策略，可选值与 `image.pullPolicy` 相同。 |
| `runner.image.fullOverride` | `""` | 完整的运行器镜像引用。 |
| `runner.volumes.data` | `./runner/data` | 挂载到 `/data` 的宿主机目录，用于保存运行器状态。 |
| `runner.volumes.config` | `./runner/config` | 挂载到 `/config` 的宿主机目录。启动时会重新生成 `/config/config.yaml`。 |
| `runner.labels` | `ubuntu-latest:docker://node:24-bookworm,ubuntu-24.04:docker://node:24-bookworm,ubuntu-22.04:docker://node:24-bookworm` | 工作流标签与任务镜像的映射，多个映射用逗号分隔。 |
| `runner.kubernetes.labels` | `ubuntu-latest:kubernetes://node:24-bookworm,ubuntu-24.04:kubernetes://node:24-bookworm,ubuntu-22.04:kubernetes://node:24-bookworm` | 转换为 Helm chart 后使用的标签映射，用来代替 `runner.labels`。 |

## 已知问题

- **相对路径。** `./gitea`、`./postgresql/data`、`./runner/data` 和 `./runner/config` 均相对于 TeaChart 项目目录解析。项目目录默认为当前工作目录。请继续使用同一目录以访问原有数据。
