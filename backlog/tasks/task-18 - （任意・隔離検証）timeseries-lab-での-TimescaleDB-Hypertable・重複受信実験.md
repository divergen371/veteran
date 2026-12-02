---
id: TASK-18
title: （任意・隔離検証）timeseries-lab での TimescaleDB Hypertable・重複受信実験
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p3
  - db
  - experiment
  - pstack:benchmark-checklist
dependencies:
  - TASK-3
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/SECURITY_AND_GOVERNANCE.md
priority: low
ordinal: 18000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
高頻度イベント分析が必要になった場合に備え、本番データを投入しない隔離環境（timeseries-lab, network_mode: none）で Hypertable と重複受信挙動を事前検証する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 pg-hardened の timeseries-lab（PG 18.6 + TimescaleDB 2.32.0, network_mode: none）でダミーデータによる Hypertable・重複受信試験が完了している
- [ ] #2 本番データ未投入であることと検証結果が記録されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 不要（隔離実験のみ・network_mode: none 確認で十分） / 形式検証: 不要 / poteto-mode: 不要

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `benchmark-checklist`（Playbook: `prototype.md`）
  - [ ] 代替: `show-me-your-work`
- 適用 Principles / 補助スキル:
  - `principle-prove-it-works`, `principle-explain-the-number`
<!-- SECTION:NOTES:END -->
