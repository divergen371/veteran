---
id: TASK-20
title: '第 2 アダプター: Codex（JSONL＋Hook 基準器）取込実装'
status: To Do
assignee: []
created_date: '2026-11-28T09:39:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p4
  - ingestion
  - codex
  - pstack:tdd
dependencies:
  - TASK-8
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/HARNESS_COMPATIBILITY.md
priority: low
ordinal: 20000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
SQLite 以外の JSONL 系ハーネスへ展開するため、Codex の rollout-*.jsonl と hooks.json を取り込み JSONL 共通パーサー基盤を確立する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Codex の rollout-*.jsonl と hooks.json（Stop / SessionEnd）が Veteran.Ingestion.Adapter 経由で増分取込できる
- [ ] #2 後続の JSONL 系ハーネスで再利用可能な共通パーサー基盤が分離されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 不要（TASK-8契約＋統合テストで十分） / 形式検証: 不要 / poteto-mode: 不要

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `tdd`（Playbook: `feature.md`）
  - [ ] 代替: `poteto-mode`
- 適用 Principles / 補助スキル:
  - `principle-make-operations-idempotent`, `principle-boundary-discipline`, `principle-test-behavior-not-implementation`
<!-- SECTION:NOTES:END -->
