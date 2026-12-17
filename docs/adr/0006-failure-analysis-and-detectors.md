# ADR-0006 失敗分析と検出器の品質管理を証拠・承認から分離する

- 状態: Proposed（採否未決定、PoC未承認）
- 日付: 2026-12-17
- 承認者: リポジトリオーナー
- 関連: REQ-01, 02, 04, 06, 07, 08、ADR-0001〜0005、0007、0008
- 調査基点: Veteran main 98f5d2f5374959bc9cd52873073cc5151a268b79。既存のAutoFA型分析の構想を今回の設計レビューに基づいて起草したもの。元の独立したドラフト全文は未確認。

## 背景と判断要因

現行の NoiseFilter はコマンド・終了コード・stderr等から既知のノイズを分類する。Runnerは証拠、取込receipt、消失、checkpointを扱う。これらは失敗原因の判定ではない。終了コード0でもタスク失敗はあり、rgのexit 1は検索結果がないことを示し得る。観測結果、タスク評価、既知の失敗モード、原因仮説、対策の有効性を別の事柄として記録する必要がある。

[NVIDIA AutoFA](https://github.com/NVIDIA/AutoFA) の公式README・ワークフローは、完了済み評価runを対象に、既知taxonomyによる分類と未知パターン探索を相補的に行い、根拠付きfailure card、再利用可能なdetector、評価・費用比較を生成する。しかし分類やdetectorの命中は因果の立証ではなく、外部研究実装の精度・費用・実行環境もVeteranで未追試。観測の標準化（ADR-0004）、経験の組織化（ADR-0005）、原因分析、知識圧縮の役割は異なる。

## 比較案

| 案 | 内容 | 利点 | 制約 |
|---|---|---|---|
| A 基準 | 既存NoiseFilter＋手動Case解釈 | 最小費用、local-first、既存資産 | 未知の失敗探索、再現性、集計に限界 |
| B 最小契約 | 版付きtaxonomy、固定detector、根拠付き外部分析結果を取込 | 原因仮説と再現可能な検出結果を分ける、必要部分のみ追加 | ラベル品質、scope、版管理が必要 |
| C 外部実験 | AutoFAを隔離された任意バッチで比較 | 研究実装の再利用、内製を減らす可能性 | Python、実行用認証、LLM費用、入力変換、機密処理、生成コードの隔離 |
| D 完全内製 | 発見・合成・registry・taxonomy更新を全実装 | 自由度 | 保守・評価・安全・依存の責任が最大 |

## 提案する判断

Aを基準とし、別途承認された場合に B/Cを同一の架空fixtureで比較する。Dは独自要件が実証されるまで見送る。ADR-0003の中核Python非依存とlocal-firstを維持し、Cの利用は任意の独立した許可済み実験に限る。外部分析器停止時も観測・既存知識は失われない。分析情報は現行Case/Interpretation/Evidence参照で表せる限り新しい正本を設けない。

## ドメイン契約（論理型、テーブル追加は未決）

| 型 | 必須の意味 |
|---|---|
| FailureTaxonomyRevision | モードID、定義、境界例、上位/下位分類、版、旧版対応。未分類・複数候補を許す |
| FailureDetection | 対象run/observation参照、taxonomy版、detector digest/版、検出/非検出/不明/非適用、根拠、欠落、評価器版 |
| RootCauseHypothesis | 何がどう失敗に関与した可能性があるか、成立条件、対立仮説、支持・反証参照、推論主体・版 |
| DiscoveryRun | 許可済みの対象集合digest、分析器/モデル/設定、予算、時刻、欠測、生成された仮説・detector候補 |
| DetectorCandidate | 対象、検出仕様、コード/artifact digest、入力範囲、資源上限、由来、親候補、検出器候補の状態 |
| DetectorEvaluation | 凍結した独立ラベル・評価器・集合、TP/FP/TN/FN/unknown、費用、環境、評価結果参照 |
| Counterexample | 既存モード/仮説/検出器を反証し得る観測と条件。確定された知識の挑戦は既存ライフサイクルに委ねる |

Top-downの既知分類とbottom-upの未知発見は別操作。同じ対象を異なる視点で分析できる。taxonomy改訂は既存結果の意味を書き換えず、再分類を新結果として追記する。Detector Registryは、候補・評価済み・承認された実行版・失効版を区別する論理契約であり、最初から独立DB/常駐workerを要求しない。検出器の生成コードは未承認のartifactであり、その実行には別途隔離・許可・資源上限・入力制限が必要。

## 責務と不変条件

- 原始Evidenceや事実の観測を、原因推定・LLM出力・分類ラベルで上書きしない。
- unknown、非適用、検出なし、失敗なし、タスク成功は別。欠測を正常と解釈しない。
- taxonomy/detectorは版付き。評価対象と検出仕様のdigestの一致を確認し、再実行と過去結果を識別する。
- 検出器や分析workerは自分で自分を承認できない。仮説の生成からPrinciple/Constraint/Skillへの昇格は既存の証拠・反例・適用条件・人間承認を通る。
- qverify等の独立検証器の結果はプログラムが規定性質を満たすことに関する限定的証拠。検出器のテスト成功と分類精度・原因妥当性・介入効果は別。
- 範囲認可を分析前に強制し、入力・抽出・出力・ログ・公開共有の全経路に適用。機密ログを外部分析器へ自動送信しない。
- ADR-0004は相関、ADR-0005は許可済み証拠への検索投影、ADR-0007は正本と適用判断、ADR-0008は独立比較評価を担当する。

## 検証計画（未実施、事前承認）

| ID | 架空fixtureと試験 | 合格条件候補 |
|---|---|---|
| F-T01 | rg exit 1、空結果、実エラー、exit 0なのに未達 | 観測を維持し、終了コードからタスク成否・原因を断定しない |
| F-T02 | 同一症状で異なる原因、複数原因、欠測 | 対立仮説とunknownを失わない |
| F-T03 | 旧taxonomyを変更、detector更新、同一入力再実行 | 過去の判定を変更せず対象版を再構成 |
| F-T04 | 別projectのprivate証拠・秘密付きtrace | 許可外の入力・派生内容・ログを露出しない |
| F-T05 | 生成detectorの無限ループ・権限要求、worker停止 | 許可外実行不可、上限で停止、正本と承認状態不変 |
| F-T06 | 成功例・失敗例・未知例・他project holdout | 独立ラベルから精度・再現率・未分類率を計測 |
| F-T07 | detector命中だが介入効果なし、別対象のverification | 知識・改善候補を自動昇格しない |

現行A・B・隔離したCを比較。評価前にタスク集合、ラベル定義、評価者、split、予算、費用上限を登録する。分母と脱落・欠測を保持し、既知分類精度、未知発見の有用性（根拠確認された新規モード）、precision/recall、誤検出、分類不明率、ラベル付与/修正時間、CPU・推論費を報告する。評価対象に対して分析器・detectorを後から調整する場合は探索集合と評価集合を分離。数値閾値は基準線測定後、評価前に承認。試験内の漏洩・無承認昇格・原本改変は0件を必須とする。改善なし、維持費超過、隔離不能ならAに戻る。

## 移行・代償

最初は既存NoiseFilterとCase/Interpretationで一つのfailure cardを作れるか確認する。外部成果物はEvidenceへの参照として取込み、必要と実証されるまでは新規テーブル・新規依存なし。detector生成・taxonomy再編・常時分析は別段階の検証対象。既存取込を停止・置換しない。実験を廃棄しても既存台帳・承認状態は維持。既存の移行・バックアップ・保持条件を守る。

本ADRにはコード変更、実験の実行、AutoFA採用、外部送信の承認を含めない。

## 根拠

- [AutoFA 公式実装・README](https://github.com/NVIDIA/AutoFA)
- [ReasoningBank 原典](https://arxiv.org/abs/2509.25140)
- [Meta-Harness 原典](https://arxiv.org/abs/2603.28052)
- [Agent Plasticity 原典](https://arxiv.org/abs/2610.08902)
- [Runner](../../lib/veteran/ingestion/runner.ex)、[NoiseFilter](../../lib/veteran/ingestion/noise_filter.ex)、[DATA_MODEL](../DATA_MODEL.md)、[EVALUATION_PLAN](../EVALUATION_PLAN.md)、[SECURITY_AND_GOVERNANCE](../SECURITY_AND_GOVERNANCE.md)
