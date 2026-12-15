# TeaChart で Gitea をデプロイする
[English](README.md) | [简体中文](README.zh-CN.md) | 日本語

[TeaChart](https://github.com/TeaChart/teachart/blob/main/README.md) を使って Docker Compose で Gitea をデプロイします。このチャートにはデフォルトで PostgreSQL と Gitea Actions 用の Gitea Runner が含まれます。

| サービス | 役割 |
| --- | --- |
| `gitea-init` | データディレクトリを準備し、`app.ini` に設定を書き込みます。 |
| `gitea-config` | データベースのマイグレーションを実行し、管理者を作成します。管理者がすでに存在する場合はパスワードを更新します。 |
| `gitea` | Web UI、API、および HTTP と SSH 経由の Git アクセスを提供します。 |
| `postgresql` | Gitea のデータベースをホストします。`postgresql.enabled: false` にすると、このサービスと接続設定の自動生成が無効になります。`gitea.config.database` で独自のデータベースを設定してください。 |
| `runner` | 管理者アカウントで登録トークンを取得し、Docker で Actions のジョブを実行します。`runner.enabled: false` にするとランナーは作成されません。ジョブの実行には別の対応ランナーが必要です。 |

最初の 2 つのサービスは初期設定が正常に完了すると終了します。他の有効なサービスは稼働を続けます。

## 前提条件

TeaChart と Docker をインストールした Linux ホストを使用してください。3 つの Gitea サービスは `/etc/timezone` と `/etc/localtime` をマウントします。ランナーには `/var/run/docker.sock` が必要で、このソケットを通じてホストの Docker デーモンにアクセスできます。インストール前に各パスが存在することを確認してください。サポート対象は Linux ホストのみです。macOS と Windows の Docker Desktop では動作を確認していません。

## インストール

専用のプロジェクトディレクトリで作業します。チャートリポジトリの登録は一度だけ行います。

```sh
teachart repo add gitea https://github.com/TeaChart/gitea
```

**デフォルトのパスワードは両方とも公開されています。インストール前に必ず `gitea.admin.password` と `postgresql.auth.password` を上書きしてください。** 以下を `my-values.yaml` として保存し、2 つのプレースホルダーをそれぞれ異なるランダムな長いパスワードに置き換えてください。ランナーのスクリプトが管理者パスワードを URL に直接埋め込むため、管理者パスワードには英数字のみを使用してください。このファイルと生成される `.teachart/` ディレクトリは非公開にしてください。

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

Gitea の起動後、<http://localhost:3000> を開き、`gitea_admin` と新しい管理者パスワードでログインします。`gitea.admin.username` を変更した場合は、変更後のユーザー名を使用してください。**サイト管理 > Actions > ランナー** で `gitea_runner` がオンラインであることを確認します。

## アンインストール

同じプロジェクトディレクトリで以下のコマンドを実行します。

```sh
teachart uninstall
```

デフォルトでは TeaChart がコンテナと `.teachart/` を削除します。ホスト上のデータディレクトリと設定ディレクトリは残ります。

## 設定リファレンス

以下の表は [values.yaml](values.yaml) の設定項目をまとめたものです。パスワードのリンク先で公開されているデフォルト値を確認できます。「未使用」と記載した項目は、生成される Compose サービスに影響しません。

### グローバル設定

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `global.imageRegistry` | `""` | 3 種類のイメージのレジストリを上書きします。完全なイメージ参照を指定したものは除きます。 |
| `global.imagePullSecrets` | `[]` | レジストリの認証情報の一覧（未使用）。 |
| `global.storageClass` | `""` | ストレージクラス（未使用）。 |
| `global.hostAliases` | `[]` | 追加のホスト名マッピング（未使用）。 |

### サービス

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `service.http.port` | `3000` | コンテナの HTTP ポート。Gitea のデフォルトの HTTP 待ち受けポートにもなります。 |
| `service.ssh.port` | `22` | ホストの SSH ポートの転送先となるコンテナポート。 |

### イメージ

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `image.registry` | `""` | Gitea のレジストリ。 |
| `image.repository` | `gitea/gitea` | 3 つの Gitea サービスで共用するイメージリポジトリ。 |
| `image.tag` | `""` | 空の場合は [Chart.yaml](Chart.yaml) の `appVersion` を使用します。現在は `28.4.0` です。 |
| `image.digest` | `""` | イメージを固定するために `@` の後に付加するダイジェスト。 |
| `image.pullPolicy` | `IfNotPresent` | イメージの取得ポリシー（未使用）。 |
| `image.rootless` | `true` | 生成するタグに `-rootless` を付け、ルートレス用の初期設定と SSH のデフォルト値を使用します。 |
| `image.fullOverride` | `""` | 完全なイメージ参照。イメージに合わせて `image.rootless` も個別に設定してください。 |

### デプロイ

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `deployment.env` | `[]` | `gitea-init` と `gitea-config` のみに渡す `NAME=value` 形式の追加環境変数。 |
| `deployment.terminationGracePeriodSeconds` | `60` | 停止時の猶予期間（秒、未使用）。 |
| `deployment.labels` | `{}` | デプロイのラベル（未使用）。 |
| `deployment.annotations` | `{}` | デプロイのアノテーション（未使用）。 |

### 署名

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `signing.enabled` | `false` | 両方の初期設定サービスで `GNUPGHOME` を設定します。チャートは鍵をインポートしません。 |
| `signing.gpgHome` | `/data/git/.gnupg` | 有効時に使用する GPG ディレクトリ。 |
| `signing.privateKey` | `""` | インラインの署名用秘密鍵（未使用）。 |
| `signing.existingSecret` | `""` | 署名用の Secret 名（未使用）。 |

### Gitea

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `gitea.volumes.data` | `./gitea` | `/data` にマウントするホストディレクトリ。 |
| `gitea.ports.http` | `3000` | ホストで公開する HTTP ポート。 |
| `gitea.ports.ssh` | `2222` | ホストで公開する SSH ポート。 |
| `gitea.admin.username` | `gitea_admin` | 初期設定とランナー登録に使用する管理者のユーザー名。 |
| `gitea.admin.password` | [values.yaml#L96](https://github.com/TeaChart/gitea/blob/514cea7cb98ea78f7dc04e65c5d15443975af972/values.yaml#L96) | 初期設定時に同期する管理者パスワード。必ず上書きしてください。 |
| `gitea.admin.email` | `"gitea@local.domain"` | 管理者の作成時に使用するメールアドレス。 |
| `gitea.metrics.enabled` | `false` | `[metrics]` の `ENABLED` のデフォルト値。 |
| `gitea.metrics.serviceMonitor.enabled` | `false` | ServiceMonitor の有効化（未使用）。 |
| `gitea.config.server.SSH_PORT` | `22` | クローン URL に表示する SSH ポート。 |
| `gitea.config.server.SSH_LISTEN_PORT` | `2222` | 組み込み SSH サーバーの待ち受けポート。 |
| `gitea.ssh.logLevel` | `"INFO"` | OpenSSH のログレベル（未使用）。 |
| `gitea.ssh.image.repository` | `gitea/gitea` | SSH イメージのリポジトリ（未使用）。 |
| `gitea.ssh.image.tag` | `nightly` | SSH イメージのタグ（未使用）。 |
| `gitea.ssh.image.rootless` | `false` | SSH イメージのルートレスモード（未使用）。 |

#### `gitea.config` が `app.ini` に反映される仕組み

`gitea.config` 直下の各マッピングの名前が INI のセクション名になり、各項目が `KEY=value` 形式で 1 行ずつ書き込まれます。たとえば、デフォルトでは `gitea.config.server.SSH_PORT` から `[server]` に `SSH_PORT=22` が生成されます。トップレベルでスカラー値を指定できるキーは `APP_NAME`、`RUN_USER`、`RUN_MODE` のみです。これらは INI のルートに書き込まれます。

[テンプレートのヘルパー](templates/_helpers.tpl) がデフォルト値を補い、空でないセクションをそれぞれ Compose の設定としてマウントします。PostgreSQL が有効な場合はデータベースの種類、名前、ユーザー、パスワードを設定し、ホストが未指定ならホストも補います。[初期化スクリプト](templates/scripts/gitea/config_environment.sh) は各項目を大文字の環境変数 `GITEA__SECTION__KEY`（ルートでは `GITEA____KEY`）に変換します。次に、優先順位の高い既存の `GITEA__` 変数を復元し、`environment-to-ini` を実行して `/data/gitea/conf/app.ini` に書き込みます。

### PostgreSQL

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `postgresql.enabled` | `true` | データベースサービスを有効にし、Gitea が PostgreSQL を使用するように設定します。 |
| `postgresql.image.registry` | `""` | PostgreSQL のレジストリ。 |
| `postgresql.image.repository` | `postgres` | PostgreSQL イメージのリポジトリ。 |
| `postgresql.image.tag` | `"19.0"` | PostgreSQL イメージのタグ。 |
| `postgresql.image.digest` | `""` | イメージを固定するダイジェスト。 |
| `postgresql.image.pullPolicy` | `IfNotPresent` | イメージの取得ポリシー（未使用）。 |
| `postgresql.image.fullOverride` | `""` | PostgreSQL の完全なイメージ参照。 |
| `postgresql.auth.password` | [values.yaml#L146](https://github.com/TeaChart/gitea/blob/514cea7cb98ea78f7dc04e65c5d15443975af972/values.yaml#L146) | データベースの初期化と Gitea からの接続に使用するパスワード。必ず上書きしてください。 |
| `postgresql.auth.database` | `gitea` | 初期データベース名。 |
| `postgresql.auth.username` | `gitea` | Gitea が使用するデータベースユーザー。 |
| `postgresql.ports.postgresql` | `5432` | Gitea のデフォルトのデータベース接続先と `POSTGRES_PORT` に指定するポート。ホストには公開されません。 |
| `postgresql.primary.persistence.size` | `10Gi` | ストレージの要求容量（未使用）。 |
| `postgresql.volumes.data` | `./postgresql/data` | `/var/lib/postgresql` にマウントするホストディレクトリ。 |

### Gitea Runner

Helm チャートに変換すると、ランナーは `runner.kubernetes.labels`（例 `ubuntu-latest:kubernetes://node:24-bookworm`）を使い、リリースと同じ名前空間でジョブごとに個別の Pod を作成します。チャートは `runner` サービスアカウントに[必要な権限](https://docs.gitea.com/runner/installation/kubernetes#job-pods)を付与します。Kubernetes 1.30 以降が必要で、Docker デーモンは不要です。Docker Compose は `x-kubernetes` を無視し、引き続き `runner.labels` を使います。

**チャート 0.0.2 からのアップグレード。** 以前の登録情報を読み込めない、または使用できないことをランナーのログで確認した場合に限り、`./runner/data/.runner` を削除してランナーのコンテナを再起動してください。再登録が完了したら、Gitea の **サイト管理 > Actions > ランナー** で、`runner.name`（デフォルトは `gitea_runner`）と同じ名前のランナーのうち、オフラインになっている古い登録を削除してください。

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `runner.enabled` | `true` | Actions ランナーを有効にします。 |
| `runner.name` | `gitea_runner` | 登録後に Gitea に表示される名前。 |
| `runner.image.registry` | `""` | ランナーのレジストリ。 |
| `runner.image.repository` | `gitea/runner` | ランナーイメージのリポジトリ。 |
| `runner.image.tag` | `"6.2.0"` | ランナーイメージのタグ。 |
| `runner.image.digest` | `""` | イメージを固定するダイジェスト。 |
| `runner.image.pullPolicy` | `IfNotPresent` | イメージの取得ポリシー（未使用）。 |
| `runner.image.fullOverride` | `""` | ランナーの完全なイメージ参照。 |
| `runner.volumes.data` | `./runner/data` | ランナーの状態を保存するために `/data` にマウントするホストディレクトリ。 |
| `runner.volumes.config` | `./runner/config` | `/config` にマウントするホストディレクトリ。起動時に `/config/config.yaml` が再生成されます。 |
| `runner.labels` | `ubuntu-latest:docker://node:24-bookworm,ubuntu-24.04:docker://node:24-bookworm,ubuntu-22.04:docker://node:24-bookworm` | ワークフローのラベルとジョブ用イメージの対応をカンマ区切りで指定します。 |

## 既知の問題

- **ランナーの接続先と公開 HTTP URL。** ランナーはトークンの取得と登録に `http://gitea:3000` を使用するため、`service.http.port` は `3000` のままにしてください。デフォルトの `DOMAIN` と `ROOT_URL` は内部ポートから生成されるため、`gitea.ports.http` だけを変更しても公開リンクと HTTP クローン URL のポートは `3000` のままです。`gitea.config.server.ROOT_URL` にはユーザーが実際にアクセスできる URL を設定してください。たとえば、ポート `8080` を直接公開する場合は `http://git.example.com:8080/` です。
- **スキーマの不一致。** [values.schema.json](values.schema.json) には `gitea.admin_username`、`gitea.admin_password`、`mysql` が定義されています。チャートでは `gitea.admin` 配下の設定と PostgreSQL を使用します。利用可能な設定項目は [values.yaml](values.yaml) を参照してください。
- **相対パス。** `./gitea`、`./postgresql/data`、`./runner/data`、`./runner/config` は TeaChart のプロジェクトディレクトリを基準に解決されます。デフォルトは現在の作業ディレクトリです。既存データに引き続きアクセスするには、同じディレクトリを使用してください。
- **ルートレス環境の SSH。** デフォルトの転送先はコンテナのポート `22` ですが、組み込み SSH サーバーは `2222` で待ち受けます。デフォルトのルートレスイメージを使う場合は、待ち受けポートと公開ポートに合わせて `service.ssh.port` と `gitea.config.server.SSH_PORT` を両方とも `2222` に設定してください。`SSH_DOMAIN` は `DOMAIN` を継承し、デフォルトでは HTTP ポートも含みます。正しい SSH クローン URL を生成するには、`gitea.config.server.SSH_DOMAIN` に接続可能なホスト名をポート番号なしで指定してください。たとえば `git.example.com`、ローカルから接続する場合は `localhost` を使用します。
