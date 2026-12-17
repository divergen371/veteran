# ADR-0008 改善候補の系譜・比較評価・適用確認を独立した証拠として扱う

- 状態: Proposed（採否未決定、PoC未承認）
- 日付: 2026-12-17
- 承認者: リポジトリオーナー
- 関連: REQ-02,03,04,05,06,07,08、ADR-0001〜0007
- 調査基点: Veteran main 98f5d2f5374959bc9cd52873073cc5151a268b79。

## 背景と判断要因

現行EVALUATION_PLANはBASE-1/2/VET-CORE、A〜Fアブレーション、誤適用、coverage、unknown、反証、時系列・project holdout、TCOを定める。一方、task_opportunities、compaction_runs、revision、verifications、artifact_distributionsを持つことと、候補版の介入効果や現に利用された版を再構成できることは異なる。配布成功は読込・使用・タスク成功を示さず、テストや形式検証で規定された性質が成立することは統計的な介入の改善効果を示さない。

Meta-HarnessとDGMの候補履歴、GEPAの反省と項目ごとのPareto候補選択、Agent Plasticityの学習費用に対するheld-out能力増分、PAST-Benchの経験保持あり/なしと経路の検査が設計の参考になる。これらは各研究条件での有効性であり、本システムに同じ有効性を保証しない。

## 比較案と提案

| 案 | 内容 | 代償 |
|---|---|---|
| A | 現行schemaと既存評価文書のみ | 新たな保持費用なし、版・割付・結果・実適用の関係を失う恐れ |
| B-lite | 外部の不変manifest・結果・activation receiptを許可付きEvidenceとして参照する | 軽量。複雑な照会や集計では不足する可能性 |
| B-structured | 必要な論理型を正本に明示的に追加 | 整合制約、移行・権限・維持費用 |
| C | optimizer/benchmark runner/verificationをVeteranに全部内製 | 責務重複、広い実装負担 |

B-liteを最初の比較対象にし、既存schema/契約で満たせない不変条件や反復照会が実証された場合のみB-structuredを別途承認する。Cは本ADRの対象外。評価器やqverify等は独立して結果を所有する。Veteranはその結果を版・対象・保証範囲に束縛して参照し、適用判断と人間承認に使う。

## 最小契約（論理型）

| 概念 | 最小記録 |
|---|---|
| Candidate | artifact種別、候補ID、before/after digest、変更理由と仮説、parent候補/derived-from、許可scope・作成者・時刻 |
| TrialSpec | trial ID、baseline/candidate digest、課題機会集合・splitのdigest、割付、モデル・環境・ツール版、評価器版・policy/指標、予算・停止条件、事前登録時刻 |
| TrialAttempt | 試行ID、trial・opportunity・候補の参照、実行主体・版、時刻・状態、原始結果/証拠、消費費用 |
| EvaluationReport | 独立評価者・版、試行集合、結果、分母、欠測/離脱/未実施理由、費用と不確実性、digest。原本と集計は別 |
| VerificationReference | 独立検証器の成果物版・digest・対象・規約・保証範囲・結果・発行者・期限 |
| Approval | 候補と適用範囲・根拠・時点・承認者、知識の状態遷移 |
| Distribution | 配布対象・版・hash・時刻・結果。既存artifact_distributionsを利用 |
| ActivationReceipt | 対象ハーネスとrun、実際に読込・適用した版、根拠、状態・時刻。観測不能ならunknown |
| RevocationReceipt | 対象版、失効要求・停止確認の別時刻、結果・未確認理由。再送しても結果は冪等 |

B-liteでは外部manifestと既存のevidence、cases、revision_evidence、verifications、artifact_distributionsへの参照で表現する。表の追加を意味しない。必要性の評価後に型付き投影を検討。非採用候補や未完了試行も retention/scope に従い管理する。導出系譜の循環不可、関係を捏造しない。不足している古い記録はunknownとし、履歴を後から成立させない。

## 不変条件

- 候補生成、独立評価、検証、承認、配布、実利用、失効は別イベント。候補が自己承認しない。
- 対象・評価器・policy・割付の版を束縛。対象不一致・未評価・期限切れ・保証範囲不足で合格を作らない。外部ゲートと結果を再実装しない。
- 事前に決めた分母を後から都合よく変更しない。未着手・失敗・離脱・欠測・打切りを区別し、完遂した試行だけで改善を断定しない。
- 探索用とheld-outの集合を分け、評価器/基準変更は別版・別試行。ラベルや評価結果を候補が操作しない。
- 配布と利用・停止確認は同一ではない。承認されていないdigestや期限外の候補の自動利用を拒否し、未確認は未確認と記録。
- 実験で得た効果の条件外への一般化は禁止。記述的事実を記録するのにすべて比較実験を要求しない。
- 元の権限・保持期間、Bitemporal、縮退、権限外参照禁止を維持する。

## 比較実験と判定（未実施）

既存EVALUATION_PLANは維持し、改善実験用の IMP 系列を追加する提案。最初の架空fixtureは「rg exit 1の誤再試行を避けるSkill」とする。

| 系列 | 対照 |
|---|---|
| IMP0 | 経験を提供しない条件 |
| IMP1 | 現行Case/Principle＋既存検索を使用する基準条件 |
| IMP2 | 同じ基準に変更候補・比較評価・利用receiptを追加 |
| IMP3 | IMP2＋ADR-0005の投影（別承認時） |
| IMP4 | IMP2＋ADR-0006の失敗分析（別承認時） |

OTelは別軸の診断時間・費用・欠測耐性比較とし、改善効果と混同しない。同一のモデル/ツール/版/課題集合・環境・予算を使い、必要に応じ無作為化または対応条件・盲検評価を用いる。time/project holdoutを事前登録。評価指標はタスク成功率、不要再試行、誤適用、反証再現、実利用率、未知/欠測、失効確認、副作用、時間・tokens・CPU・維持費・手直し工数。群別分母、差、ばらつき/区間、費用を表示する。未見データが少ない場合は探索的結果に留める。閾値は基準線取得後・比較開始前の承認事項。

### 受入試験候補

- I-T01: 同一candidateの複数attempt、並行・再送で重複確定しない。
- I-T02: baselineとcandidateの環境/評価器/集合不一致、holdout汚染、missing outcomeを検出。
- I-T03: qverify等の別対象の検証成功、期限切れ、保証不足では承認に使えない。
- I-T04: 配布済みだが未読込、読込済みだが失敗、利用されたが効果不明を区別。
- I-T05: 失効要求の再送と遅延、停止未確認、古いactivation receiptを再現。
- I-T06: 別projectに私的な候補・派生評価を漏らさない。分析器停止時に知識の状態が勝手に変わらない。
- I-T07: 得点上昇だが費用/誤適用悪化、比較条件外の反例、検証成功だが改善なしを保存し、機械的に採用しない。

必須: 有限の試験内漏洩・無承認適用・対象誤束縛・履歴改変0件。費用・精度の閾値は事前承認。B-liteで十分ならB-structuredを行わず、追加効果/費用価値がなければA相当へ戻す。

## 移行

既存正本を保持。最初は既存fixture・許可済み外部manifest・Evidenceの参照で最小縦断例を測る。追加はadditive migration/feature flag/shadow readを使い、ID・旧参照・過去の認可/時点契約を保持する。旧履歴の対象版や利用事実を推測で補わない。候補停止時にも既存知識を削除しない。バックアップ/復元を確認するまで破壊的変更は不可。実装後に既存単体・DB・形式モデルとの対応、新規不変条件の有限状態検証を行う。

本ADRは実験・本採用・コード変更・依存追加を承認しない。実際の結果を得て、採否を別途判断する。

## 原典

- [Meta-Harness](https://arxiv.org/abs/2603.28052)、[Darwin Gödel Machine](https://arxiv.org/abs/2505.22954)、[GEPA](https://arxiv.org/abs/2507.19457)、[Agent Plasticity](https://arxiv.org/abs/2610.08902)、[PAST-Bench](https://arxiv.org/abs/2608.04003)
- [EVALUATION_PLAN](../EVALUATION_PLAN.md)、[REQUIREMENTS](../REQUIREMENTS.md)、[DATA_MODEL](../DATA_MODEL.md)、[SECURITY_AND_GOVERNANCE](../SECURITY_AND_GOVERNANCE.md)
