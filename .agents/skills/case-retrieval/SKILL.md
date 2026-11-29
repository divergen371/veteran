---
name: case-retrieval
description: Retrieve relevant historical cases and principles, compare decision-relevant features, reconstruct counterexamples and identify insufficient evidence. Use for CBR, vector search, hybrid search and context transfer.
---
# Case Retrieval and Context Comparison

## 手順

1. 先にProject／認可スコープを固定。意味検索の結果を取得してから権限外を消す設計は禁止。
2. Context SnapshotのObserved・Inferred・Unknownを保持し、型付きFeature Vocabularyで比較。
3. 全文＋ベクトル＋構造化条件の候補集合を取得。検索スコアは適用判定ではない。
4. 候補RevisionからEvidence、反例、適用条件、当時の環境・有効期間を必要な範囲だけ辿る。
5. `same / different / unknown / not_comparable` の差分を出す。重要差分の理由を参照付きで記録。
6. 必要条件が未知なら保留。非適用・矛盾も独立して返す。

## 絶対に避けること

- 同じ技術名だから適用可能と断定する。
- 観測されていない属性を補完したうえで合致判定する。
- 隠れた権限外データが候補／ログ／モデル入力に入る。

## 参照

`../../../docs/THEORY_AND_MATH.md` の1・3節、`../../../docs/DECISION_PROTOCOL.md`。
