# 要件定義 — Veteran (Agent Knowledge Warehouse) v0.3

- **版:** 0.3-design（2026-11-22 改訂）
- **状態:** 要件合意済み（設計フェーズ。アプリ本体および実 DB 適用は未実装）
- **位置づけ:** [VETERAN_REEVALUATION_PROVISIONAL_2026-11-22.md](./VETERAN_REEVALUATION_PROVISIONAL_2026-11-22.md) をローカル現物監査（`~/veteran` および `pg-hardened/` 確認）の結果で確定・発展させた現行の正本要件。

---

## 1. 目的と設計前提（個人開発での長期 TCO × 既存ツール超え）

Veteran の目的は、個人開発者が複数のコーディングエージェント（OpenCode, Codex, Hermes Agent, Antigravity, Command Code, Cursor）を長期にわたって運用するなかで生まれる**観測・失敗・判断・反例**を自己所有のローカル基盤へ蓄積し、**文脈差と根拠に基づく適用判断**および**複数ハーネスへの検証済み制約・Skills 配布と失効管理**を一貫した閉ループとして提供することである。

設計上の二大原則は次のとおり。

1. **既存ツールを超える独自価値を妥協しない**
   - 単なるローカルメモ帳や手動ルール表に矮小化しない。`pgvector`＋全文検索＋構造化特徴のハイブリッド検索（異種ドメイン転用）、Bitemporal 二時点再現、型付き3値論理と意味的判定の二段構成、DuckDB による横断分析・Knowledge Compaction、および複数ハーネスへの配布・失効閉ループを中核機能として維持する。
2. **個人開発で長期的に破綻しない費用対効果（TCO）を構造で実現する**
   - 外部 SaaS（Braintrust Cloud / Hindsight Cloud 等）への必須依存・月額固定費・保持期間制限を排し、完全 Local-first で完結する。
   - 毎ターン全会話へ無差別に LLM を回さず、**選択的イベント駆動インジェスト＋決定論ゲート先行＋バッチ Compaction** によりトークン消費を抑える。
   - 企業向けの過剰な運用機構（マルチテナント組織管理、複雑な RBAC、多段階承認 UI、分散マイクロサービス）を省き、常駐プロセスを単一 PostgreSQL と Elixir/OTP サービスへ集約する。

---

## 2. 確定した技術制約（非機能要件）

詳細は [ADR 0001](./adr/0001-postgresql-source-of-truth.md) および [ADR 0003](./adr/0003-elixir-otp-python-free-local-first.md) を正本とする。

| 領域 | 確定方針 | 根拠・制約 |
| :--- | :--- | :--- |
| **コアランタイム** | **Elixir / OTP**（必須） | 状態遷移、イベント駆動パイプライン、障害隔離、MCP/CLI サーバーの中核。 |
| **Python 非依存** | **Python を使わない**（必須） | コア・ワーカー・検証スクリプト・テストのいずれも Python に依存しない構成へ統一する（※既存スターターの `tools/validate_project.py` / `tests/test_contracts.py` は Elixir プロジェクト立ち上げ後に `ExUnit` 等へ置換する）。 |
| **外部計算の分離** | **Elixir Port（優先）** / 必要時 Rustler | DuckDB（`duckdb` バイナリまたは薄いワーカー）およびローカル Embedding／小型推論（薄い **Rust** バイナリまたは **`llama.cpp`**）は BEAM 外プロセスへ分離し、未使用時のメモリ解放と VM クラッシュ隔離を確保する。 |
| **正本 DB** | **`pg-hardened` の `db` サービス**<br>（PostgreSQL 18.7 + `pgvector` 0.8.7） | `pg-hardened/compose.yaml` のハードニング構成（UID 70:70、`read_only: true`、`cap_drop: [ALL]`、`no-new-privileges`、ループバック限定、`app` ロール `NOSUPERUSER` / `NOBYPASSRLS`）を基準とする。Bitemporal 制約に必要な `btree_gist` は管理者ロール側で有効化する。 |
| **時系列実験 DB** | **`pg-hardened` の `timeseries-lab`**<br>（PostgreSQL 18.6 + `pgvector` 0.8.7 + TimescaleDB 2.32.0） | TimescaleDB 2.32.0 の上限が PG 18.6 であり 18.7 の修正済み脆弱性が残るため、`network_mode: none` のローカル隔離実験専用とし、本番データ・機密データは投入しない。メイン正本 DB に同居させない。 |
| **第 1 取込・配布対象** | **OpenCode**（`opencode.db`） | `Veteran.Ingestion.Adapter` Behaviour の第 1 実装として OpenCode を固めた後、Codex / Hermes Agent / Antigravity / Command Code / Cursor へ展開する。 |

---

## 3. 中核の不変条件（非交渉）

1. **証拠・解釈・判断の分離**: 観測原文は不変とし、後日の再解釈・反証は別レコードとして追記する（[ADR 0002](./adr/0002-immutable-evidence-mutable-interpretations.md)）。
2. **類似度と適用可能性の分離**: ベクトル・全文類似度は候補発見の手段にとどめ、適用判断は型付き条件比較（3値論理）＋反例確認＋根拠付き判定で行う。
3. **不明の明示的保持**: 未観測・未確認・未検証・矛盾を成功／失敗へ変換しない。必須条件が `unknown` なら保留（`insufficient_evidence`）を返す。
4. **二時点再現（Bitemporal）**: `valid_time` と `system_time`（および `occurred_at` / `recorded_at`）を分離し、「当時何が既知だったか」と「現在の再解釈」を独立に再現する。
5. **認識状態と運用状態の分離**: `derivation`（導出方法）、`support_status`（証拠による支持状況）、`lifecycle`（運用状態）を混ぜない。
6. **決定論的強制と人間承認**: モデル出力は `proposed` / `candidate` のみ生成可能とし、昇格・降格・横断共有・Skill/制約の反映は決定論的バリデータと本人承認を必須とする。
7. **プロジェクト境界の検索前強制**: 許可のない他プロジェクトの記録を、ベクトル検索・全文検索・再ランキング・モデル入力・ログへ露出させない。

---

## 4. 機能要件一覧（`REQ-01`〜`REQ-08`）

暫定レビューの `VET-P01`〜`VET-P07` を、ローカル現物監査と上記前提に基づき `REQ-01`〜`REQ-08` として再定義する。

| ID | 旧暫定ID | 優先度 | 要件 | 受け入れ条件（検証可能な基準） |
| :--- | :--- | :--- | :--- | :--- |
| **REQ-01** | VET-P01 改 | **P0** | **ローカル一次ソース優先の正規化 Evidence 取込**。<br>ハーネス共通の `Veteran.Ingestion.Adapter` を定義し、第 1 実装として OpenCode（`opencode.db`）からプロジェクト・セッション・ツール実行・エラー・結果を読み取り専用で増分取込する。外部ツール参照は任意アダプターとする。 | 1. 同一セッションの再取込・重複受信でレコードが重複しない（`ingest_receipts`）。<br>2. 外部ソース側の削除・変更時に参照切れ（`vanished` 等）を検知し、既存派生知識へ警告できる。<br>3. 未許可プロジェクトの履歴は自動収集されない。 |
| **REQ-02** | VET-P02 強化 | **P0** | **多段ハイブリッド検索 × 型付き 3 値論理比較 × 意味判定**。<br>`pgvector`＋FTS＋構造特徴で異種ドメイン候補を抽出し、原則側の型付き適用条件（`feature_vocabulary` 連動）と現在 Context を決定論的に 3 値評価したうえで、絞られた候補のみ意味判定ゲートへ渡す。 | 1. 必須条件が `false` または禁止条件が `true` の候補はモデル呼び出し前に `not_applicable` へ分類される。<br>2. 必須条件が `unknown` の候補は `insufficient_evidence` で保留される。<br>3. `evaluation_cases.jsonl` の全5クラス（`applicable`, `not_applicable`, `insufficient_evidence`, `conflicting_evidence`, `out_of_scope`）を識別できる。 |
| **REQ-03** | VET-P03 | **P0** | **PostgreSQL Bitemporal 正本による二時点再現**。<br>`pg-hardened` (`db`: PG 18.7) 上で `knowledge_effective_states` の GiST 排他制約と `decisions` の評価時点固定を実現する。 | 1. 同一 `item_id` に対し `(valid_range, system_range)` が重複する正本投影の INSERT を DB が `exclusion_violation` で拒否する。<br>2. 後日の遡及訂正後も、`known_at` 過去時点の照会は旧版、現在時点は新版を返し、過去の `decisions` が改ざんされない。 |
| **REQ-04** | VET-P04 改 | **P0** | **プロジェクト境界と個人横断共有の統制**。<br>知識の可視範囲を `project_only` と `global_approved`（機密除去・本人承認済み）で厳格分離し、PostgreSQL の RLS（`app` ロールは `NOBYPASSRLS`）および検索前フィルタで強制する。 | 1. 未承認・`project_only` の知識が別プロジェクトの検索・再ランキング・Decision 入力・ログに現れない。<br>2. 並列更新・再試行時にも未承認昇格やスコープ越境が拒否される。 |
| **REQ-05** | VET-P05 格上げ | **P0/P1** | **複数ハーネスへの Constraint / Skill / ルール配布と失効追跡**。<br>承認済み Revision を各ハーネス（第 1 対象: OpenCode、以降 Codex / Hermes / Antigravity / Command Code / Cursor）の `.agents/skills/`・ルール文書・CI チェックへ投影し、配布先とハッシュを台帳管理する。 | 1. Revision が `challenged` / `deprecated` になった際、影響を受ける全リポジトリ・全ハーネスの配布物一覧を即時特定できる。<br>2. 配布物の改ざん・版ズレを `artifact_sha256` で検知できる。<br>3. 取り消し・ロールバック操作が監査イベントとして記録される。 |
| **REQ-06** | （新規明示） | **P1** | **Port 分離 DuckDB による横断分析・Knowledge Compaction・生存者バイアス可視化**。<br>一貫した Snapshot に対し非定駐 DuckDB で事例クラスタ・反例候補・`task_opportunities` の離脱率を分析し、`Case → Principle → Constraint/Skill` 候補を生成する。 | 1. 分析結果に `input_snapshot_sha256` と分析クエリ版が記録され再現可能である。<br>2. Compaction 後に境界・反例テストの合格率が規定閾値を下回れば昇格を停止する。<br>3. 原始 Evidence を削除せずに Active Context トークン量を削減できる。 |
| **REQ-07** | VET-P06 改 | **P1** | **精度 × 長期 TCO による対照評価**。<br>単純なベースライン（Git/CI のみ、既存記憶ツール併用等）に対し、誤適用率・異種ドメイン転用率・判断保留率に加え、月額固定費・推論トークン消費・保守負荷を含めて定量比較する。 | 1. 同一評価セット・同一採点規則で比較条件ごとの指標とコストを記録する。<br>2. Veteran 固有層がベースラインに対して測定可能な改善（または同等以上の精度かつ圧倒的低 TCO）を示すことを確認する。 |
| **REQ-08** | VET-P07 | **P2** | **モデル・Embedding・ハーネスの交換可能性と縮退運転**。<br>Embedding ワーカー・意味判定モデル・特定ハーネスアダプターが停止または差し替えられても、正本資産を失わず縮退運転できる。 | 1. 推論ワーカー停止時も、PostgreSQL 正本＋決定論ゲート＋FTS＋`insufficient_evidence` 保留モードで安全側動作し、監査ログが残る。<br>2. Embedding モデル交代時に別テーブル／別インデックスで並行検証してから切替できる。 |

---

## 5. ローカル現物監査スナップショット（2026-11-22 時点の事実）

本要件定義の作成時にリポジトリルートで直接確認した状態は以下のとおり。

- **実装済み（静的契約のみ）**: `schemas/*.json`（3種）、`fixtures/*`（4種、`evaluation_cases.jsonl` 10件）、`.agents/skills/*/SKILL.md`（7種）、`tools/validate_project.py`、`tests/test_contracts.py`（※実テスト実行は未確認）。
- **インフラ基盤（新規配置・実稼働確認前）**: `pg-hardened/`（PG 18.7 + `pgvector` 0.8.7 のハードニング構成、および PG 18.6 + TimescaleDB 2.32.0 の `timeseries-lab`、自動検証スクリプト `scripts/test.sh`、GitHub Actions 定義）。
- **SQL 草案のみ（実 DB 未適用）**: `database/migrations/0001_core.sql`、`0002_timescale_events_optional.sql`、`database/tests/001_bitemporal_as_of.sql`。
  - **確認された整合ギャップ**: `pg-hardened/init/10-init.sh` は `vector` 拡張と `app` ロール（`NOSUPERUSER`）・`app` スキーマのみを作成する。一方、`0001_core.sql` は `pgcrypto`・`btree_gist`・`vector` の `CREATE EXTENSION` を含み、スキーマ未指定（`public` 前提）である。実 DB 適用前に管理者初期化（`btree_gist` 追加）と `app` スキーマ配置を整合させる必要がある。
- **未着手**: Elixir/OTP プロジェクト（`mix.exs`・`lib/`・`test/`）、OpenCode アダプター、型付き適用条件評価エンジン、RLS、配布台帳、DuckDB / Embedding Port ワーカー、MCP サーバー、`.git` 初期化。
- **重複ファイル**: ルート直下の `agent-knowledge-warehouse-architecture-v0.1.md` と `docs/ARCHITECTURE-v0.1.md` が重複配置されている（整理は別途判断）。
