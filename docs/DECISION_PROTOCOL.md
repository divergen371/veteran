# Decision / Retrieval / Context Protocol — v0.3（2026-11-22 改訂）

[REQUIREMENTS.md](./REQUIREMENTS.md)（`REQ-02`, `REQ-03`, `REQ-04`, `REQ-05`, `REQ-08`）および [ADR 0003](./adr/0003-elixir-otp-python-free-local-first.md) に合わせ、**決定論的 3 値論理ゲートを先行させて推論コストと誤適用を同時に抑える多段プロトコル**と、**縮退運転契約**を定義する。

---

## 1. 機能境界（Elixir/OTP コア ＋ Port 分離ワーカー）

- **Context Extractor**: 作業要求と観測可能な環境（リポジトリ状態、設定、OpenCode 等の直近実行観測）から型付き Feature を収集。未観測を勝手に真偽にしない。
- **Scope & RLS Gate**: 検索実行前にプロジェクト権限と `sharing_scope`（`project_only` / `global_approved`）を強制（PostgreSQL `app` ロールの `NOBYPASSRLS` + RLS）。
- **Retriever**: 権限内の候補 Case／Principle を FTS + `pgvector` + 構造特徴のハイブリッド検索（RRF）で発見。検索スコアを適用判断と混同しない。
- **Context Reconstructor**: 候補 Revision の型付き適用条件（`applicability_rules`）、元 Case、支持・反証、Bitemporal 可視性（`valid_at`, `known_at`）を 1〜2 ホップで取得。
- **Deterministic Condition Evaluator（第 1 判定段・トークン消費ゼロ）**: `applicability_rules` と `context_features` を 3 値論理（$\{T, F, U\}$）で機械評価し、明白な不適用（`deny`）と必須未知（`review`）をモデル呼び出し前に分離する。
- **Decision Gateway（第 2 判定段・選択的実行）**: 第 1 段を通過した少数候補のみ、Elixir Port 経由のローカル小型モデル（Rust / `llama.cpp`）・Liquid AI d1・または交換可能な生成 LLM アダプターへ決まったラベル集合で問い合わせる。
- **Policy Validator**: 権限、版、依存関係（`requires` / `conflicts_with`）、検証・承認状態、配布状態（`artifact_distributions`）、コンテキスト予算を最終的に強制。
- **Manifest Builder**: 作業エージェントへ必要情報・未解決条件・出典参照・配布 Skill 参照のみ返す。

---

## 2. 返却ラベル

| result | 意味 | 動作 |
| :--- | :--- | :--- |
| `applicable` | 必要条件と適用範囲に根拠があり、禁止条件・矛盾がない | `Policy Validator` へ。承認・配布状態・予算を確認してから Manifest へ含める |
| `not_applicable` | 禁止条件の成立または必要条件の不成立を確認 | 適用しない。決定理由（該当 `feature_key` 等）を保存 |
| `insufficient_evidence` | 決定に不可欠な条件が `unknown`／未観測、または推論ワーカー縮退により判断不能 | 保留し、追加観測項目または人間確認を要求 |
| `conflicting_evidence` | 相反する根拠・反例・改訂（`conflicts_with` / `disputed`）が存在 | 自動適用を停止し、原則と証拠をレビュー対象へ送る |
| `out_of_scope` | 権限・プロジェクト境界外（未承認の他プロジェクト知識等） | 結果詳細を返却・ログ出力しない |

モデルの `applicable` 出力だけで Skills や制約を自動実行・自動昇格しない。

---

## 3. 多段評価フロー（低トークン・高厳密性）

```mermaid
flowchart TD
    REQ["User / Worker Task"] --> CTX["Typed Context Snapshot (valid_at, known_at)"]
    CTX --> AUTH["Scope & PostgreSQL RLS Gate (Pre-retrieval)"]
    AUTH --> RET["Hybrid Search: FTS + pgvector + Structured (RRF)"]
    RET --> DOS["Evidence Reconstruction (applicability_rules, counterexamples, 1-2 hops)"]
    DOS --> DET["Stage 1: Deterministic 3-Value Logic Gate (Permit(p,x), zero tokens)"]
    DET -->|deny| LOGD["Record not_applicable + decision_features"]
    DET -->|hard unknown| OBS["Return insufficient_evidence (request observation)"]
    DET -->|eligible / soft review| GATE["Stage 2: Semantic Decision Gateway (Port local model / d1 / LLM)"]
    GATE -->|worker unavailable| DEG["Degraded Mode: hold as insufficient_evidence / deterministic summary"]
    GATE --> CHECK{"Evidence + Policy + Distribution Gates"}
    CHECK -->|Eligible| MAN["Context Manifest"]
    CHECK -->|Unknown| OBS
    CHECK -->|Conflict| REV["Human / Curator Review"]
    CHECK -->|Deny| LOGD
    OBS --> CTX
    REV --> LOGD
```

---

## 4. 文脈差分と判断時点の固定（`REQ-02`, `REQ-03`）

- **`context_comparisons`**: `decision_id`, `source_case_id`, `feature_key`, `vocabulary_version`, `comparison_result`（`same`, `different`, `unknown`, `not_comparable`）, `criticality`, `reason`, `source_evidence_id`。
- **`decision_features`**: `decision_id`, `feature_key`, `effect`, `reason`。
- **判断時点の固定**: すべての `decisions` レコードは `evaluated_valid_at`、`evaluated_known_at`、`effective_state_id`（参照した Bitemporal 投影 ID）、および正規化入力の `input_sha256` を必須保持する。後日、同じ `item_id` に遡及訂正や反証が入っても、過去の判断記録を書き換えない。

---

## 5. Decision Gateway の契約と縮退運転（`REQ-08`）

アプリ内論理リクエスト（外部モデル／ローカルワーカー固有の API 形状はアダプター内に封じ込める）：

```json
{
  "decision_schema_version": "0.3",
  "context_snapshot_id": "CTX-1",
  "candidate_revision_id": "REV-1",
  "effective_state_id": "EFF-1",
  "evaluated_valid_at": "2026-11-22T14:00:00+09:00",
  "evaluated_known_at": "2026-11-22T14:00:00+09:00",
  "deterministic_gate_result": "eligible",
  "question": "Is this principle applicable in the current verified context?",
  "labels": ["applicable", "not_applicable", "insufficient_evidence", "conflicting_evidence"],
  "dossier_hash": "sha256-of-canonical-input",
  "model_id": "adapter-and-model-version"
}
```

- **棄権を通常経路に置く**: `p=0.95` のような未校正スコアをそのまま 95% の真実性として扱わない。
- **縮退運転契約（`REQ-08`）**:
  - Embedding ワーカー（Port）が停止・タイムアウトした場合は、`pgvector` ブランチをスキップし、FTS＋構造化検索＋決定論ゲートで継続（欠落ブランチを監査ログへ記録）。
  - Decision Gateway の推論バックエンドが利用不能な場合は、決定論ゲートで `deny` を除外した残余候補を自動適用せず `insufficient_evidence`（人間／呼び出し元エージェント確認用の根拠束付き）として安全側へ倒す。

---

## 6. コンテキスト予算

- **固定**: ユーザー要求の原文ハッシュ、必須制約、権限スコープ、重要な未知条件・反例、および配布状態が `stale` になった警告。
- **可変**: 関連知識の要旨、Case の要点、Skill の参照（メタデータのみ）。
- **オンデマンド**: Skills 本文、長い証拠、過去ログ原文。
- 予算超過時は重要な反例や必須制約を切り詰めず、低優先度候補を除外するか処理を保留する。

---

## 7. 判断・知識変更・配布失効の分離

- 適用判定が成功したことは原則の昇格を意味しない。Knowledge Curator（DuckDB 分析＋提案生成）が `candidate` を提出し、独立した Verification と本人承認が `validated` / `promoted` への状態遷移を確定する。
- `promoted` な Revision に反証が入り `challenged` / `deprecated` へ遷移した場合、同一トランザクションで `artifact_distributions` の該当配布物を `stale` 化し、各ハーネス（OpenCode を筆頭に全対象ハーネス）への取り消し・更新タスクを発行する。

---

## 8. 最小 API（Elixir MCP / CLI 共通サービス契約）

| 操作 | 責務 |
| :--- | :--- |
| `ingest_harness` | 許可済みプロジェクトのハーネス記録（第 1 実装: OpenCode `opencode.db`）を増分取込し Evidence / Observation / Task Opportunity を登録 |
| `capture_case` | 既存 Task に紐付けて観測・行動・結果・根拠を登録 |
| `recall_cases` | Project Scope（RLS）と Context Snapshot からハイブリッド検索＋根拠付き候補を返す |
| `evaluate_principle` | 多段ゲート（決定論 3 値論理 → 選択的意味判定）で Revision と Context Snapshot の適用判定を記録 |
| `resolve_skills` | 権限内で承認・配布有効な Skill の ID・版・ハッシュ・ロード方針を返す |
| `sync_distributions` | 承認済み Constraint / Skill のハーネス配布と、`stale` / `revoked` 配布物の差分検知・取消を行う |
| `propose_compaction` | Port 分離 DuckDB のスナップショット分析に基づき `Case → Principle → Constraint/Skill` 候補を生成 |
| `inspect_lineage` | 関係グラフ、Bitemporal 履歴、および配布先を一貫追跡する |
