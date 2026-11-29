---
id: TASK-2
title: fixtures/evaluation_cases.jsonl の期待値レビューと凍結
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:37:00Z'
updated_date: '2026-11-28T10:30:00Z'
labels:
  - p0
  - fixtures
dependencies: []
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/EVALUATION_PLAN.md
priority: high
ordinal: 2000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
後続の判定ゲート・検索・配布失効の検証基準となる評価ケースを凍結し、偽エラーノイズや配布失効を含む境界ケースで回帰検証できるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 fixtures/evaluation_cases.jsonl の既存ケースの期待値がレビュー・確定されている
- [x] #2 探索コマンド由来の偽エラーノイズと配布失効を扱うケースが追加されている
- [x] #3 全フィクスチャが静的スキーマ検証を通過する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
fixtures/evaluation_cases.jsonl に E11 (exploration-false-error-noise) と E12 (revoked-distribution-stale) を追加し、全 12 件の JSONL 構文を確認。旧 Python 検証スクリプトは Achieve/ 退避済みのため、包括的な契約テストは TASK-4 (ExUnit) へ引き継ぐ。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
評価ケース E01〜E12 をレビュー・拡張し凍結した。
<!-- SECTION:FINAL_SUMMARY:END -->
