# Alpine PostgreSQL ハードニング構成

Docker Engine または Mac の Docker Desktop（Linux containers）、Compose v2（up --wait 対応）、Make、OpenSSL を使う。Mac M3では arm64 でビルドする。データ領域は PostgreSQL 18 の公式レイアウトに合わせ、/var/lib/postgresql に名前付きボリュームをマウントする。

| Composeサービス | 同梱機能 | 接続 |
|---|---|---|
| db | PostgreSQL 18.7、pgvector 0.8.7 | ホストの127.0.0.1:5432。アプリはappロール、DB名はappdb |
| timeseries-lab | PostgreSQL 18.6、pgvector 0.8.7、TimescaleDB Community 2.32.0 | 専用ボリューム。network_mode: none。コンテナ内のpsqlを使う |

2026-11-19 時点の版。TimescaleDB 2.32.0 の公式対応上限は PostgreSQL 18.6。18.6には18.7で修正された既知の脆弱性が残るため、labは信頼できるデータでのローカル実験用。インターネット公開や本番データの投入は避ける。Alpineの更新だけではPostgreSQLバイナリの修正は入らない。

## 起動

展開後、Makefileのあるディレクトリで実行する。

```sh
make up
docker compose exec db psql -U postgres -d appdb -c '\dx'
```

初回は.secretsに管理用（`admin_password`）・マイグレーション用（`migrator_password`）・アプリ用（`app_password`）のパスワードを個別に生成する。スキーマ`app`の所有権とDDL実行は`migrator`ロールに分離し、`app`ロールには`app`スキーマの`USAGE`および`migrator`が作成したテーブル・シーケンスへのDML権限と`statement_timeout`（30秒）・`idle_in_transaction_session_timeout`（60秒）のみを付与する。上のpsqlはコンテナ内のOSユーザーpostgresによるローカルpeer認証の管理接続であり、`postgres`ロールのTCPログインは`pg_hba.conf`で拒否する。ポートを変える場合は PG_HOST_PORT=55432 make up とする。

```sh
make up SERVICE=timeseries-lab
docker compose exec timeseries-lab psql -U postgres -d appdb -c '\dx'
```

通常の停止は docker compose --profile lab down。名前付きボリュームと.secretsを保管する。初期化SQLとパスワード設定は空のボリュームで一度だけ実行される。ファイルを書き換えるだけで既存ロールのパスワードは変わらない。初期化中断時はログとデータを確認し、既存ボリュームを自動削除しない。

## OS修正の取り込み

make build は --pull --no-cache で、固定したマルチアーキテクチャのベースイメージから apk upgrade --no-cache を再実行する。Alpine 3.24の同一ブランチにある修正を取り込める。ビルド時のapkリポジトリは可変なので、同一ソースの再ビルドでも結果は変わる。GitのcommitとベースdigestはDockerfileおよびcompose.yamlに固定した。PostgreSQL、pgvector、TimescaleDB自体の更新時はこれらを更新する。

```sh
make test                       # 独立した一時プロジェクトで再ビルド・検証
make archive                    # 検証した通常版を pg-hardened-db.tar に出力
make test SERVICE=timeseries-lab
```

archive の出力を別ホストへ運ぶ場合は docker load -i pg-hardened-db.tar。対象CPUはビルドしたホストと同じものを使う。Composeの制約も一緒に適用する。make upは再ビルドするので、tarと同じイメージを起動したいときは、次のようにComposeのプロジェクト用タグを付けて起動する。

```sh
./scripts/secrets.sh
docker tag local/pg-hardened:db pg-hardened-db
docker compose -p pg-hardened up -d --no-build --wait db
```

make scan は起動中のサービスの実イメージIDをTrivyで検査し、全重大度・修正版未提供分を含むOSパッケージの結果をscan.jsonに保存する（Trivy CLIが必要）。公式ベースと比較する際は対象CPUと脆弱性DBの更新時刻を揃え、CVE・パッケージ・収録版・修正版を比較する。ソースビルドの本体と拡張は上流のセキュリティ情報にも照合する。

付属GitHub Actionsはリポジトリに配置して有効化すると、push、PR、手動起動、定期実行でamd64/arm64を個別にビルド・検証する。OSスキャン全件を保存し、修正版のあるHigh/Criticalが残れば失敗する。手動実行で通過したジョブは docker load 可能な圧縮イメージも出力する。レジストリへの公開や稼働中のDBへの適用は手動。

## 実行時と検証の範囲

イメージの既定ユーザーは70:70。Composeはroot filesystemを読み取り専用にし、全Linux capabilitiesを削除してno-new-privileges、プロセス数上限（pids_limit: 200）、メモリ上限（mem_limit: 1g）を指定する。データは永続ボリューム、ソケットと一時領域はtmpfsを使う。ビルド用のGit、Cコンパイラ、CMakeはビルドステージだけに追加する。ベースが提供するICU・LLVM・contribなどの機能を引き継ぐ。PAMや追加言語ランタイムは上流のAlpine構成に従う。

TCP認証は非スーパーユーザー（migrator/app）のみSCRAM、スーパーユーザー（postgres）のTCP接続は拒否、ローカルソケットはpeer。ComposeのファイルシークレットをUID 70から読めるようにし、ホスト側の親ディレクトリを0700で保護する。機密ファイルはビルドコンテキスト・Git・イメージから除外する。通常版のホスト向けTCPはループバック限定で、TLSは構成していない。

test は新規初期化、非root、実効capability、昇格禁止、リソース上限、正誤パスワード、postgresのTCP拒否、migratorによるDDL/HNSW/btree_gist作成、appによるDML・タイムアウト設定・RLS無効化/DROP/CREATE拒否、コンテナ再作成後のデータ、別DBへのダンプ復元を検査する。labではhypertable・継続集計の明示的な更新と復元も検査する。利用者のボリュームとは異なるランダム名のプロジェクトを使う。既存の拡張の版を上げる場合はDBコピーで ALTER EXTENSION と復元を別途リハーサルする。特にTimescaleDBの旧共有ライブラリ・更新SQLを必要とする更新には専用の移行イメージを用意する。

## 一次資料

- [Docker Official Imagesの更新方針](https://github.com/docker-library/official-images#library-definition-files)
- [Alpineのサポート対象](https://alpinelinux.org/releases/)
- [PostgreSQLのセキュリティ情報](https://www.postgresql.org/support/security/)
- [pgvectorの変更履歴](https://github.com/pgvector/pgvector/blob/master/CHANGELOG.md)
- [TimescaleDB 2.32.0の対応範囲](https://github.com/timescale/timescaledb/releases/tag/2.32.0)
