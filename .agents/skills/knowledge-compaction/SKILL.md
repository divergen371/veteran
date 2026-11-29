---
name: knowledge-compaction
description: Convert episodic cases into principles and verifiable constraints or tests, preserving counterexamples and lineage. Use for knowledge promotion proposals, duplicates, abstraction and compaction evaluation.
---
# Knowledge Compaction

## 三つの変換

- **Episodic**：履歴／観測 → Case（何が起きたかと何が欠けているか）
- **Semantic**：複数Case → Principle候補（適用条件・反例・境界）
- **Procedural**：Principle → Test / Constraint / Lint / Skill（機械検証可能な形）

## 手順

1. 入力集合・スナップショットID・モデル版・変換コード版を固定する。
2. 既存原則を検索し、重複／例外／置換／統合を検討する。単純な件数増加を成果としない。
3. 反例・未検証の条件・転用禁止条件を必ず残す。出典のない一般化をしない。
4. `knowledge-proposal.schema.json` に沿って **candidate** を生成し、直接Promotedへ書き込まない。
5. 圧縮前後の境界テスト・文脈コスト・誤適用を比較する。
6. 入力Case→原則→検証／SkillのLineageを残し、原始記録は保持ポリシーに従って管理する。

## 参照

`../../../docs/THEORY_AND_MATH.md` の2・5・8節、`../../../docs/EVALUATION_PLAN.md`。
