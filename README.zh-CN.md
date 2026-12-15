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

**两个默认密码均已公开。安装前必须覆盖 `gitea.admin.password` 和 `postgresql.auth.password`。** 将以下内容保存为 `my-values.yaml`，用两个不同的随机长密码替换占位符。运行器脚本会将管理员密码直接嵌入 URL，因此管理员密码请只使用字母和数字。请妥善保管此文件和生成的 `.teachart/` 目录，避免泄露。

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

Gitea 就绪后，打开 <http://localhost:3000>，使用 `gitea_admin` 和新设置的管理员密码登录。如果修改了 `gitea.admin.username`，请使用修改后的用户名。进入**站点管理 > Actions > 运行器**，确认 `gitea_runner` 在线。

## 卸载

在同一项目目录中执行以下命令。

```sh
teachart uninstall
```

TeaChart 默认会移除容器并清理 `.teachart/`，宿主机上的数据和配置目录会保留。

## 配置项参考

下表列出 [values.yaml](values.yaml) 中的配置项。密码项的链接指向公开默认值所在的行。标为“未使用”的配置项对生成的 Compose 服务没有影响。

### 全局设置

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `global.imageRegistry` | `""` | 覆盖三种镜像的仓库地址，已指定完整镜像引用的除外。 |
| `global.imagePullSecrets` | `[]` | 镜像仓库凭据列表（未使用）。 |
| `global.storageClass` | `""` | 存储类（未使用）。 |
| `global.hostAliases` | `[]` | 额外的主机名映射（未使用）。 |

### 服务

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `service.http.port` | `3000` | 容器 HTTP 端口，也是 Gitea 默认的 HTTP 监听端口。 |
| `service.ssh.port` | `22` | 宿主机 SSH 端口映射到的容器端口。 |

### 镜像

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `image.registry` | `""` | Gitea 镜像仓库地址。 |
| `image.repository` | `gitea/gitea` | 三个 Gitea 服务共用的镜像仓库名称。 |
| `image.tag` | `""` | 留空时使用 [Chart.yaml](Chart.yaml) 中的 `appVersion`，当前为 `28.4.0`。 |
| `image.digest` | `""` | 追加在 `@` 后的摘要，用于锁定镜像。 |
| `image.pullPolicy` | `IfNotPresent` | 镜像拉取策略（未使用）。 |
| `image.rootless` | `true` | 在生成的标签后追加 `-rootless`，并采用无根模式的初始化和 SSH 默认设置。 |
| `image.fullOverride` | `""` | 完整镜像引用。请另行设置 `image.rootless` 以匹配此镜像。 |

### 部署

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `deployment.env` | `[]` | 仅传给 `gitea-init` 和 `gitea-config` 的额外 `NAME=value` 环境变量。 |
| `deployment.terminationGracePeriodSeconds` | `60` | 停止服务的宽限时间，单位为秒（未使用）。 |
| `deployment.labels` | `{}` | 部署标签（未使用）。 |
| `deployment.annotations` | `{}` | 部署注解（未使用）。 |

### 签名

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `signing.enabled` | `false` | 在两个初始化服务中设置 `GNUPGHOME`。chart 不会导入密钥。 |
| `signing.gpgHome` | `/data/git/.gnupg` | 启用时使用的 GPG 目录。 |
| `signing.privateKey` | `""` | 内联签名私钥（未使用）。 |
| `signing.existingSecret` | `""` | 存放签名密钥的 Secret 名称（未使用）。 |

### Gitea

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `gitea.volumes.data` | `./gitea` | 挂载到 `/data` 的宿主机目录。 |
| `gitea.ports.http` | `3000` | 宿主机对外开放的 HTTP 端口。 |
| `gitea.ports.ssh` | `2222` | 宿主机对外开放的 SSH 端口。 |
| `gitea.admin.username` | `gitea_admin` | 初始化和注册运行器时使用的管理员用户名。 |
| `gitea.admin.password` | [values.yaml#L96](https://github.com/TeaChart/gitea/blob/514cea7cb98ea78f7dc04e65c5d15443975af972/values.yaml#L96) | 初始化时同步的管理员密码。必须覆盖。 |
| `gitea.admin.email` | `"gitea@local.domain"` | 创建管理员账号时使用的邮箱。 |
| `gitea.metrics.enabled` | `false` | `[metrics]` 中 `ENABLED` 的默认值。 |
| `gitea.metrics.serviceMonitor.enabled` | `false` | ServiceMonitor 开关（未使用）。 |
| `gitea.config.server.SSH_PORT` | `22` | 克隆 URL 中显示的 SSH 端口。 |
| `gitea.config.server.SSH_LISTEN_PORT` | `2222` | 内置 SSH 服务的监听端口。 |
| `gitea.ssh.logLevel` | `"INFO"` | OpenSSH 日志级别（未使用）。 |
| `gitea.ssh.image.repository` | `gitea/gitea` | SSH 镜像仓库名称（未使用）。 |
| `gitea.ssh.image.tag` | `nightly` | SSH 镜像标签（未使用）。 |
| `gitea.ssh.image.rootless` | `false` | SSH 镜像的无根模式（未使用）。 |

#### 如何将 `gitea.config` 写入 `app.ini`

`gitea.config` 下每个映射的名称对应一个 INI 节，映射中的每个键值对写成一行 `KEY=value`。例如，默认情况下 `gitea.config.server.SSH_PORT` 会在 `[server]` 节中生成 `SSH_PORT=22`。顶层只允许 `APP_NAME`、`RUN_USER` 和 `RUN_MODE` 这三个标量键，它们会写入 INI 文件的根级别。

[模板辅助函数](templates/_helpers.tpl) 补齐默认值，将每个非空节作为一项 Compose 配置挂载。启用 PostgreSQL 时，辅助函数会设置数据库类型、名称、用户和密码，并在未指定主机时补上主机地址。[初始化脚本](templates/scripts/gitea/config_environment.sh) 将配置项转换为大写的 `GITEA__SECTION__KEY` 环境变量（根级别为 `GITEA____KEY`），然后恢复优先级更高的预设 `GITEA__` 变量，最后运行 `environment-to-ini` 写入 `/data/gitea/conf/app.ini`。

### PostgreSQL

| 键 | 默认值 | 说明 |
| --- | --- | --- |
| `postgresql.enabled` | `true` | 启用数据库服务并配置 Gitea 使用 PostgreSQL。 |
| `postgresql.image.registry` | `""` | PostgreSQL 镜像仓库地址。 |
| `postgresql.image.repository` | `postgres` | PostgreSQL 镜像仓库名称。 |
| `postgresql.image.tag` | `"19.0"` | PostgreSQL 镜像标签。 |
| `postgresql.image.digest` | `""` | 用于锁定镜像的摘要。 |
| `postgresql.image.pullPolicy` | `IfNotPresent` | 镜像拉取策略（未使用）。 |
| `postgresql.image.fullOverride` | `""` | 完整的 PostgreSQL 镜像引用。 |
| `postgresql.auth.password` | [values.yaml#L146](https://github.com/TeaChart/gitea/blob/514cea7cb98ea78f7dc04e65c5d15443975af972/values.yaml#L146) | 初始化数据库和 Gitea 连接数据库时使用的密码。必须覆盖。 |
| `postgresql.auth.database` | `gitea` | 初始数据库名称。 |
| `postgresql.auth.username` | `gitea` | Gitea 使用的数据库用户。 |
| `postgresql.ports.postgresql` | `5432` | Gitea 默认数据库地址和 `POSTGRES_PORT` 中的端口。不会在宿主机上开放端口。 |
| `postgresql.primary.persistence.size` | `10Gi` | 存储空间请求量（未使用）。 |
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
| `runner.image.pullPolicy` | `IfNotPresent` | 镜像拉取策略（未使用）。 |
| `runner.image.fullOverride` | `""` | 完整的运行器镜像引用。 |
| `runner.volumes.data` | `./runner/data` | 挂载到 `/data` 的宿主机目录，用于保存运行器状态。 |
| `runner.volumes.config` | `./runner/config` | 挂载到 `/config` 的宿主机目录。启动时会重新生成 `/config/config.yaml`。 |
| `runner.labels` | `ubuntu-latest:docker://node:24-bookworm,ubuntu-24.04:docker://node:24-bookworm,ubuntu-22.04:docker://node:24-bookworm` | 工作流标签与任务镜像的映射，多个映射用逗号分隔。 |

## 已知问题

- **运行器地址和对外 HTTP 地址。** 请将 `service.http.port` 保持为 `3000`，因为运行器使用 `http://gitea:3000` 获取令牌并注册。默认的 `DOMAIN` 和 `ROOT_URL` 由内部端口生成，因此只修改 `gitea.ports.http` 会让对外链接和 HTTP 克隆 URL 仍指向端口 `3000`。请将 `gitea.config.server.ROOT_URL` 设为用户实际可访问的 URL。例如，直接对外开放端口 `8080` 时可使用 `http://git.example.com:8080/`。
- **配置模式不一致。** [values.schema.json](values.schema.json) 描述了 `gitea.admin_username`、`gitea.admin_password` 和 `mysql`。chart 使用嵌套的 `gitea.admin` 配置和 PostgreSQL。可用配置项请以 [values.yaml](values.yaml) 为准。
- **相对路径。** `./gitea`、`./postgresql/data`、`./runner/data` 和 `./runner/config` 均相对于 TeaChart 项目目录解析。项目目录默认为当前工作目录。请继续使用同一目录以访问原有数据。
- **无根模式下的 SSH。** 默认端口映射指向容器端口 `22`，而内置 SSH 服务监听 `2222`。使用默认的无根镜像时，请将 `service.ssh.port` 和 `gitea.config.server.SSH_PORT` 都设为 `2222`，使其与监听端口和宿主机开放的端口一致。`SSH_DOMAIN` 继承 `DOMAIN`，后者默认包含 HTTP 端口。为确保 SSH 克隆 URL 正确，请将 `gitea.config.server.SSH_DOMAIN` 设为可访问且不含端口的主机名，例如 `git.example.com`，本机访问时可使用 `localhost`。
