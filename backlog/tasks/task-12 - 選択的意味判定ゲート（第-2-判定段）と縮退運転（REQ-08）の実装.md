---
id: TASK-12
title: 選択的意味判定ゲート（第 2 判定段）と縮退運転（REQ-08）の実装
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p2
  - decision
  - elixir
  - pstack:poteto-mode
  - pstack:interrogate
dependencies:
  - TASK-10
  - TASK-11
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/DECISION_PROTOCOL.md
  - docs/REQUIREMENTS.md
priority: medium
ordinal: 12000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
第 1 段通過候補のみを小型モデル / d1 / LLM アダプターで評価し、モデルや Port ワーカー停止時でも安全に保留へ縮退できるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 第 1 段通過候補のみが第 2 判定段へ渡され、モデル・プロンプト・入力の版と評価時点が記録される
- [ ] #2 Port ワーカーまたは外部モデル停止時に insufficient_evidence 保留へ安全縮退するテストが通過する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 必要（縮退時の誤適用・モデル出力による自動昇格防止） / 形式検証: 必要（verify-decision-gate スキルと同期検証） / poteto-mode: 推奨

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `poteto-mode` + `interrogate`（Playbook: `feature.md`）
  - [ ] 代替: `statechart` → `tdd`
- 適用 Principles / 補助スキル:
  - `statechart`, `principle-boundary-discipline`, `maintain-formal-verification-skill`
<!-- SECTION:NOTES:END -->
