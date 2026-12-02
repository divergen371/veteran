---
id: TASK-19
title: Elixir MCP / CLI サーバー実装（Read-only MVP ＋ 提案専用書込）
status: To Do
assignee: []
created_date: '2026-11-28T09:39:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p4
  - mcp
  - elixir
  - pstack:poteto-mode
  - pstack:architect
dependencies:
  - TASK-12
  - TASK-13
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/HARNESS_COMPATIBILITY.md
priority: low
ordinal: 19000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
作業エージェントが Veteran の知識台帳へ最小コンテキストで問い合わせ・提案できるようにするため、Elixir で MCP / CLI サーバーを提供する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Read-only MVP（recall_cases, evaluate_principle, resolve_skills, inspect_lineage）が OpenCode から接続検証されている
- [ ] #2 提案専用書込（capture_case, propose_compaction, sync_distributions）が承認境界を守って動作する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 必要（Read-only/提案専用書込の権限境界・直接昇格禁止） / 形式検証: 推奨（既存2スキルの不変条件準拠確認） / poteto-mode: 推奨

【方針更新】Read-only MVP の初回接続検証先を Command Code へ変更。

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `architect` → `poteto-mode` + `interrogate`（Playbook: `feature.md`）
  - [ ] 代替: `swarm`
- 適用 Principles / 補助スキル:
  - `principle-boundary-discipline`, `principle-guard-the-context-window`, `principle-test-behavior-not-implementation`
<!-- SECTION:NOTES:END -->
