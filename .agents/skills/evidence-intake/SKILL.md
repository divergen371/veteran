---
name: evidence-intake
description: Collect and normalize agent conversations, execution logs, task opportunities and supporting evidence with provenance. Use when importing runs, recording failures, or separating observation from interpretation.
---
# Evidence Intake

## 目的

観測・原始証拠・未観測・原因解釈を混同せず、LakeとRegistryの登録候補を作る。既存の全会話を自動で取り込まない。

## 手順

1. 明示的に許可されたProject、収集範囲、保持期間を確認。秘密情報・個人情報の最小化を先行する。
2. `task_opportunities` に実施機会、試行・完了・独立検証の有無を記録。UnknownをFailureとしない。
3. Evidenceの出典URI、収集時刻、原始バイトのSHA-256を付与する。原始テキストの真偽は保証しない。
4. Observation（実際の現象）とInterpretation（原因推定）を分離。後日の訂正は新しいInterpretationとして登録。
5. 結果に根拠がない場合 `reported_outcome=unknown`, `verification_status=not_verified` とする。
6. 二重受信は送信側IDで冪等化。収集失敗も観測可能なイベントとして報告。

## 適用時の出力

- Project/Task/Opportunity ID、Evidence/Observation/Case候補
- 欠測・未検証の明示、機密データ混入の点検結果
- 保存できたものと保存していないものを区別

## 参照

`../../../docs/DATA_MODEL.md` の 2–4節、`../../../docs/SECURITY_AND_GOVERNANCE.md`。
