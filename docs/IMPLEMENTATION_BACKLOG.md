# 実装バックログ（v0.3 / 2026-11-22 改訂 — 最小の垂直スライスから）

設計資料を一括実装するのではなく、各作業で「何を証明したいか」を固定する。
技術前提は **[REQUIREMENTS.md](./REQUIREMENTS.md)**・**[ADR 0001](./adr/0001-postgresql-source-of-truth.md)**・**[ADR 0003](./adr/0003-elixir-otp-python-free-local-first.md)** に従い、**Elixir/OTP メイン・Python 非依存・`pg-hardened` (`db`: PG 18.7 + `pgvector` 0.8.7)・第 1 取込/配布対象: OpenCode** とする。

---

## P0 — オフライン仕様・契約・DB 環境の固定

- [x] 理論・数式の意味、仮定、失敗条件を記述（`docs/THEORY_AND_MATH.md`）。
- [x] エージェント規約と管理 Skills（7種）を定義。
- [x] 要件再評価とローカル現物監査を完了し、`docs/REQUIREMENTS.md`（`REQ-01`〜`REQ-08`）・`ADR 0001` 改訂・`ADR 0003` を確定。
- [x] `pg-hardened/` 独自ビルド構成（`db`: PG 18.7 + `pgvector` 0.8.7、`timeseries-lab`: PG 18.6 + TimescaleDB 2.32.0 隔離実験）を配置。
- [ ] リポジトリの Git 初期化と重複整理（ルート直下の旧 `agent-knowledge-warehouse-architecture-v0.1.md` の扱い決定）。
- [ ] `fixtures/evaluation_cases.jsonl` の期待値をレビューし凍結（偽エラーノイズ・配布失効ケースの追加を含む）。
- [ ] `pg-hardened/` の `make test` を実行し、PG 18.7 + `pgvector` 0.8.7 のハードニング検証を通過させる。

---

## P1 — `pg-hardened` PostgreSQL Ledger ＋ Elixir/OTP コア立ち上げ（`REQ-03`, `REQ-04`）

- [ ] **管理者拡張とスキーマ整合**: `pg-hardened` の `db` サービスに対し、管理者ロール（`postgres`）で `btree_gist`（必要に応じ `pgcrypto`）を有効化する手順／初期化 SQL を整備し、`app` ロール（`NOSUPERUSER`, `NOBYPASSRLS`）＋ `app` スキーマ運用と整合させる。
- [ ] **Elixir/OTP プロジェクト初期化**: `mix.exs`（`Ecto`, `Postgrex`, `Pgvector`, JSON Schema 検証ライブラリ等）を作成し、既存 `tools/validate_project.py` / `tests/test_contracts.py` の静的契約チェックを `ExUnit` へ移植して Python 依存を解消する。
- [ ] **v0.3 コアスキーマの Ecto マイグレーション化**: `0001_core.sql` をベースに、v0.3 追加要素（正規化 `evidence`、`applicability_rules`、`context_comparisons`、`decision_features`、`decisions` の評価時点列、`sharing_scope`、`artifact_distributions`）を実装する。
- [ ] **Bitemporal 実 DB 検証**: `database/tests/001_bitemporal_as_of.sql` 相当を `ExUnit` 統合テストとして実行し、2時点照会（`known_at` 過去版 vs 訂正版）と重複正本投影の `exclusion_violation` 拒否を確認する。
- [ ] **RLS とプロジェクト境界テスト**: `app` ロール（`NOBYPASSRLS`）上で `project_only` / `global_approved` の RLS ポリシーを適用し、別プロジェクトデータへの検索・参照・並列更新が DB 層で拒否されることを確認する。

---

## P2 — OpenCode 取込 ＋ 多段検索・適用判断 ＋ 配布台帳（第 1 垂直スライス: `REQ-01`, `REQ-02`, `REQ-05`）

- [ ] **`Veteran.Ingestion.Adapter` Behaviour 定義**: ハーネス非依存の正規化イベント／Evidence 契約と、増分カーソル・冪等性（`ingest_receipts`）・消失検知（`vanished`）を Elixir/OTP で実装する。
- [ ] **第 1 アダプター: OpenCode（`opencode.db`）**: 読み取り専用 SQLite 接続（`exqlite` または Port DuckDB）で許可済みプロジェクトの `project` / `session` / `message` / `part` を増分取込し、Evidence / Observation / Task Opportunity へ正規化する。探索コマンド由来の偽エラーノイズと実障害を分離するルールを検証する。
- [ ] **型付き 3 値論理ゲート（第 1 判定段）**: `feature_vocabulary` と `applicability_rules` を用いた決定論的 $\operatorname{Permit}(p, x)$（`eligible` / `review` / `deny`）を Elixir で実装し、トークン消費ゼロで明白な不適用・必須未知を分離する。
- [ ] **ハイブリッド検索 ＋ ローカル Embedding（Port 分離）**: `pgvector` + PostgreSQL FTS + 構造検索（RRF）＋ 1〜2 ホップ証拠・反例復元を実装。ローカル Embedding は Python を使わず、Elixir Port 経由の薄い Rust ワーカー（`fastembed-rs` / `ort`）または `llama.cpp` で生成する。
- [ ] **選択的意味判定ゲート（第 2 判定段）と縮退運転（`REQ-08`）**: 第 1 段通過候補のみを Port ローカル小型モデル / d1 / LLM アダプターで評価。ワーカー停止時に `insufficient_evidence` 保留へ安全縮退することを確認する。
- [ ] **OpenCode 向け配布・失効台帳（`REQ-05`）**: 承認済み原則・Skill を `.agents/skills/` 等へ配布記録し、反例による `challenged` / `deprecated` 遷移時に `stale` 検知とハッシュ検証が動くことを確認する。

---

## P3 — Port DuckDB 横断分析・Knowledge Compaction・対照評価（`REQ-06`, `REQ-07`）

- [ ] **Elixir Port 経由の非定駐 DuckDB ワーカー**: 一貫した PostgreSQL Snapshot（またはエクスポート Parquet）に対してバッチ分析を実行し、完了後にプロセス終了・メモリ解放されること、`input_snapshot_sha256` で結果再現できることを確認する。
- [ ] **Knowledge Compaction（`Case → Principle → Constraint/Skill`）**: 反例・境界テスト付きで原則候補を提案し、境界回帰テスト不合格時は昇格を自動ブロックする。
- [ ] **生存者バイアス分析**: `task_opportunities` の各段階離脱率と未検証率を定期集計する。
- [ ] **精度 × 長期 TCO の対照評価（`REQ-07`）**: `EVALUATION_PLAN.md` に従い、`BASE-1` / `BASE-2` と `VET-CORE`（および内部群 A〜F）を同一条件で比較測定する。
- [ ] **（任意・隔離検証）TimescaleDB 実験**: 高頻度イベントが必要になった場合のみ、`pg-hardened` の `timeseries-lab`（PG 18.6 + TimescaleDB 2.32.0, `network_mode: none`）でダミーデータによる Hypertable・重複受信試験を実施する（本番データは投入しない）。

---

## P4 — MCP サーバー統合と残り 5 ハーネスへの横展開

- [ ] **Elixir MCP / CLI サーバー**: Read-only MVP（`recall_cases`, `evaluate_principle`, `resolve_skills`, `inspect_lineage`）を OpenCode から接続検証し、提案専用書込（`capture_case`, `propose_compaction`, `sync_distributions`）を追加する。
- [ ] **第 2 アダプター: Codex（JSONL＋Hook 基準器）**: `rollout-*.jsonl` ＋ `hooks.json`（`Stop` / `SessionEnd`）を取り込み、JSONL 共通パーサー基盤を確立する。
- [ ] **第 3 アダプター: Hermes Agent（SQLite 系展開）**: `state.db`（WAL read-only）と `parent_session_id` 系譜を取り込む。
- [ ] **第 4 群アダプター: Antigravity / Command Code / Cursor**: JSONL 共通基盤へ順次接続し、全 6 ハーネスで共通台帳の参照と `artifact_distributions` の一括失効追跡を確認する。

---

## 最初の一件（P1-01）

**P1-01 — `pg-hardened` (`db`: PG 18.7) での Bitemporal + RLS 実 DB 検証**:
1. `pg-hardened` の `db` サービス（PG 18.7 + `pgvector` 0.8.7）に対し、管理者ロールで `btree_gist` を有効化する。
2. `app` ロール（`NOSUPERUSER`, `NOBYPASSRLS`）で `app` スキーマへコアスキーマを適用し、同一知識について 2026-01 時点の判断と 2026-03 の遡及訂正を保存する。
3. `known_at=2026-01` が旧版、`known_at=2026-04` が新版を返すこと、2 次元で重複する正本投影の挿入が `exclusion_violation` で拒否されること、および別プロジェクト行が RLS で遮断されることを検証し、実行 SQL・PG/拡張バージョン・ログを記録する。
