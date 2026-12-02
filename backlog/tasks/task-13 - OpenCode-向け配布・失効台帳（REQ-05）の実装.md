---
id: TASK-13
title: Command Code 向け配布・失効台帳（REQ-05）の実装
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p2
  - distribution
  - opencode
  - pstack:poteto-mode
  - pstack:interrogate
dependencies:
  - TASK-7
  - TASK-9
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/REQUIREMENTS.md
priority: medium
ordinal: 13000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
承認済み原則・Skill の配布先を台帳管理し、反例による challenged / deprecated 遷移時に配布物の stale 検知とハッシュ検証を行えるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 承認済み原則・Skill を .agents/skills/ 等へ配布した記録が artifact_distributions に保存される
- [ ] #2 反例により知識が challenged / deprecated へ遷移した際、該当配布物の stale 検知とハッシュ検証が動作する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 必要（反証時のstale漏れ・ハッシュ改ざん検知） / 形式検証: 必要（verify-bitemporal-distribution スキルと同期検証） / poteto-mode: 推奨

【方針更新】第1配布対象を OpenCode から Command Code（.agents/skills/ および .commandcode/skills/ 重複優先ルールのハッシュズレ検知）へ変更。

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `poteto-mode` + `interrogate`（Playbook: `feature.md`）
  - [ ] 代替: `statechart` → `tdd`
- 適用 Principles / 補助スキル:
  - `statechart`, `principle-make-operations-idempotent`, `maintain-formal-verification-skill`
<!-- SECTION:NOTES:END -->
