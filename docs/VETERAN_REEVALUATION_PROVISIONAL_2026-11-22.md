# Veteran / ナレッジウェアハウス再評価 — 暫定レビュー

> **ステータス更新（2026-11-22）**: ローカル現物監査（`~/veteran` および `pg-hardened/` の確認）を完了し、本レビューの要件候補（`VET-P01`〜`VET-P07`）と方針は **[REQUIREMENTS.md](./REQUIREMENTS.md)（v0.3）** および **[ADR 0001](./adr/0001-postgresql-source-of-truth.md)**・**[ADR 0003](./adr/0003-elixir-otp-python-free-local-first.md)** へ確定・統合されました。以下の本文は監査前の歴史的記録として原文のまま保持します。

- 作成日: 2026-11-22
- 当時状態: **未確定（ローカル現物監査未実施 → 2026-11-22 監査完了・[REQUIREMENTS.md](./REQUIREMENTS.md) へ昇格）**
- 対象: `~/veteran`（現行ソース未参照）
- 配置先の要求: `~/veteran/docs/`（**未配置**。この文書は代替ダウンロード用）
- 評価根拠: 過去に確認した Agent Knowledge Warehouse アーキテクチャ v0.1（2026-11-15）、DATA_MODEL v0.2、AGENT.md、ユーザー提供の直前再評価テキスト。現行 `~/veteran` と内容が一致する保証はない。

## 0. 調査の制約

今回の実行環境のホームは `/home/oai` であり、`/home/oai/veteran` は存在しなかった。Mac側の `/Users/.../veteran` へアクセスできていない。Workモードへの引き継ぎも受け付けられなかった。したがって、現在の実装済み機能、テスト成功数、Git状態、依存ライブラリ、最新ドキュメントの改訂状況は**未確認**である。

以下は現行仕様の確定評価ではなく、現物監査のチェック項目と設計仮説の整理である。レビュー完了扱いにしないこと。

## 1. 既存案から確認できる目的

元の構想は、作業エージェントの会話・判断・失敗・検証記録から Case を抽出し、Principle として一般化し、Verification / Constraint / Skill に変換する管理システムである。元記録の可逆的参照、文脈依存の適用判断、反例、時間履歴、未観測・未検証を区別する点が特徴である。

当初の主要コンポーネント案: Elixir/OTP、Phoenix、PostgreSQL、pgvector、TimescaleDB、DuckDB、Knowledge Lake、Decision Gateway、MCP/CLI/HTTP。これらは**採用済み実装ではなく、過去の設計上の候補**として扱う。

## 2. 既存OSSとの差異：検証すべき仮説

| 領域 | 既存製品・OSS（候補） | 重複領域 | Veteranに残し得る責務 | 判定 |
|---|---|---|---|---|
| 長期記憶 | Hindsight / Supermemory / Letta | 想起、記憶更新、文書検索 | 記憶を採用済み知識として誤用しない境界 | 実地比較待ち |
| 時間付き知識グラフ | Graphiti | 出典・関係・時間検索 | 原則の適用条件、証拠衝突、決定の根拠 | 実地比較待ち |
| 要求・設計整合性 | SARA | 型付き関係、トレーサビリティ | 知見を他プロジェクトへ昇格させるポリシー | 実地比較待ち |
| 実行トレース・評価 | Braintrust / Langfuse / Phoenix | 実験・トレース、評価 | 評価結果を知識ライフサイクルに結びつける判定 | 実地比較待ち |
| 技術文書取得 | Context7 | 最新ライブラリ文書の参照 | 出典版と当時の判断条件の再現 | 実地比較待ち |
| 実行状態・協働 | Temporal / LangGraph / Beads / A2A | チェックポイント、実行・委譲・タスク | 適用・承認・停止条件を外部ランナーへ投影 | 実地比較待ち |
| ポリシー・証跡 | OPA / in-toto / OpenTelemetry / OpenLineage | 政策評価、成果物・実行の来歴 | 自然言語原則から検証済み制約へのライフサイクル | 実地比較待ち |

既存機能の有無だけで「独自性」を主張しない。各製品の最新版・ライセンス・データ輸出・権限・分離範囲・運用負荷・MCP書込権限を公式資料とPoCで確認する。

参考リンク: [Hindsight](https://github.com/vectorize-io/hindsight), [SARA](https://github.com/cledouarec/sara), [Graphiti](https://github.com/getzep/graphiti), [Letta](https://github.com/letta-ai/letta), [Temporal](https://github.com/temporalio/temporal), [LangGraph](https://github.com/langchain-ai/langgraph), [Langfuse](https://github.com/langfuse/langfuse), [Phoenix](https://github.com/Arize-ai/phoenix), [Beads](https://github.com/steveyegge/beads), [OPA](https://www.openpolicyagent.org/), [in-toto](https://in-toto.io/)。※リンクは調査対象であり本日再検証した機能一覧ではない。

## 3. 改訂候補：中核的な不変条件

1. **証拠・解釈・判断の区分**: 観測原文を後知恵で上書きしない。見つかった証拠が真実であるとは限らない。
2. **適用範囲を伴う知識**: 原則は対象Context、前提、反例、未知条件と版を持つ。検索類似度だけで適用判断しない。
3. **二時点再現**: `valid_time` と `system_time` を分離し「その時点で何が知られていたか」を再現する。
4. **知識状態と認識状態の分離**: `observed/inferred/hypothesized` と `corroborated/disputed/unverified` と `draft/validated/promoted/...` を混同しない。
5. **強制は決定論的に行う**: モデル提案をそのまま承認・CI制約・Skillsへ昇格させない。
6. **プロジェクト分離と許可された横断利用**: 許可のないスコープ外検索・再ランキング・ログへの漏出を防ぐ。共有抽象化にも機密性評価を必要とする。
7. **出力の効果を測る**: 原則の抽出精度だけではなく、誤適用率、検証失敗、工数、トークン、再現性などを対照群比較で評価する。

## 4. 要件改訂の候補（未承認）

| ID | 要件 | 初期優先度 | 受け入れ条件例 |
|---|---|---|---|
| VET-P01 | 外部製品の出典ID・版・対象スコープを正規化して参照する | P0 | 再取込・重複受信・消失時の扱いが再現可能 |
| VET-P02 | 原則とContextの型付き条件比較を行う | P0 | 適用、不適用、不明、証拠衝突を識別 |
| VET-P03 | 判断に用いた根拠の時点を再現する | P0 | 後日訂正が当時の判断を改ざんしない |
| VET-P04 | 未承認知識の他プロジェクト適用を防ぐ | P0 | 不正スコープ・並列更新・再試行テストで拒否 |
| VET-P05 | Constraint/Skill/CIへの配布を追跡し取り消す | P1 | 取り消し時に配布対象と検証結果を特定可能 |
| VET-P06 | 既存OSSのみの構成との品質比較を行う | P1 | 対照条件・データセット・判定基準を固定 |
| VET-P07 | 外部製品の交換・縮退運転を可能にする | P2 | アダプター停止時の部分運転と監査を確認 |

上記IDはこの暫定文書固有の番号であり、`~/veteran` の既存要件ID体系を置換しない。

## 5. ローカル監査で必ず確認する項目

- `git status --short --branch`, `git log -n 10 --oneline`, プロジェクト名・ブランチ・未コミット差分。
- `README*`, `AGENT.md`, `AGENTS.md`, `docs/`, ADR、ロードマップ、変更履歴の現行版。
- 依存定義（`mix.exs`、`Cargo.toml`、`package.json`、`pyproject.toml` 等、存在するもののみ）。
- `database/migrations/`, スキーマ、RLS、トランザクション、参照整合性の実装。
- `lib/`, `src/`, `test/` 等における実際の機能（読込・検索・適用判断・昇格・検証・API）。
- 現行テスト・CIログ。未実行を成功扱いしない。
- `docs/` 内で既存の名称・要件番号・ADR運用との衝突がないか。
- 外部サービス通信・秘密情報・プロジェクト外データ収集の安全境界。
- 実装済み、仕様のみ、未着手、廃止済みを別々に一覧化。

## 6. 実験計画案

- A: Git/CIのみ。
- B: A + Hindsight。
- C: B + SARA / 評価ツール / 手動承認規則。
- D: C + Veteran独自の条件評価・状態遷移・制約配布制御。

複数の架空プロジェクトに対し、共有可変状態に関する成功例・反例・前提不足例を用意し、誤適用率、判断保留、欠陥再発、検証コスト、当時の判断再現率を測る。DがCに対して測定可能な改善を示さない場合、独自開発範囲を縮小する。

## 7. 次の成果物（ローカル監査後に確定）

1. 現行仕様とコードの証拠付き対応表（`path:line`、必要ならコミットSHA付き）。
2. 代替OSSに対する要件単位の Fit / Gap / Adopt / Integrate / Build / Defer 表。
3. 改訂仕様・設計差分・移行案・ADR候補。
4. PoCのテストと実測値に基づく継続／縮小／中止判定。

**現時点の結論**: Veteranの独自価値候補は「証拠付きの経験から、適用条件を持つ原則を作り、承認済みの検証可能な制約として再利用し、その後の効果・反例を追跡する」こと。ただし、現在の実装との整合性および既存OSSを超える有効性は未検証である。
