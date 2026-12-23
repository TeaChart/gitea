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

**`gitea.admin.password` と `postgresql.auth.password` にはデフォルト値がないため、必ず両方を設定してください。** 不足している場合、`teachart install`、`upgrade`、`lint`、`convert` は不足しているキー名を表示して停止します。`postgresql.enabled: false` の場合に必要なのは管理者パスワードだけです。以下を `my-values.yaml` として保存し、2 つのプレースホルダーをそれぞれ異なるランダムな長いパスワードに置き換えてください。ランナーのスクリプトが管理者パスワードを URL に直接埋め込むため、パスワードには英数字のみを使用してください。引用符は外さないでください。数字だけのパスワードを引用符なしで書くと数値として読み込まれ、`12345678` が `1.2345678e+07` になるように、内容が変わることがあります。このファイルと生成される `.teachart/` ディレクトリは非公開にしてください。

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

Gitea の起動後、<http://127.0.0.1:3000> を開き、`gitea_admin` と新しい管理者パスワードでログインします。`gitea.admin.username` を変更した場合は、変更後のユーザー名を使用してください。**サイト管理 > Actions > ランナー** で `gitea_runner` がオンラインであることを確認します。オンラインでもジョブがないランナーは **アイドル**（Idle）と表示されます。

デフォルトのアドレスはホスト自身からしか使えません。他のマシンからアクセスする場合は、[アドレスとポート](#アドレスとポート)に従って `gitea.config.server.ROOT_URL` を設定してください。

既存の環境を更新する場合は、先に [0.1.0 へのアップグレード](#010-へのアップグレード)をお読みください。

## 0.1.0 へのアップグレード

コマンドはすべて、インストール時と同じプロジェクトディレクトリで実行します。インストール時に `-p`、`--project-directory`、`--temp-dir-name` を指定した場合は、同じフラグを付けてください。

### 1. 現在のパスワードのままアップグレードする

以前のバージョンには公開されたデフォルトパスワードがありましたが、0.1.0 で廃止しました。`teachart upgrade` は以前に自分で指定した値を引き継ぎますが、旧チャートのデフォルト値は引き継ぎません。デフォルトのパスワードを使っていた場合は、アップグレード前に旧パスワードを `my-values.yaml` に記入してください。ファイルにある他の設定や、自分で設定したパスワードはそのまま残します。

```yaml
gitea:
  admin:
    password: "r8sA8CPHD9!bt6d"
postgresql:
  auth:
    password: "gitea"
```

新しいチャートを取得してからアップグレードします。

```sh
teachart repo update gitea
teachart upgrade -f my-values.yaml
```

- `upgrade` にチャート名は不要です。インストール時に記録されたチャートを使用します。ローカルのチャートディレクトリからインストールした場合は `repo update` を省略し、そのディレクトリを更新してください。
- `--commit` を指定してインストールした場合は、`--version latest` を付けてください。付けないと元のコミットのままになります。
- インストール記録がないというエラーが出る場合は、記録機能のない古い TeaChart でインストールされています。代わりに、同じディレクトリで `teachart install gitea -f my-values.yaml` を実行してください。
- パスワードが不足している場合、アップグレードはコンテナに変更を加える前に停止します。稼働中のコンテナとデータには影響しません。
- 数字だけのパスワードを引用符なしで書いている場合は、そのまま残してください。Gitea と PostgreSQL では、`12345678` なら `1.2345678e+07` のように、変換後の内容がすでに使われています。引用符を付けるとパスワードが変わってしまうため、次の手順でパスワードを変更するときに付けてください。

**この 2 つの旧パスワードは公開されています。** どちらかを使っていた場合は、続けて変更してください。

### 2. パスワードを変更する

**管理者パスワード。** `my-values.yaml` の `gitea.admin.password` を新しいパスワードに変更し、アップグレードします。初期設定サービスが既存アカウントのパスワードを更新します。

```sh
teachart upgrade -f my-values.yaml
```

**データベースのパスワード。** PostgreSQL が `postgresql.auth.password` を読み込むのは、データベースを最初に作成するときだけです。**設定ファイルだけを変更すると、Gitea がデータベースに接続できなくなります。** 先にデータベース側のパスワードを変更してください。

1. `teachart status` の `CONTAINER` 列で `postgresql` のコンテナ名を確認します。通常は `PROJECT-postgresql-1` で、`PROJECT` はプロジェクトディレクトリの名前、または `-p` で指定した名前です。

   ```sh
   teachart status
   ```

2. そのコンテナでデータベースのセッションを開きます。`-n` を付けると、`psql` はコマンド履歴を保存しません。`postgresql.auth.username` や `postgresql.auth.database` を変更している場合は、この手順と次の手順の名前を読み替えてください。

   ```sh
   docker exec -it PROJECT-postgresql-1 psql -n -U gitea -d gitea
   ```

3. `psql` のプロンプトで新しいパスワードを設定し、終了します。ここで入力すれば、パスワードはシェルの履歴に残りません。`ALTER ROLE` と表示されれば変更は完了です。

   ```sql
   ALTER USER gitea WITH PASSWORD 'REPLACE_WITH_NEW_DATABASE_PASSWORD';
   \q
   ```

4. `my-values.yaml` の `postgresql.auth.password` を同じパスワードに変更し、すぐにアップグレードします。ここでは `--force-recreate` が必要です。付けないと、Gitea は古いパスワードのまま動き続けます。

   ```sh
   teachart upgrade -f my-values.yaml --force-recreate
   ```

すでに設定ファイルだけを変更してしまった場合は、現在 `my-values.yaml` にあるパスワードで手順 1 から 3 を実行してください。Gitea が再び接続できるようになります。

**データベースのパスワード変更前へのロールバック。** `teachart rollback` で古いパスワードに戻るのは設定だけで、PostgreSQL 側のパスワードは戻りません。そのため、Gitea がデータベースに接続できなくなります。ロールバックする前に、`ALTER USER` でデータベースのパスワードを古いものに戻してから、`teachart rollback --force-recreate` を実行してください。すでにロールバックした場合は、`teachart upgrade -f my-values.yaml --force-recreate` で新しいパスワードに戻すこともできます。

### 3. 旧 `values.yaml` を丸ごとコピーした場合は `SSH_PORT: 22` を削除する

設定ファイルが旧 `values.yaml` の完全なコピーである場合は、`gitea.config.server` の `SSH_PORT: 22` を削除してください。残しておくと、SSH クローン URL のポートが 22 のままになります。その他の古い行は残しておいてもかまいません。

そのファイルですでにインストールまたはアップグレードした場合は、行を削除するだけでは足りません。`upgrade` は記録済みの値も引き継ぐためです。一度だけ `--reset-values` を付けて、記録された値を破棄してください。このときはコマンドで渡した値だけが有効になるので、以前 `--set` で渡したものも含め、すべての設定がファイルにあることを確認してください。

```sh
teachart upgrade -f my-values.yaml --reset-values --force-recreate
```

### 4. その他の変更点を確認する

**削除された設定項目。** 以下のキーが残っているファイルも使えますが、キーは無視されます。

- `global.imagePullSecrets` と `global.storageClass`
- `deployment.annotations`
- `gitea.metrics.serviceMonitor`
- `gitea.ssh.image.repository`、`gitea.ssh.image.tag`、`gitea.ssh.image.rootless`
- `postgresql.primary.persistence.size`
- `signing.privateKey` と `signing.existingSecret`

**型チェックの厳格化。** [values.schema.json](values.schema.json) が `values.yaml` と一致するようになりました。以下の書き方は以前は受け付けられていましたが、今後はエラーになります。引用符なしの数字だけのパスワードは引き続き使えます。

- `postgresql.enabled` と `signing.enabled` に、引用符付きの `"true"` や `"false"` を書いたもの。以前は `"false"` が真として扱われていました。引用符を外してください。
- `postgresql.enabled` と `signing.enabled` に `1` や `0` を書いたもの。`true` または `false` と書いてください。
- `gitea.ports.http` と `gitea.ports.ssh` に `0` を指定したもの。以前は Docker がランダムなポートを選んでいました。クローン URL に使われるため、ポートを明示してください。
- `service.ssh.port` に `"22/tcp"` のようなプロトコルの接尾辞を付けたもの。数字だけを書いてください。
- `IfNotPresent`、`Always`、`Never` 以外の `pullPolicy`。以前は無視されていました。
- 以前は無視されていた他の設定項目で、型が正しくないもの。`deployment.terminationGracePeriodSeconds` は単位なしの整数、`deployment.labels` はマッピング、`global.hostAliases` は `ip` と `hostnames` を持つ項目のリスト、`gitea.ssh.logLevel` は文字列で指定してください。

**新しく使えるポートの書き方。** `gitea.ports.http` と `gitea.ports.ssh` に、引用符で囲んだ数字や、`"127.0.0.1:3000"` のようなホストのアドレス付きの値を指定できるようになりました。以前は引用符なしの数字だけでした。`service.http.port` と `postgresql.ports.postgresql` でも、引用符で囲んだ数字が使えるようになりました。以前は無効なアドレスが生成されていました。

**動作の変更。**

- Web とクローンのアドレスは、`gitea.ports.http` と `gitea.ports.ssh` に連動するようになりました。`ROOT_URL`、`DOMAIN`、`SSH_DOMAIN`、`SSH_PORT` を自分で設定している場合は、その値が優先されます。`service.ssh.port` と `SSH_PORT` を両方とも `2222` にする以前の回避策も引き続き有効です。
- `ROOT_URL` だけを設定している場合、`DOMAIN` はその URL のホスト名になります。`SSH_DOMAIN` は `DOMAIN` のポートを引き継がなくなりました。
- `service.ssh.port` は、ポートの転送先に加えて待ち受けポートも変更するようになりました。
- Gitea の停止時に、正常終了を最大 60 秒待つようになりました（`deployment.terminationGracePeriodSeconds`）。以前は Compose のデフォルトの 10 秒でした。
- 3 つの `pullPolicy`、`deployment.labels`、`global.hostAliases`、`gitea.ssh.logLevel` は、以前は効果がありませんでしたが、今後は反映されます。設定済みの値を確認してください。
- `signing.enabled` は、稼働中の `gitea` サービスにも `GNUPGHOME` を設定するようになりました。

## アンインストール

同じプロジェクトディレクトリで以下のコマンドを実行します。

```sh
teachart uninstall
```

デフォルトでは TeaChart がコンテナと `.teachart/` を削除します。ホスト上のデータディレクトリと設定ディレクトリは残ります。

## 設定リファレンス

以下の表は [values.yaml](values.yaml) の設定項目をまとめたものです。

### グローバル設定

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `global.imageRegistry` | `""` | 3 種類のイメージのレジストリを上書きします。完全なイメージ参照を指定したものは除きます。 |
| `global.hostAliases` | `[]` | 3 つの Gitea サービスに追加するホスト名。各項目に `ip` と `hostnames` のリストを指定します。 |

### サービス

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `service.http.port` | `3000` | コンテナ内の HTTP ポート。ランナーの接続先も連動します。[アドレスとポート](#アドレスとポート)を参照してください。 |
| `service.ssh.port` | `""` | コンテナ内の SSH ポート。空の場合、ルートレスイメージでは `2222`、ルートフルイメージでは `22` になります。値を指定すると、待ち受けポートと転送先が同時に変わります。 |

### イメージ

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `image.registry` | `""` | Gitea のレジストリ。 |
| `image.repository` | `gitea/gitea` | 3 つの Gitea サービスで共用するイメージリポジトリ。 |
| `image.tag` | `""` | 空の場合は [Chart.yaml](Chart.yaml) の `appVersion` を使用します。現在は `28.4.0` です。 |
| `image.digest` | `""` | イメージを固定するために `@` の後に付加するダイジェスト。 |
| `image.pullPolicy` | `IfNotPresent` | イメージの取得ポリシー。`IfNotPresent`、`Always`、`Never` を指定でき、それぞれ Compose の `pull_policy` の `missing`、`always`、`never` になります。 |
| `image.rootless` | `true` | 生成するタグに `-rootless` を付け、ルートレス用の初期設定と SSH のデフォルト値を使用します。既存の環境で切り替えると SSH ホスト鍵が変わるため、クライアント側で `known_hosts` の古いエントリーを削除する必要があります。 |
| `image.fullOverride` | `""` | 完全なイメージ参照。イメージに合わせて `image.rootless` も個別に設定してください。 |

### デプロイ

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `deployment.env` | `[]` | `gitea-init` と `gitea-config` のみに渡す `NAME=value` 形式の追加環境変数。 |
| `deployment.terminationGracePeriodSeconds` | `60` | `gitea` サービスの停止時に、強制終了するまで待つ秒数。 |
| `deployment.labels` | `{}` | `gitea` サービスに付けるラベル。 |

### 署名

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `signing.enabled` | `false` | 3 つの Gitea サービスで `GNUPGHOME` を設定します。チャートは鍵をインポートしないため、`signing.gpgHome` に自分で配置してください。 |
| `signing.gpgHome` | `/data/git/.gnupg` | 有効時に使用する GPG ディレクトリ。 |

### Gitea

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `gitea.volumes.data` | `./gitea` | `/data` にマウントするホストディレクトリ。 |
| `gitea.ports.http` | `3000` | ホストで公開する HTTP ポート。デフォルトの `ROOT_URL` にも使われます。`"127.0.0.1:3000"` のようにホストのアドレスを付けると、そのアドレスでのみ待ち受けます。 |
| `gitea.ports.ssh` | `2222` | ホストで公開する SSH ポート。SSH クローン URL のデフォルトのポートにもなります。同様にホストのアドレスを付けられます。 |
| `gitea.admin.username` | `gitea_admin` | 初期設定とランナー登録に使用する管理者のユーザー名。 |
| `gitea.admin.password` | `""` | **必須。** 初期設定時に同期する管理者パスワード。英数字を使用してください。 |
| `gitea.admin.email` | `"gitea@local.domain"` | 管理者の作成時に使用するメールアドレス。 |
| `gitea.metrics.enabled` | `false` | `[metrics]` の `ENABLED` のデフォルト値。 |
| `gitea.config` | `{}` | `app.ini` に書き込む Gitea の設定。 |
| `gitea.ssh.logLevel` | `"INFO"` | OpenSSH のログレベル。OpenSSH を使うルートフルイメージでのみ有効です。 |

#### アドレスとポート

チャートは `gitea.config.server` の以下のキーを自動的に補います。自分で設定した値が優先されます。

| キー | 自動設定される値 |
| --- | --- |
| `ROOT_URL` | `http://127.0.0.1:<port>/`。ポートは `gitea.ports.http` から取得します。`DOMAIN` だけを設定した場合は `http://<DOMAIN>` となり、ポートは追加されません。 |
| `DOMAIN` | `127.0.0.1`。`ROOT_URL` だけを設定した場合は、その URL のホスト名になります。 |
| `SSH_DOMAIN` | `DOMAIN` からポートを除いた値。 |
| `SSH_PORT` | `gitea.ports.ssh` のポート。 |

**他のマシンからのアクセス。** `ROOT_URL` には、ユーザーが実際に開く URL を設定してください。HTTP と SSH のクローン URL にもそのホスト名が使われます。

```yaml
gitea:
  config:
    server:
      ROOT_URL: "http://git.example.com:3000/"
```

既存の環境で `gitea.config` を変更した場合は、`teachart upgrade -f my-values.yaml --force-recreate` を実行して反映してください。`--force-recreate` を付けないと、稼働中の Gitea が古い設定のまま動き続けることがあります。

**SSH サーバー。** ルートレスイメージは Gitea の組み込み SSH サーバーを、ルートフルイメージは OpenSSH を使用します。ルートフルイメージで `gitea.config.server.START_SSH_SERVER` を `true` にすると組み込みサーバーに切り替わり、デフォルトでは `2222` で待ち受けます。組み込みサーバーでは、`gitea.config.server.SSH_LISTEN_PORT` が `service.ssh.port` より優先されます。

**コンテナ内の HTTP ポート。** `gitea.config.server.HTTP_PORT` を設定すると、`service.http.port` より優先されてコンテナのポートになります。ランナーは登録時にサーバーのアドレスを保存します。既存の環境でコンテナのポートを変更した場合は、`./runner/data/.runner` を削除してランナーのコンテナを再起動してください。再登録が完了したら、Gitea の **サイト管理 > Actions > ランナー** で、`runner.name` と同じ名前のランナーのうち、オフラインになっている古い登録を削除してください。

#### `gitea.config` が `app.ini` に反映される仕組み

`gitea.config` 直下の各マッピングの名前が INI のセクション名になり、各項目が `KEY=value` 形式で 1 行ずつ書き込まれます。たとえば、`gitea.config.server.LANDING_PAGE` を `explore` にすると、`[server]` に `LANDING_PAGE=explore` が生成されます。トップレベルでスカラー値を指定できるキーは `APP_NAME`、`RUN_USER`、`RUN_MODE` のみです。これらは INI のルートに書き込まれます。

[テンプレートのヘルパー](templates/_helpers.tpl) がデフォルト値を補い、空でないセクションをそれぞれ Compose の設定としてマウントします。PostgreSQL が有効な場合はデータベースの種類、名前、ユーザー、パスワードを設定し、ホストが未指定ならホストも補います。[初期化スクリプト](templates/scripts/gitea/config_environment.sh) は各項目を大文字の環境変数 `GITEA__SECTION__KEY`（ルートでは `GITEA____KEY`）に変換します。次に、優先順位の高い既存の `GITEA__` 変数を復元し、`environment-to-ini` を実行して `/data/gitea/conf/app.ini` に書き込みます。

### PostgreSQL

| キー | デフォルト値 | 説明 |
| --- | --- | --- |
| `postgresql.enabled` | `true` | データベースサービスを有効にし、Gitea が PostgreSQL を使用するように設定します。 |
| `postgresql.image.registry` | `""` | PostgreSQL のレジストリ。 |
| `postgresql.image.repository` | `postgres` | PostgreSQL イメージのリポジトリ。 |
| `postgresql.image.tag` | `"19.0"` | PostgreSQL イメージのタグ。 |
| `postgresql.image.digest` | `""` | イメージを固定するダイジェスト。 |
| `postgresql.image.pullPolicy` | `IfNotPresent` | イメージの取得ポリシー。指定できる値は `image.pullPolicy` と同じです。 |
| `postgresql.image.fullOverride` | `""` | PostgreSQL の完全なイメージ参照。 |
| `postgresql.auth.password` | `""` | **必須**（`postgresql.enabled` が `false` の場合を除く）。データベースの初期化と Gitea からの接続に使用するパスワード。英数字を使用してください。後から変更する場合は、[パスワードを変更する](#2-パスワードを変更する)の手順に従ってください。 |
| `postgresql.auth.database` | `gitea` | 初期データベース名。 |
| `postgresql.auth.username` | `gitea` | Gitea が使用するデータベースユーザー。 |
| `postgresql.ports.postgresql` | `5432` | PostgreSQL が待ち受け、Gitea が接続するポート。ホストには公開されません。 |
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
| `runner.image.pullPolicy` | `IfNotPresent` | イメージの取得ポリシー。指定できる値は `image.pullPolicy` と同じです。 |
| `runner.image.fullOverride` | `""` | ランナーの完全なイメージ参照。 |
| `runner.volumes.data` | `./runner/data` | ランナーの状態を保存するために `/data` にマウントするホストディレクトリ。 |
| `runner.volumes.config` | `./runner/config` | `/config` にマウントするホストディレクトリ。起動時に `/config/config.yaml` が再生成されます。 |
| `runner.labels` | `ubuntu-latest:docker://node:24-bookworm,ubuntu-24.04:docker://node:24-bookworm,ubuntu-22.04:docker://node:24-bookworm` | ワークフローのラベルとジョブ用イメージの対応をカンマ区切りで指定します。 |
| `runner.kubernetes.labels` | `ubuntu-latest:kubernetes://node:24-bookworm,ubuntu-24.04:kubernetes://node:24-bookworm,ubuntu-22.04:kubernetes://node:24-bookworm` | Helm チャートへの変換後に、`runner.labels` の代わりに使うラベルの対応。 |

## 既知の問題

- **相対パス。** `./gitea`、`./postgresql/data`、`./runner/data`、`./runner/config` は TeaChart のプロジェクトディレクトリを基準に解決されます。デフォルトは現在の作業ディレクトリです。既存データに引き続きアクセスするには、同じディレクトリを使用してください。
