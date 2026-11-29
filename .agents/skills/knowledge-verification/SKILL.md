---
name: knowledge-verification
description: Verify promotion/demotion proposals, evaluate evidence lineage, missingness, authorization and independent reproducibility before changing the knowledge registry. Use for governance review and regression test planning.
---
# Knowledge Verification

## 手順

1. 提案を `candidate` として受け取り、原始Evidence・Case・反例・適用条件を確認。
2. 採用前後で誤適用、境界事例、未観測、時点再現、権限分離の回帰テストを実施。
3. `verified` と自己申告 `success` を混同しない。第三者のログ／テストがない場合は未確認。
4. 生存者バイアスを点検し、未着手・未完了・未検証の母集団を報告する。
5. 権限・参照整合性・状態遷移・人間承認をコード側ゲートで保証。
6. 失敗／欠測／矛盾時はPromotedにしない。判断と理由を監査ログへ残す。

## 出力

合否と根拠／未検証事項／再検証手順／必要承認／影響するRevision一覧を構造化して報告する。

## 参照

`../../../docs/EVALUATION_PLAN.md`、`../../../docs/SECURITY_AND_GOVERNANCE.md`。
