# Agent Knowledge Warehouse — アーキテクチャ案 v0.1

- **作成日**: 2026-11-15
- **状態**: 設計草案（実装・性能・モデル精度は未検証）
- **方式**: Local-first / Event-driven / Bitemporal / Case-Based Reasoning（CBR）
- **対象**: Skills の管理にとどまらない、エージェント経験の蓄積・抽象化・検証・再利用

## 1. 目的と設計思想

OpenCode、Hermes Agent、Codex等の作業エージェントが生む会話、判断、失敗、検証記録を**Knowledge Lake**に保持し、経験を**Knowledge Warehouse**で事例・原則・制約・Skills等へ構造化する。新しいタスクでは、現在の文脈に該当する知識のみを取得し、過去と現在の条件差を検討したうえで提供する。

中心となる問題意識は次のとおり。

1. **コンテキストの膨張**: 履歴やSkillsをすべてモデルに読ませる方式は、コストと判断品質の両面で不利になり得る。
2. **経験から原則への抽象化**: 反復する失敗・判断をCase → Principle → Verification / Constraint / Skillへ移す。
3. **文脈依存性**: 「あのプロジェクトでは正しかった設計」が現在も正しいとは限らない。判断に影響する条件を比較する。
4. **知識の可逆性**: 原則への一般化後も原始証拠・反例・改訂履歴を辿れるようにする。
5. **観測の偏り**: 成功したタスクや記録された失敗だけに依存せず、未実行・未検証・中断・観測欠落を可能な範囲で記録する。
6. **未知への推論**: 具体的な前例がなくても、原則・制約・因果仮説から適用候補を生成できるようにする。ただし推論結果と観測済みの事実を混同しない。

**基本原則**: 知識は保存するが、推論時には必要な部分だけ提示する。情報を保持することと、現在のコンテキストに読み込むことを分離する。

### 1.1 対象外（初期版）

- エージェントの基盤機能全体の置き換え
- 無監督での原則の本番昇格、Skillsの改変・破棄
- 判断モデル単体による正しさの証明
- 未観測の全事象の復元
- 初期段階での分散マイクロサービス化

## 2. 採用技術（案）

| 領域 | 技術 | 役割・採用理由 |
|---|---|---|
| 管理サービス | **Elixir / OTP** | 短命なジョブ、イベント駆動のワークフロー、障害隔離 |
| API / 管理UI | **Phoenix（JSON API）/ LiveView** | エージェント接続・台帳の可視化・承認UI |
| 正本DB | **PostgreSQL 18** | 知識ID、改訂、状態遷移、参照整合性、時間履歴 |
| 意味検索 | **pgvector** | 事例・原則・文脈の類似検索 |
| 時系列イベント | **TimescaleDB** | 実行・検証・コンテキスト操作のイベント保存と継続集計 |
| 横断分析 | **DuckDB** | ParquetやPostgreSQLスナップショットの分析、傾向・反例候補の発見 |
| Knowledge Lake | **ローカルファイル + Parquet** | 原始証拠、会話、ログ、実行トレース（内容ハッシュを付与） |
| 意味判断 | **Liquid AI d1（候補）** | 適用可否、情報不足、要再検証、枝刈り候補の分類 |
| 抽象化 | **交換可能な生成型LLM** | 複数事例の比較、原則候補、例外・反例仮説の生成 |
| Embedding | **BGE-M3（候補）** | 日本語・英語を含む知識の検索。モデルは交換可能にする |
| 連携 | **MCP + CLI + HTTP** | 作業エージェントへの機能提供 |
| 配置 | **Local-first / モジュラーモノリス** | 最初は単一ホストで動作・検証可能な構成 |

> PostgreSQL＋pgvector、TimescaleDB、DuckDBはアーキテクチャ上の責務を分けて設計する。**時系列分析と横断分析は必須機能**だが、個別拡張をいつ有効にするかは計測量・運用条件で調整する。v0.1では導入可能な構成として定義し、段階的に実装する。TimescaleDBはPostgreSQLの拡張であり別の正本DBではない。

## 3. 論理アーキテクチャ

```mermaid
flowchart TB
    WA[Working Agents<br/>OpenCode / Hermes / Codex / Others]
    API[MCP / CLI / HTTP API]
    KS[Knowledge Service<br/>Elixir / OTP]
    IC[Ingestion & Case Capture]
    CR[Case Retrieval & Context Resolver]
    SR[Skill Router & Context Manifest]
    KC[Knowledge Curator & Compaction]
    DG[Decision Gateway: d1 / LLM]
    V[Policy & Deterministic Validator]
    PG[(PostgreSQL 18<br/>Knowledge Registry + pgvector)]
    TS[(TimescaleDB<br/>Execution Events)]
    LAKE[(Knowledge Lake<br/>Immutable Artifacts / Parquet)]
    DUCK[(DuckDB<br/>Analytical Warehouse)]
    WA <--> API <--> KS
    KS --> IC
    KS --> CR
    KS --> SR
    KS --> KC
    CR <--> DG
    KC <--> DG
    KC --> V
    SR --> V
    IC --> PG
    IC --> TS
    IC --> LAKE
    CR --> PG
    CR --> LAKE
    SR --> PG
    KC --> DUCK
    DUCK --> LAKE
    DUCK --> PG
    V --> PG
```

### 3.1 責務分離

- **Working Agents**: 本来の開発・調査・検証を行う。管理用Skillsの中身や全履歴を常時保持しない。
- **Knowledge Service**: 状態管理とツール提供。管理機能は必要なイベントで起動する。
- **Knowledge Curator**: 事例の分類、原則の抽象化、昇格・降格案の作成。**作業用Skillsは保持しない**。
- **Decision Gateway**: d1等で構造化された適用可否・情報不足等の判断を返す。生成型LLMへのフォールバック経路を持つ。
- **Deterministic Validator**: 権限、参照整合性、バージョン、状態遷移、必要な承認、予算を強制する。
- **PostgreSQL**: 知識の正本。DuckDBの分析結果は検証・承認を経て書き戻す。
- **Lake**: 原始記録。Warehouseで一般化しても原則として原文を失わない（保持期限や秘匿情報処理は別途ポリシーで管理）。

## 4. ドメインモデル

### 4.1 主要概念

| 概念 | 定義 | 例 |
|---|---|---|
| **Observation** | 観測できた事実、または観測の欠落 | CI失敗、テスト未実施 |
| **Case** | 特定の文脈における問題・行動・結果・根拠 | 並列エージェントが同じ設定キーを変更して競合 |
| **Principle** | 事例を超えて適用できる可能性のある規則・知見 | 共有可変状態の書き込み所有権を分離する |
| **Constraint** | 機械的に強制可能な制約 | 書き込み対象が重なる作業の同時実行を禁止 |
| **Skill** | エージェントに供給する知識・手順のアーティファクト | 並列作業の分離手順 |
| **Evidence** | 観測・推論・採用判断を支える証拠 | ログ、PR、テスト結果、会話原文 |
| **Context Snapshot** | ある判断時点で参照可能だった条件の集合 | 対象環境、制約、未確認事項、データ出典 |
| **Decision** | 特定時点の特定文脈への適用判断 | applicable / insufficient_evidence |
| **Verification** | 判断や原則を試す手段とその結果 | テスト、Lint、レビュー、形式検証 |

### 4.2 概念ER図

```mermaid
erDiagram
    PROJECT ||--o{ TASK : contains
    TASK ||--o{ CONTEXT_SNAPSHOT : captures
    TASK ||--o{ CASE : produces
    TASK ||--o{ EXECUTION_EVENT : emits
    CASE ||--o{ CASE_FEATURE : characterized_by
    KNOWLEDGE_ITEM ||--o{ KNOWLEDGE_REVISION : versioned_as
    KNOWLEDGE_REVISION ||--o{ KNOWLEDGE_EDGE : source
    KNOWLEDGE_REVISION ||--o{ APPLICABILITY : constrained_by
    KNOWLEDGE_REVISION ||--o{ EMBEDDING : indexed_by
    CONTEXT_SNAPSHOT ||--o{ DECISION : considered_in
    KNOWLEDGE_REVISION ||--o{ DECISION : evaluated_in
    DECISION ||--o{ VERIFICATION : checked_by
    KNOWLEDGE_REVISION ||--o{ SKILL_BINDING : exposed_by
```

**補足**: Evidenceとの関連は複数種の主体にまたがるため、実装では共通参照IDか対象別リンク表で参照整合性を保証する。図は概念的な関係であり、すべての外部キーを列挙した物理ER図ではない。

### 4.3 中核テーブル（初期案）

| テーブル | 主な項目 |
|---|---|
| `projects` | `id`, `name`, `tech_stack`, `policy_scope` |
| `tasks` | `id`, `project_id`, `objective`, `status`, `created_at` |
| `task_opportunities` | `task_id`, `eligible`, `selected`, `attempted`, `completed`, `verified`, `outcome`, `missing_reason` |
| `context_snapshots` | `id`, `task_id`, `captured_at`, `facts`, `source_refs` |
| `observations` | `id`, `task_id`, `kind`, `outcome`, `observed_at`, `evidence_id` |
| `cases` | `id`, `task_id`, `problem`, `action`, `outcome`, `verification_status` |
| `feature_vocabulary` | `feature_key`, `value_type`, `unit`, `meaning`, `version` |
| `case_features` | `case_id`, `feature_key`, `value`, `provenance`, `confidence_note` |
| `knowledge_items` | `id`, `kind`, `owner_scope`, `created_at` |
| `knowledge_revisions` | `id`, `item_id`, `content`, `lifecycle`, `valid_range`, `system_range` |
| `knowledge_edges` | `source_revision_id`, `target_revision_id`, `relation`, `valid_range` |
| `applicability` | `revision_id`, `condition`, `polarity`, `source_ref` |
| `evidence` | `id`, `artifact_uri`, `sha256`, `recorded_at`, `source_type` |
| `evidence_links` | `subject_ref`, `evidence_id`, `relation` ※FK設計要確定 |
| `embeddings` | `subject_revision_id`, `model_id`, `vector`, `created_at` |
| `decisions` | `id`, `context_id`, `revision_id`, `result`, `model_id`, `evidence_refs` |
| `decision_features` | `decision_id`, `feature_key`, `effect`, `reason` |
| `verifications` | `id`, `decision_id`, `test_ref`, `result`, `executed_at` |
| `skill_bindings` | `skill_id`, `knowledge_revision_id`, `artifact_hash` |
| `knowledge_events` | `id`, `item_id`, `event_type`, `actor`, `occurred_at`, `recorded_at` |
| `compaction_runs` | `id`, `input_set_ref`, `model_version`, `result`, `evaluation_ref` |
| `compaction_lineage` | `run_id`, `source_ref`, `target_ref`, `relation` |

`Knowledge Item` は永続識別子、`Knowledge Revision` はその改訂版。改訂は上書きしない。`Embedding` はモデルバージョンと生成時点を伴う再生成可能な派生物とする。

## 5. 認識状態と運用状態は分離する

**導出方法（例）**: `observed` / `inferred` / `hypothesized`。**支持状況（例）**: `corroborated` / `disputed` / `unverified`。**運用ライフサイクル（例）**: `draft` / `candidate` / `validated` / `promoted` / `challenged` / `deprecated`。

これらは一列の成熟度ではない。推論された仮説が支持されても、観測した事実へ書き換わるわけではない。Promotedな原則も新しい反例によってDisputedになり得る。昇格・降格はイベントとして記録し、人間承認の要否をポリシーで定める。

## 6. 時間モデル：Bitemporal＋追記型イベント

- **Valid Time** (`valid_range`): 知識が対象領域に適用されるとみなす期間。
- **System / Transaction Time** (`system_range`): 台帳がその版を保持・認識していた期間。
- **Event Time** (`occurred_at`): 事象が実際に生じた時刻。
- **Record Time** (`recorded_at`): 観測・イベントが台帳へ登録された時刻。

例：過去に「DB接続障害」と判断したCaseについて、後日「接続プール枯渇」が真因と判明した場合、**当時の観測・判断は残し、新たな解釈と根拠を追記**する。

`knowledge_revisions` を検索用の版管理表、`knowledge_events` を監査用の追記履歴とする。更新時は同一PostgreSQLトランザクションで整合性を保つ。TimescaleDBのHypertableは高頻度イベント向けとし、複雑なFKや一意性を持つ中核知識表まで一律にHypertable化しない。

## 7. Context Snapshot と Feature Vocabulary

Context Snapshotは自然言語を自由に要約したものではなく、**確認済み・推定・不明を区別する型付き条件集合**とする。

```json
{
  "snapshot_id": "CTX-0001",
  "project_id": "project-a",
  "task_id": "task-104",
  "captured_at": "2026-11-15T12:00:00+09:00",
  "features": [
    {
      "key": "concurrency.agent_count",
      "value": 3,
      "source": "runtime",
      "epistemic": "observed"
    },
    {
      "key": "resource.shared_mutable_state",
      "value": true,
      "source": "repository_analysis",
      "epistemic": "inferred"
    },
    {
      "key": "resource.isolation_supported",
      "value": null,
      "source": null,
      "epistemic": "unknown"
    }
  ]
}
```

`feature_vocabulary` にはキー、意味、型、単位、適用スコープ、版を定義する。プロジェクト間で比較できる共通特徴を管理しつつ、未知の特徴の追加を許す。`decision_features` に、**どの条件の差が過去と現在の判断結果を変えたか**を保存する。

## 8. 検索・文脈比較・適用判断

```mermaid
flowchart TD
    A[Task Request] --> B[Context Extraction]
    B --> C[Access / Scope Policy]
    C --> D1[Structured & Full-text Search]
    C --> D2[Vector Search]
    D1 --> E[Candidate Fusion]
    D2 --> E
    E --> F[Evidence Reconstruction<br/>Rules / Counterexamples / Version History]
    F --> G[Context Comparison<br/>Matches / Differences / Unknowns]
    G --> H[d1 Decision Gateway]
    H --> I{Evidence sufficient?}
    I -- Yes --> J[Deterministic Validation]
    I -- No --> K[Additional Inspection / LLM Review]
    K --> G
    J --> L[Context Manifest]
    L --> M[Worker Agent]
```

### 8.1 フィルタの区別

- **検索前に必ず制約する条件**: テナント・アクセス権・明示的な非開示範囲。
- **候補順位の特徴として使う条件**: 技術スタック、作業段階、技術バージョン。
- **取得後の適用判定で扱う条件**: 原則の適用範囲、例外、因果的に重要な前提。
- **未知条件**: 原則として早期除外しない。`insufficient_evidence` による保留を許す。

ベクトル類似度は**発見**のための手掛かりにとどめ、**適用可能性**の証明として使わない。候補集合は構造化検索・全文検索・ベクトル検索を統合し、根拠・反例・改訂履歴を限定ホップで辿って再構成する。無制限のグラフ探索は避ける。

### 8.2 Decision Modelの責務

d1（または交換可能な分類器）への入力は、タスク文脈＋候補原則＋適用条件＋例外＋根拠。出力例：

```yaml
decision:
  question: "この原則を現在のタスクに適用できるか"
  choices:
    - applicable
    - not_applicable
    - insufficient_evidence
    - conflicting_evidence
```

分類確率は正しさの証明ではない。閾値・校正・棄権条件を評価データに基づいて決定する。d1で判断できない場合は追加観測や生成型LLMでの分析に進める。権限・状態遷移・必要承認の判定は決定論的なコード側で強制する。

### 8.3 Context Manifest（作業エージェントへ返す情報）

```json
{
  "task_id": "task-104",
  "context_snapshot_id": "CTX-0001",
  "knowledge": [
    {
      "revision_id": "P-014-R3",
      "applicability": "conditional",
      "unresolved": ["isolation_supported"],
      "evidence_ids": ["EV-18", "EV-29"]
    }
  ],
  "skills": [
    {
      "id": "parallel-resource-management",
      "version": "1.2.0",
      "load": "on_demand"
    }
  ],
  "context_budget_tokens": 6000
}
```

Manifestには固定の要求仕様を勝手に書き換えず、選択した知識・Skill・確定度・未解決条件・証拠参照を返す。実際にモデルのコンテキストから過去のSkill本文を取り除けるかはハーネス依存なので、必要ならセッション再生成・圧縮チェックポイントを利用する。

## 9. Knowledge Compaction

| 種類 | 入力 | 出力 |
|---|---|---|
| **Episodic Compaction** | 会話・作業履歴 | 文脈と根拠を持つCase |
| **Semantic Compaction** | 複数Caseと反例 | Principle、適用条件、例外 |
| **Procedural Compaction** | Principleと検証可能な条件 | Skill、テスト、Lint、型、CI、制約 |

- 元の証拠は追跡可能に保存し、普段の推論対象からのみ枝刈りする。
- `compaction_lineage` に原始記録 → Case → Principle → Skill / Verificationの派生関係を保持する。
- 同種の記録が多いからといって、稀な反例や境界事例を消さない。
- 昇格後にも反証可能性を保つ。新しいEvidenceで以前の原則を再評価できるようにする。
- 成功指標は単純なトークン削減率ではなく、**問題解決能力を維持・向上したうえでのコンテキストコスト**とする。

## 10. 観測欠落・生存者バイアス対策

記録された失敗だけを分析すると、未着手・未完了・未検証・誤成功判定が抜け落ちる。`task_opportunities` を用いて、できる限り**母集団候補と観測状態**を記録する。

| 項目 | 意味 |
|---|---|
| `eligible` | 実施可能だったか |
| `selected` | 実施対象に選ばれたか |
| `attempted` | 実際に試行したか |
| `completed` | 完了したか |
| `verified` | 結果の独立検証をしたか |
| `outcome` | `success` / `failure` / `unknown` |
| `missing_reason` | 実行・検証・記録が欠けた理由 |

**未観測は失敗でも成功でもない**。存在自体を把握できない機会は完全には復元できないため、収集範囲・欠測率・測定の限界も分析結果に残す。

## 11. MCP / API

初期提供ツール：

| 操作 | 責務 |
|---|---|
| `capture_case` | タスク・問題・対応・結果・証拠の登録 |
| `recall_cases` | 類似事例の検索と根拠参照 |
| `evaluate_principle` | 現在の文脈に対する適用判断 |
| `resolve_skills` | 必要なSkillsと読み込み範囲の決定 |
| `propose_compaction` | Case統合・Principle生成・Procedural化の提案 |
| `inspect_lineage` | 原始証拠、判断、改訂・昇降格の追跡 |

通信はMCPを主なエージェント接点とし、CLI／HTTPから同じアプリケーションサービスを呼び出す。初期版では書き込み権限、承認操作、監査ログを明示的に分離する。

## 12. 段階的な開発計画

### Phase 1 — Knowledge Ledger

- PostgreSQL＋pgvectorを導入し、TimescaleDBによる実行イベント保存の基礎を作る。
- Lakeに原文・ログを格納し、ハッシュと参照IDを台帳に記録する。
- `Case`、`Context Snapshot`、`Knowledge Revision`、`Evidence`、Bitemporal履歴を作る。
- **受け入れ条件**: 過去時点で既知だった根拠と、その時点の判断を再現できる。

### Phase 2 — Case-Based Retrieval

- 型付きFeature Vocabulary、ハイブリッド検索、条件比較、関係探索を実装する。
- d1連携、判断保留、Context Manifest生成を導入する。
- **受け入れ条件**: 表層的には似るが不適用な事例と、別技術でも適用できる原則を区別できる。

### Phase 3 — Knowledge Compaction

- DuckDBの分析処理、反例探索、Episodic / Semantic / Procedural Compactionを実装する。
- 昇格・降格ワークフロー、Lineage、検証・承認を導入する。
- **受け入れ条件**: ケース群を抽象化し、重要な例外を保持しつつコンテキスト量を減らせる。

### Phase 4 — Agent Integration

- MCP / CLI / HTTP、複数ハーネス連携、オンデマンドSkill供給を実装する。
- タスク段階に応じたコンテキスト更新と評価ログを収集する。
- **受け入れ条件**: 異なるエージェントが同じ台帳を参照し、必要な知識のみ利用できる。

## 13. 初期検証シナリオ

**テーマ: 並列作業における共有可変状態の分離**

- **Case A**: 複数エージェントによるGitファイル編集の競合。
- **Case B**: 複数プロセスによるDB設定更新の競合。
- **Case C**: 外部APIによる共有資源更新の競合。

実験手順：

1. AとBをLakeとWarehouseへ格納する。
2. 共通する判断条件を抽出し、「共有可変状態の所有権を明確化する」というPrinciple候補を作る。
3. Cに対して原則の適用可能性を判定する。
4. トランザクション有無、排他手段、補償処理といった差異を検出する。
5. 未確認の条件は保留し、追加検証を要求する。
6. 結果をCaseとして登録し、原則の適用範囲を再評価する。

比較条件：A＝ベクトル検索のみ、B＝ハイブリッド検索＋文脈復元、C＝B＋d1。検索Recall@K、誤適用率、保留判断の適切さ、トークン消費、再現性を測定する。評価正解はモデル自身の回答だけから生成しない。

## 14. 運用・安全・再現性

- **正本の一元化**: 知識の正式状態はPostgreSQL。DuckDBは分析用。書き戻しは承認された処理のみ。
- **不変参照**: Evidenceは内容ハッシュ・出典・時刻を持つ。削除・訂正は別の監査イベントとして扱う。
- **情報保護**: 会話ログやコードから秘密情報・個人情報を収集前に検出・最小化する。プロジェクト間のアクセス制御を強制する。
- **モデル履歴**: Decisionには入力Context Snapshot、候補知識版、モデル識別子、プロンプト／スキーマ版、結果を記録する。
- **再現性**: DuckDB側の分析結果には入力集合のスナップショットID、分析SQL／コード版、結果ハッシュを付与する。
- **Skillsの権限**: 管理エージェントは作業用Skillsを常駐保持しない。ユーザー指示や承認条件を勝手に書き換えない。
- **性能予算**: 候補数、グラフ探索ホップ、トークン予算、モデル呼び出し回数を制限する。

## 15. 未決事項（次に固める設計）

1. **事実と再解釈の分離**: Caseの観測、当時の原因推定、現在の再解釈をどの単位で永続化するか。
2. **Feature Vocabulary**: 技術横断の特徴量をどの程度標準化し、拡張性と互換性をどう維持するか。
3. **知識間の関係語彙**: `SUPPORTED_BY` / `CHALLENGED_BY` / `SUPERSEDES` / `APPLICABLE_WHEN` / `EXCEPT_WHEN` 等の形式化。
4. **Temporal整合性**: 有効期間の遡及訂正、枝分かれする改訂、同時更新の競合処理。
5. **d1の評価**: 小型生成モデル等との比較、信頼度校正、保留基準、情報不足の扱い。
6. **観測の分母**: タスク機会や未検証の記録をどこまで自動収集できるか。
7. **データ保護・保持期間**: 原始ログ保存と削除要求・秘匿性の両立。
8. **ハーネス差異**: Skillsの選択・読み込み・解除・コンテキスト再生成の対応状況。
9. **分析結果の適用**: Compactionの提案から検証・承認・反映までの厳密な状態機械。

## 16. 設計判断の要約

本基盤の本質は「大量の会話をベクトル検索する仕組み」でも「Skillsを自動的に追加する仕組み」でもない。**エージェントの経験を証拠付きの事例として蓄積し、文脈に応じて一般化・再解釈し、検証可能な原則や制約へ移し替える知識ライフサイクル基盤**である。

原始情報を失わずに知識を圧縮し、必要時に根拠へ遡れること。過去の判断を再使用する際に当時との違いを検討すること。さらに、観測できなかった事象と未確認の条件を無視しないこと。この三点を設計上の不変条件とする。
