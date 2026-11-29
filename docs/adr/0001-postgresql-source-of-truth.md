# ADR 0001 — PostgreSQL（`pg-hardened`）を知識状態の正本にする

- 状態: **採用（`pg-hardened` 構成で具体化・Veteran DDL 実測検証前）**
- 日付: 2026-11-15（2026-11-22 改訂: `pg-hardened/` 独自ビルド構成およびロール・拡張分離を反映）

## 背景

知識には複数版、2時点照会（Bitemporal）、参照整合性、行レベルセキュリティ（RLS）、ハイブリッド検索（FTS + ベクトル）が必要である。分析処理は原則の抽象化（Knowledge Compaction）に関与するが、分析結果をそのまま確定知識へ書き戻すことは避けたい。また個人開発の長期運用では、常駐する DB プロセスを増やさず、かつセキュリティパッチ適用・バックアップ復元を再現可能に保つ必要がある。

## 判断

1. **正本 Registry は `pg-hardened` の `db` サービスを採用する**
   - 構成: **PostgreSQL 18.7**（`postgres:18.7-alpine3.24` digest 固定）＋ **pgvector 0.8.7**（commit 固定、ソースビルド）。
   - ハードニング: 非 root（`70:70`）、`read_only: true`、`cap_drop: [ALL]`、`no-new-privileges:true`、ホスト接続は `127.0.0.1` ループバック限定、TCP は `scram-sha-256`、ローカルは `peer`。
   - 権限分離: アプリ接続は `app` ロール（`LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS`）および専用スキーマ `app` を使用する。`NOBYPASSRLS` により、将来導入するプロジェクト境界 RLS がアプリ接続に対して確実に強制される。
   - **拡張の管理者責務**: `app` ロールは `NOSUPERUSER` であるため、Bitemporal の GiST 排他制約に必須の `btree_gist`（および必要に応じ `pgcrypto`）は、`vector` 拡張と同様に管理者（`postgres`）側の初期化（`pg-hardened/init/10-init.sh` または管理者マイグレーション手順）で有効化する。
2. **TimescaleDB は正本 DB に同居させず、隔離実験専用とする**
   - `pg-hardened` の `timeseries-lab` サービス（PostgreSQL 18.6 + `pgvector` 0.8.7 + TimescaleDB Community 2.32.0）は、TimescaleDB 2.32.0 の対応上限が PG 18.6 であり 18.7 のセキュリティ修正が含まれないため、`network_mode: none` かつ**信頼できるダミー／ローカル実験データ専用**とする。
   - 個人開発規模の通常実行イベントはまず正本 `db`（PG 18.7）の通常テーブルで扱い、数千万行規模に達し TimescaleDB が PG 18.7+ へ対応した時点で再評価する。
3. **横断分析は非定駐 DuckDB（Elixir Port 起動）で行う**
   - DuckDB は常駐プロセスにせず、Compaction・横断分析時のみ一貫した Snapshot に対して Port 経由で実行する。結果は `proposed` / `candidate` 提案としてのみ PostgreSQL 正本へ戻す。
4. **Knowledge Lake はローカル一次記録＋ハッシュ参照で管理する**
   - ローカルのハーネス記録・証跡と保持・削除ポリシーを別管理し、外部 SaaS を必須前提にしない。

## 他案

- **SQLite のみ**: 常駐プロセス不要で軽いが、PostgreSQL の `tstzrange`＋GiST 二次元排他制約（`EXCLUDE USING gist`）、`pgvector`、RLS（`NOBYPASSRLS`）を一貫した DB 制約として強制できず、高機能な長期資産基盤としての厳密性が低下するため不採用。
- **DuckDB のみ**: 分析は得意だが主台帳の頻繁なトランザクション更新・FK・RLS 運用を目的とする選択ではない。
- **専用 GraphDB 追加**: 複雑な関係探索が必要になった時点で評価。初期は PostgreSQL の `knowledge_edges` と再帰 CTE で 1〜2 ホップ探索を行う。

## 決定に伴う試験

- `pg-hardened` の `db` サービス（PG 18.7 + `pgvector` 0.8.7）に対し、管理者ロールで `btree_gist` を有効化したうえで、Veteran のコアスキーマおよび `database/tests/001_bitemporal_as_of.sql`（2時点照会・GiST 排他制約拒否）を実行検証する。
- `app` ロール（`NOSUPERUSER` / `NOBYPASSRLS`）で RLS によるプロジェクト間分離、Ecto マイグレーション、DuckDB Snapshot 再現性、および `pg_dump` / `pg_restore` によるバックアップ復旧を確認する。
