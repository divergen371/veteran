---
name: decision-evaluation
description: Evaluate Liquid AI d1 or alternate classifiers for applicability decisions, calibration, abstention, risk and cost. Use when integrating models or comparing semantic judgement quality.
---
# Decision Model Evaluation

## 原則

d1の出力は正しさの証明ではない。意味分類の主な比較対象は、**同じ入力・同じラベル**の小型生成LLMと大型生成LLM。明示的な権限等は決定論的コードで強制。

## 手順

1. `applicable / not_applicable / insufficient_evidence / conflicting_evidence / out_of_scope` を先に固定する。
2. 原則の適用に必要な前提条件を構造化し、未観測を入力に残す。
3. d1のAPI入出力差異はアダプター内に閉じる。モデル名・版・プロンプト版・入力ハッシュ・ラベル順を記録。
4. 各群でSelective RiskとCoverage、誤承認率、境界事例、応答時間とトークン相当コストを測る。
5. 実測の校正前に閾値を固定して性能保証を主張しない。保留を通常の成功動作とする。
6. 実測していない評価を成功／精度保証として報告しない。

## 参照

`../../../docs/THEORY_AND_MATH.md` の7節、`../../../docs/DECISION_PROTOCOL.md`、`../../../docs/EVALUATION_PLAN.md`。
