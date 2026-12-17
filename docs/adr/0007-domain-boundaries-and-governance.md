# ADR-0007 Veteran の正本・改善の責務境界を再構成する

- 状態: Proposed（設計案・採否未決定）
- 日付: 2026-12-17
- 承認者: リポジトリオーナー
- 関連: REQ-01〜08、ADR-0001〜0006、0008
- 調査基点: Veteran main 98f5d2f5374959bc9cd52873073cc5151a268b79。採用済みADRを置換しない。

## 背景

AGENT.mdとv0.3要件には、事実/仮説/判断の分離、証拠・反証、適用条件、Bitemporal、プロジェクト境界、承認・失効、縮退運転が既にある。現行のEctoマイグレーション、取込、契約スキーマ、TLA+モデルは再利用可能な資産である。一方、DDLの存在は機能の完成を示さない。現行Runnerは取込の正本を扱うが、実行の系譜、変更候補の比較評価、配布後の実利用や効果を貫通する機構は設計・実装上不足している。

[Awesome RSI](https://prism-shadow.github.io/awesome-rsi/) の関連研究では、ACE/ReasoningBankが知識の差分・経験からの再利用、Meta-Harnessが過去の候補コード・スコア・実行トレースへの再アクセス、DGMが候補の系譜、Hyperagentsが改善機構自体の改訂を扱う。Agent Plasticity/PAST-Benchは能力増分・費用・利用経路を測る。これらは研究条件内の結果であり、Veteranの効果を証明しない。改善自体を管理できることと、Veteranが自ら最適化アルゴリズムを実行することを区別する。

## 比較した選択肢

| 案 | 構成 | リスク |
|---|---|---|
| A 現行設計の維持 | v0.3を実装、外部結果の単純な参照 | 最小変更、ただし知識・変更・評価・実使用の関係が不足する可能性 |
| B 設計再構成と核の継承 | B-lite: 外部結果と既存型による縦断実証。必要ならB-structured: 明示型を追加 | 中程度の変更、互換性と独立評価を要する |
| C 全面新規RSIシステム | 自己改変・探索・評価・検証・配布を一体で再実装 | 所有責務の重複、既存資産喪失、費用・ガバナンス負担増 |

## 提案する判断

Bを検証候補とする。まずB-liteで既存の正本・現在の適用条件・アクセス・追記履歴を保つ。効果測定の意味論を現行型と外部manifestで満たせるなら新型は追加せずAに近づける。両立不能・移行費用が新規実装より高い根拠があればCを再検討する。新たなデータ正本・言語・サービス・研究手法の採用を承認するものではない。

PostgreSQLを知識・証拠・判断・承認・配布履歴の正本とし、DuckDB/索引/検索projection/分析出力は派生または外部成果物とする。Elixir/OTP、local-first、Python非依存を保持する。実験実行、LLM推論、最適化、検証は必要に応じ独立したport/adapterを介して利用する。論理的責務境界は物理サービス分割の要求ではない。

## 責務境界

| 機構 | 所有する判断・データ | 所有しないもの |
|---|---|---|
| Harness / optimizer / runner | 実行・候補生成と実行原本、使用版の情報 | 知識承認・検証結果の改変 |
| Ingestion / Ledger | 許可済み観測と証拠、取得・消失・時点・scope | 原因の断定 |
| OTel (0004) | 運用相関、性能; 任意で欠測可 | Evidenceの同一性、認可、承認 |
| Retrieval projection (0005) | 認可済み証拠・知識の選択と再編 | 主張の真偽、権限、知識状態 |
| Failure analysis (0006) | 検出、分類、対立仮説・根拠 | 因果の確定、自己承認 |
| qverify等の検証器 | 特定対象・規約・保証範囲に束縛された検証成果物・判定 | 経験の一般化、知識の適用・承認、統計的な改善効果 |
| Independent evaluator (0008) | タスク達成・副作用・費用と比較結果 | 知識承認、証明範囲の拡張 |
| Veteran governance | 文脈と根拠に対する適用判断、承認・挑戦・失効、配布履歴 | 外部検証ゲートの再実装、optimizer自身の実行管理 |

## ドメインモデル（論理型、永続化方法は未決）

| 概念 | 意味 | 既存資産の継承 |
|---|---|---|
| Task / Opportunity / Attempt | 課題・介入機会・一回の実行（版・環境・時点・状態） | tasks / task_opportunities。Attemptは版付き外部manifestで開始 |
| Evidence / SourceOccurrence | 内容同一性と観測・取得の出来事を別に表す。出典、digest、scope、位置、時刻 | evidence、receipt、checkpoint。消失履歴の意味を検証 |
| Observation | 証拠から確認可能な事象と抽出器版 | observations |
| Case / Interpretation / Claim | 事例、訂正可能な解釈、反証可能な主張と適用範囲 | cases、case_interpretations、evidence links |
| KnowledgeRevision | Principle/Constraint/Skill等の版、支持・反証、条件、親版 | knowledge_items、knowledge_revisions、applicability_rules、knowledge_edges |
| InterventionCandidate | 変更前後artifact digest、意図、対象、親候補・由来、変更者 | 既存revision/skill binding参照。詳細は0008 |
| TrialSpec / EvaluationResult | baseline、候補、条件・評価器・結果・分母・費用 | 外部manifestを参照し既存Evidenceに結ぶ（0008） |
| VerificationReference | 独立検証器の版付き成果物、digest、対象・保証・発行主体・時点 | verifications / evidence |
| ApplicabilityDecision | 文脈と条件について適用/不適用/不明、反証・衝突、判定器版 | decisions、context features |
| Approval / EffectiveState | 認められる範囲、版、承認者、valid/system time | knowledge_effective_states、knowledge_events |
| Distribution / Activation / Revocation | 配布した版、対象の実際の読込/適用確認、停止確認 | artifact_distributions。receiptは0008で検討 |
| RetrievalProjection / Diagnosis | 検索表現、分析・分類結果、抽出器版、根拠 | 0005/0006、既存参照・解釈を優先 |

一つのTaskに複数Attempt、一つのAttemptに複数Evidence、一つのEvidenceに複数解釈、一つの候補に複数評価、複数の候補が同じ変更から分岐可能。主張の意味論と検索clusterは別。由来や改訂の循環を禁止するが、支持・反証等の意味的エッジまで一律DAGとしない。事実の主張、原因仮説、介入効果で必要な根拠は異なる。保存する知識すべてに比較実験を要求しない。

## 不変条件と検証方針（提案）

| ID | 不変条件 | 証明・試験先 |
|---|---|---|
| I1 | 内容identityと取得/試行identityは別。重複受信で二重状態変更しない | unique/CAS/transaction/PBT、IngestionIdempotency |
| I2 | 不変の証拠と訂正・消失履歴は別。保持期限/削除要求はtombstone等で明示し閲覧不能を隠さない | DB権限、イベント、履歴再現 |
| I3 | 観測/解釈/仮説/検証/承認を異なる型と権限で表す | state machine、契約、TLA+ |
| I4 | 未観測・反証衝突・失敗・非適用を区別し自動的に真偽へ潰さない | 3値論理＋衝突状態、ThreeValuedDecisionGate |
| I5 | 認可は検索・抽出・外部分析・派生・ログ出力より先に強制 | 全経路のRLS/role/fixture/接続pool試験 |
| I6 | valid/system timeで再現し、過去時点照会で現在の認可を迂回しない | as-of、GiST、KnowledgeLifecycleDistribution |
| I7 | 結果は対象版・環境・対象集合・評価器版に束縛される | digest, manifest、0008 |
| I8 | 外部検証範囲を勝手に強めず、対象不一致・期限切れ・未確認を合格にしない | adapter契約負例 |
| I9 | 介入による改善を主張する際は事前定義の比較根拠を要求し、欠測・費用・未知を保持 | 独立比較評価、0008 |
| I10 | 承認・配布・実適用・停止確認は別。認可された版と範囲でのみ適用 | 配布receipt・失効、TLA+ |
| I11 | OTel/LLM/検索投影の停止が正本・確定状態を変えない。不足で自動適用しない | 障害注入、REQ-08 |
| I12 | 生成したSkill/Detector/評価器は候補。自身を承認せず、評価器改訂も版・独立レビューで扱う | 認可と状態遷移、隔離 |

不変条件の記述だけでは成立を保証しない。既存TLA+モデルを再利用しつつ、実コード・実DBロール・新たな状態とモデルの対応を検査する。

## 移行・出荷条件

1. 既存v0.3要件、ADR、設計、schemaを正本とし、本ADRは提案として追加。承認後に要件とDATA_MODEL/DECISION_PROTOCOL/EVALUATION_PLAN/SECURITY_AND_GOVERNANCE/Backlogの対応表を作る。AGENT.mdと既存採用済みADRを無断で改訂しない。
2. 最小縦断例で現行実装の境界を再確認：並行取込・部分JSONL・書換え・消失・再送、scopeを含む名前空間、symlink、RLSの派生参照、履歴と承認権限を検証。現状の静的懸念は障害や漏洩の実証ではない。
3. 0008のB-lite比較と既存知識への参照を行う。既存の下位型/表/IDで表せない必須性質を示すまで新規DDLなし。
4. 0004〜0006は独立した基準線比較。機構を有効にしなくても既存台帳・判定が成立すること。
5. 必要な追加はadditive migration・shadow read・feature flag。バックアップ/復旧、参照互換性確認、caller移行後にのみ旧経路廃止を検討。

受入: 例としてrgの空検索と実エラーの観測を分離し、再試行の仮説を作り、変更候補、独立検証、他タスク評価、scope付き承認、実使用、反例による停止を来歴付きで追えること。欠落時に発生事実・合格・適用を作らない。prototype前に評価器と予算を固定し、実測に基づき採否を決める。今回は文書のみでコード・DB・実行実験なし。

## 根拠

- [AGENT.md](../../AGENT.md)、[REQUIREMENTS](../REQUIREMENTS.md)、[DATA_MODEL](../DATA_MODEL.md)、[DECISION_PROTOCOL](../DECISION_PROTOCOL.md)、[EVALUATION_PLAN](../EVALUATION_PLAN.md)、[形式モデル](../../formal/tla/)
- [ACE](https://arxiv.org/abs/2510.04618)、[ReasoningBank](https://arxiv.org/abs/2509.25140)、[DGM](https://arxiv.org/abs/2505.22954)、[Meta-Harness](https://arxiv.org/abs/2603.28052)、[Hyperagents](https://arxiv.org/abs/2603.19461)
- [Agent Plasticity](https://arxiv.org/abs/2610.08902)、[PAST-Bench](https://arxiv.org/abs/2608.04003)
