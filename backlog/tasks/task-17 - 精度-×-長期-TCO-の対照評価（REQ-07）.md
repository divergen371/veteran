---
id: TASK-17
title: 精度 × 長期 TCO の対照評価（REQ-07）
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p3
  - evaluation
  - pstack:benchmark-checklist
  - pstack:interrogate
dependencies:
  - TASK-12
  - TASK-15
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/EVALUATION_PLAN.md
priority: low
ordinal: 17000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
精度だけでなく月額コスト・トークン消費・保守負荷を含む長期 TCO 軸で BASE-1 / BASE-2 と VET-CORE を同一条件比較し、アーキテクチャの有効性を検証する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 EVALUATION_PLAN.md に従い BASE-1 / BASE-2 と VET-CORE（および内部群 A〜F）が同一条件で比較測定されている
- [ ] #2 精度・トークン・配布失効検知率・TCO 指標がレポートとして記録されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 推奨（評価バイアス・比較条件の公平性監査） / 形式検証: 不要 / poteto-mode: 不要（実験・レポート中心）

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `benchmark-checklist` + `interrogate`（Playbook: `eval.md`）
  - [ ] 代替: `show-me-your-work`
- 適用 Principles / 補助スキル:
  - `principle-explain-the-number`, `principle-attack-the-premise`, `technical-writing`
<!-- SECTION:NOTES:END -->
