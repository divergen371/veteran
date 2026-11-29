# データモデル — v0.3 設計草案（2026-11-22 改訂）

[REQUIREMENTS.md](./REQUIREMENTS.md)（v0.3）および [ADR 0001](./adr/0001-postgresql-source-of-truth.md)・[ADR 0003](./adr/0003-elixir-otp-python-free-local-first.md) に基づき、`ARCHITECTURE-v0.1.md` の概念 ER と v0.2 草案を**ローカル一次 Evidence 正規化・原則側の型付き適用条件・二時点評価の固定・個人横断スコープ・複数ハーネス配布/失効台帳・`pg-hardened` 適合**まで拡張した設計草案である。

> **現物との対応注記**: 同梱の [0001_core.sql](../database/migrations/0001_core.sql) は v0.2 時点の未実行草案であり、本書の v0.3 追加要素（`applicability_rules`、`context_comparisons`、`decision_features`、`artifact_distributions`、RLS、`pg-hardened` の `app` スキーマおよび管理者拡張分離）は次期マイグレーション（Elixir / Ecto 移行時）で反映する。

---

## 1. 境界と責務（`pg-hardened` × Elixir/OTP × 非定駐 DuckDB）

- **Knowledge Lake（ローカル一次記録）**: ハーネス固有のローカル DB／JSONL（第 1 対象: OpenCode `opencode.db`）、Git 差分、テスト出力等の不変参照と必要最小限のスナップショット。外部 SaaS への必須依存を持たない。内容の真偽は保証しない。
- **Registry（`pg-hardened` の `db` サービス: PostgreSQL 18.7 + `pgvector` 0.8.7）**: 知識 ID、権限・スコープ、事例、Feature、型付き適用条件、原則の版、Bitemporal 投影、Evidence 参照、判断、状態イベント、配布台帳、派生関係の唯一の正本。
  - アプリ接続は `pg-hardened` が作成する `app` ロール（`LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS`）および専用スキーマ `app` を使用する。
  - 拡張（`vector`, `btree_gist`, 必要時 `pgcrypto`）の作成・更新は管理者（`postgres`）側の責務として分離する。
- **Event Store（通常 PG 表 ＋ 隔離実験 `timeseries-lab`）**: 個人開発規模の通常実行イベントは正本 `db`（PG 18.7）の通常テーブルで管理する。TimescaleDB 2.32.0 を同梱する `pg-hardened` の `timeseries-lab`（PG 18.6, `network_mode: none`）は、PG 18.6 の既知脆弱性制約によりダミー／ローカル実験データ専用の隔離検証に限定する。
- **Analytics（DuckDB via Elixir Port）**: 常駐させず、バッチ分析・Knowledge Compaction 実行時のみ一貫した Snapshot に対して Port 起動する。結果は `proposed` / `candidate` 提案としてのみ Registry へ戻し、直接昇格させない。

---

## 2. イベントと知識の識別

- **Project**: 情報アクセスの境界。初期はプロジェクト間検索を禁止し、横断共有は明示的な共有スコープ＋本人承認を経たもののみ許可する。
- **Task**: 依頼時点の目的・制約（原文と `request_sha256`）と状態。
- **Task Opportunity**: 観測母集団の候補。`eligible → selected → attempted → completed → verified` は独立した事実で、単なる 1 個の状態ではない。
- **Evidence**: ローカル一次記録（および任意で外部製品参照）の正規化識別子・出典スコープ・版・ハッシュ・生存状態。
- **Observation**: 「何が観測されたか」。後日の因果解釈で上書きしない。
- **Case**: `situation`, `action_taken`, `reported_outcome`, `verification_status` と、別レコードの `case_interpretations` で構成する。
- **Knowledge Item**: 一つの原則／制約／知見／検証の永続 ID。`owner_project_id` と `sharing_scope`（`project_only` / `global_approved`）を持つ。
- **Knowledge Revision**: 特定版の本文・導出・支持状態・型付き適用条件（`applicability_rules`）。**版は不変**。
- **Knowledge Effective State（Bitemporal 投影）**: 版がどの `(valid_range, system_range)` に有効と認識されていたかを表す投影表。
- **Knowledge Event**: 昇格／降格／反証／訂正／共有承認／配布取消などの追記専用監査イベント。
- **Decision**: 対象 Context、候補 Revision、評価時点（`evaluated_valid_at`, `evaluated_known_at`, `effective_state_id`）、条件差分、ラベル、モデル版、入力ハッシュ、根拠、保留理由。
- **Artifact Distribution（v0.3 追加）**: 承認済み Revision をどのプロジェクト・どのハーネスのどのファイル／Skill／CI ルールへ配布したかと、その現在状態（`active` / `stale` / `revoked`）。
- **Compaction Run / Lineage**: 入力集合スナップショットハッシュ・変換アルゴリズム版・出力 Revision の追跡。

---

## 3. Evidence 正規化と「事実／再解釈」の分離（`REQ-01`, [ADR 0002](./adr/0002-immutable-evidence-mutable-interpretations.md)）

### 3.1 正規化 Evidence 属性（v0.3 拡張）

ローカル一次ソース（OpenCode `opencode.db`、Codex `rollout-*.jsonl`、Git 等）および任意外部ソースを統一的に扱うため、`evidence` は以下を保持する。

| 属性 | 意味 |
| :--- | :--- |
| `source_system` | 出典種別（`opencode_sqlite`, `codex_jsonl`, `hermes_sqlite`, `antigravity_jsonl`, `commandcode_jsonl`, `cursor_jsonl`, `git`, `local_file`, `external_ref` 等） |
| `source_scope` | 出典側のプロジェクト／ワークスペース／バンク識別子 |
| `source_object_id` | 出典側の永続オブジェクト ID（例: OpenCode の `ses_...` / `msg_...` / `prt_...`、Git コミット SHA） |
| `source_version` | 出典側の版・更新時刻・トランザクション識別子 |
| `artifact_uri` | ローカルまたは参照先 URI |
| `sha256` | 正規化スナップショットまたは実体バイト列の SHA-256（外部参照のみで本文未取得時は `content_hash_status` で区別） |
| `source_state` | `active` / `vanished` / `redacted`（再取込時に出典が消失・削除された場合の tombstone） |
| `occurred_at` / `collected_at` | 事象発生時刻と台帳収集時刻を分離 |

重複取込・再試行の冪等性は `ingest_receipts(project_id, connector_name, source_event_id)` に加え、ハーネス別増分カーソル（`ingest_checkpoints`）で管理する。

### 3.2 「事実」と「再解釈」の分離

例：当時は「DB 接続失敗」と観測し、原因を「ネットワーク障害」と推定。後日に「接続プール枯渇」と判明した場合。

```text
Evidence E1: 原始タイムアウトログ（OpenCode part / テスト出力）
    |
Observation O1: 接続失敗を観測 [記録時刻 T1]
    |
Case C1: 行動・結果 [T1]
    +-- Interpretation I1: ネットワーク原因 [推定 / T1 / 後に refuted]
    +-- Interpretation I2: 接続プール枯渇 [検証 / T2 / 根拠 E2]
```

`observations` の原文・日時は書き換えない。`case_interpretations` に `support_status`、`source_evidence_id`、`recorded_at`、`replaces_interpretation_id` を保持し、**後日確認された真因を当時から既知だったことにしない**。

---

## 4. Context Feature と原則側の型付き適用条件（`REQ-02`）

### 4.1 Context Snapshot 側（`feature_vocabulary` / `context_features`）

Feature Vocabulary の例：

| key | 型 | 単位／領域 | 意味 |
| :--- | :--- | :--- | :--- |
| `concurrency.agent_count` | integer | `>= 0` | 並列に作業するエージェント数 |
| `resource.shared_mutable_state` | boolean | `true / false / unknown` | 同一の可変資源が存在するか |
| `resource.isolation_supported` | boolean | `true / false / unknown` | 作業資源を分離できるか |
| `transaction.atomic_commit` | boolean | `true / false / unknown` | 操作に原子的コミットがあるか |
| `operation.side_effect_scope` | string enum | `local / external / mixed` | 変更の波及範囲 |

Feature は `(key, value, epistemic, provenance, vocabulary_version)` の組。`unknown` は `value_json IS NULL` と `epistemic = 'unknown'` の**両方**で表現し（DB CHECK 制約）、欠落と未観測を区別する。

### 4.2 原則側の型付き適用条件（v0.3 追加: `applicability_rules`）

v0.2 の `knowledge_revisions.applicability_json` および自然言語配列 `applicable_when` / `except_when` だけでは、[THEORY_AND_MATH.md](./THEORY_AND_MATH.md#L120-L133) の決定論的 3 値論理 $\operatorname{Permit}(p, x)$ を機械評価できない。v0.3 では `knowledge_revisions` に紐づく **`applicability_rules`** 表を追加する。

| 列 | 型・制約 | 意味 |
| :--- | :--- | :--- |
| `revision_id` | FK `knowledge_revisions(id)` | 対象の原則版（不変） |
| `feature_key`, `vocabulary_version` | FK `feature_vocabulary` | 参照する型付き特徴量 |
| `polarity` | `required` / `except` | 必要条件（$N_p$）か禁止・例外条件（$X_p$）か |
| `operator` | `eq`, `neq`, `in`, `gte`, `lte`, `exists` 等 | 決定論的比較演算子 |
| `expected_value_json` | `jsonb NOT NULL` | 期待値（Feature の `value_type` と整合検証） |
| `criticality` | `hard` / `advisory` | `unknown` 時に保留（`insufficient_evidence`）を強制するか |
| `source_evidence_id` | FK `evidence(id)`（任意） | この条件・例外が導かれた反例／根拠 |

### 4.3 文脈差分と比較記録（v0.3 追加: `context_comparisons`, `decision_features`）

[DECISION_PROTOCOL.md](./DECISION_PROTOCOL.md) の差分契約を永続化するため、以下を `decisions` に紐づける。

- `context_comparisons`: `decision_id`, `source_case_id`（任意）, `feature_key`, `vocabulary_version`, `comparison_result`（`same` / `different` / `unknown` / `not_comparable`）, `criticality`, `reason`, `source_evidence_id`
- `decision_features`: `decision_id`, `feature_key`, `effect`（`supports_apply` / `blocks_apply` / `forces_abstain` / `neutral`）, `reason`

---

## 5. Bitemporal と判断時点の再現（`REQ-03`）

`knowledge_revisions` 本体は不変とし、`knowledge_effective_states` が `valid_range tstzrange` と `system_range tstzrange` の直積に対して GiST 排他制約（`btree_gist` 必須）で「同一 `item_id`・同一 `(valid_time, system_time)` に最大 1 版」を DB レベルで強制する。

```sql
-- 指定した適用時刻・知識時刻に有効だった版
SELECT s.id AS effective_state_id, s.revision_id, s.lifecycle
FROM knowledge_effective_states AS s
WHERE s.item_id = :item_id
  AND s.valid_range @> :valid_at::timestamptz
  AND s.system_range @> :known_at::timestamptz;
```

**v0.3 追加（`decisions` の時点固定）**:
- `decisions` に `evaluated_valid_at timestamptz NOT NULL`、`evaluated_known_at timestamptz NOT NULL`、`effective_state_id uuid REFERENCES knowledge_effective_states(id)` を追加する。
- これにより、後日ある原則が遡及訂正されても「当時の判断がどの `valid_at` / `known_at` でどの投影版を見て下されたか」を完全再現できる。
- Case の特徴量解釈が後日訂正された場合は、`case_interpretations` および新しい `context_snapshot`（`replaces_snapshot_id` と新しい `known_at`）を追記し、過去の `context_snapshot` を上書きしない。

---

## 6. 関係グラフの語彙

`knowledge_edges` は**特定の Revision 間**の方向付きエッジ（外部キー制約あり）。

- `supports` / `challenges`: 支持・反証の関連。関係があるだけで証明とはしない。
- `generalizes`: より具体的な版から一般化された版へ。
- `supersedes`: 改訂／置換。互換性は別途評価する。
- `requires`: ある原則を適用するための前提知識上の依存。
- `conflicts_with`: 同時採用すると両立しない可能性。確定したら検証ルールも保存。

型が異なる関連は多態参照に頼らず明示的なリンク表（`case_evidence`, `revision_evidence`, `decision_evidence` 等）で FK 整合性を保証する。

---

## 7. 認識状態・運用状態・共有スコープの分離（`REQ-04`）

- **Derivation**: `observed / inferred / hypothesized / imported`
- **Support**: `unverified / corroborated / disputed / refuted`
- **Lifecycle**: `draft / candidate / validated / promoted / challenged / deprecated`
- **Sharing Scope（v0.3 追加）**:
  - `project_only`（既定）: `owner_project_id` 内でのみ検索・適用可能。
  - `global_approved`: プロジェクト固有情報・機密情報の除去チェックと本人承認イベント（`knowledge_events`）を経た場合のみ、他プロジェクトからの検索・適用候補に含める。
  - 特定プロジェクト間のみ共有したい場合は `knowledge_project_grants(item_id, target_project_id, approved_event_id)` を用いる。

**RLS と `pg-hardened` 権限設計**:
- `pg-hardened` の `app` ロールは `NOBYPASSRLS` で作成されるため、`projects` に紐づく主要テーブルへ `ENABLE ROW LEVEL SECURITY` および `FORCE ROW LEVEL SECURITY` を適用し、セッション変数（例: `app.current_project_id`）に基づく検索前フィルタを DB 層でも強制する。

---

## 8. 配布・失効台帳（v0.3 追加: `REQ-05`）

承認済み知識を複数ハーネス（OpenCode, Codex, Hermes Agent, Antigravity, Command Code, Cursor）へ投影・追跡・取消するため、既存の `skill_catalog` / `skill_bindings` に加えて **`artifact_distributions`** を定義する。

| 列 | 型・制約 | 意味 |
| :--- | :--- | :--- |
| `id` | `uuid PRIMARY KEY` | 配布レコード ID |
| `revision_id` | FK `knowledge_revisions(id)` | 配布元の知識版 |
| `skill_id` | FK `skill_catalog(id)`（任意） | Skill 経由の配布時に関連付け |
| `target_project_id` | FK `projects(id)`（任意・グローバル時は NULL） | 配布対象プロジェクト |
| `harness` | `opencode` / `codex` / `hermes` / `antigravity` / `commandcode` / `cursor` / `ci` | 配布先ハーネスまたは CI |
| `artifact_kind` | `skill` / `constraint` / `rule_doc` / `ci_check` / `hook` | 配布物の種別 |
| `target_path` | `text NOT NULL` | 配布先の相対パスまたは論理識別子（例: `.agents/skills/foo/SKILL.md`） |
| `artifact_sha256` | `text`（64桁 hex） | 配布時点で書き出した内容のハッシュ（改ざん・版ズレ検知用） |
| `distribution_status` | `active` / `stale` / `revoked` | 配布状態 |
| `distributed_at` / `revoked_at` | `timestamptz` | 配布時刻・失効時刻 |
| `revocation_event_id` | FK `knowledge_events(id)`（任意） | 反証・降格による失効の根拠イベント |

Revision が `challenged` または `deprecated` へ遷移した際、紐づく `distribution_status = 'active'` の全レコードをトランザクション内で `stale` へマークし、影響する全ハーネス・全リポジトリの要見直し一覧を即時抽出できる。

---

## 9. Embedding と検索

BGE-M3（1024 次元）を初期候補とし、`knowledge_embeddings_1024`（`vector(1024)`）に格納する。Embedding の生成は Python を用いず、Elixir Port 経由のローカル Rust（`fastembed-rs` / `ort` 等）または `llama.cpp` ワーカーで行う。異なる次元のモデルへ切り替える際は新しいテーブル／インデックスを並行構築して検証後に切り替える。

候補検索は各ブランチ（FTS・`pgvector`・構造）の入力段階でプロジェクト境界・RLS を強制し、RRF で順位統合したうえで、型付き条件比較（`applicability_rules`）と 1〜2 ホップの証拠・反例復元を行う。

---

## 10. 現行 DDL（`0001_core.sql`）と `pg-hardened` の整合ギャップ（実 DB 適用前の必須修正）

2026-11-22 のローカル監査で確認した、同梱 [0001_core.sql](../database/migrations/0001_core.sql) と [pg-hardened/init/10-init.sh](../pg-hardened/init/10-init.sh) の具体的なギャップは以下のとおり。P1-01 の実 DB 検証前に解消する必要がある。

1. **`btree_gist` 拡張の管理者有効化**: `pg-hardened/init/10-init.sh` は `vector` のみ作成しているが、`knowledge_effective_states` の GiST 排他制約には `btree_gist` が必須。`app` ロールは `NOSUPERUSER` のため、管理者（`postgres`）側で `CREATE EXTENSION IF NOT EXISTS btree_gist;`（および必要に応じ `pgcrypto`）を実行する手順または `10-init.sh` 拡張が必要。
2. **`app` スキーマ配置と `search_path`**: `pg-hardened` は `app` ロールに専用スキーマ `app` を割り当てている。マイグレーションは `app` スキーマ（または Ecto の明示 prefix）へ配置し、`vector` / `btree_gist` 拡張が存在する `public` を `search_path` に含める設計を確認する。
3. **v0.3 追加テーブル・列の未反映**: `0001_core.sql` には v0.3 で追加した `evidence` 正規化列、`applicability_rules`、`context_comparisons`、`decision_features`、`decisions` の評価時点列、`sharing_scope`、RLS ポリシー、`artifact_distributions` が未反映である。
