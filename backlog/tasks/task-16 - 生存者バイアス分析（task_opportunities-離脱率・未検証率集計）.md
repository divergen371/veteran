---
id: TASK-16
title: 生存者バイアス分析（task_opportunities 離脱率・未検証率集計）
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p3
  - analytics
  - pstack:tdd
dependencies:
  - TASK-14
  - TASK-9
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/REQUIREMENTS.md
priority: low
ordinal: 16000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
成功事例のみが蓄積されるバイアスを可視化するため、task_opportunities の各段階離脱率と未検証率を定期集計できるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 task_opportunities の各段階離脱率と未検証率が DuckDB バッチ分析で集計できる
- [ ] #2 未検証・欠測レコードが成功として集計されないことがテストで確認されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 不要（集計ロジックの単体テストで十分） / 形式検証: 不要 / poteto-mode: 不要

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `tdd`（Playbook: `feature.md`）
  - [ ] 代替: `poteto-mode`
- 適用 Principles / 補助スキル:
  - `principle-explain-the-number`, `principle-test-behavior-not-implementation`
<!-- SECTION:NOTES:END -->
