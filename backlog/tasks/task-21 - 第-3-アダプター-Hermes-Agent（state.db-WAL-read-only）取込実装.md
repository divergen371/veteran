---
id: TASK-21
title: '第 3 アダプター: Hermes Agent（state.db WAL read-only）取込実装'
status: To Do
assignee: []
created_date: '2026-11-28T09:39:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p4
  - ingestion
  - hermes
  - pstack:tdd
dependencies:
  - TASK-8
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/HARNESS_COMPATIBILITY.md
priority: low
ordinal: 21000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
SQLite 系アダプターの横展開として Hermes Agent の state.db（WAL read-only）と parent_session_id 系譜を取り込む。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Hermes Agent の state.db を WAL read-only で増分取込できる
- [ ] #2 parent_session_id のセッション系譜が正規化 Evidence / Lineage として保持される
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 不要（WAL read-only境界テストで十分） / 形式検証: 不要 / poteto-mode: 不要

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `tdd`（Playbook: `feature.md`）
  - [ ] 代替: `poteto-mode`
- 適用 Principles / 補助スキル:
  - `principle-boundary-discipline`, `principle-make-operations-idempotent`, `principle-prove-it-works`
<!-- SECTION:NOTES:END -->
