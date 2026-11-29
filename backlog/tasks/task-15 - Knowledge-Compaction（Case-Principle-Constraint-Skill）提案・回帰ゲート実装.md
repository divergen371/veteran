---
id: TASK-15
title: Knowledge Compaction（Case -> Principle -> Constraint/Skill）提案・回帰ゲート実装
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-11-29T05:10:00Z'
labels:
  - p3
  - compaction
  - elixir
dependencies:
  - TASK-14
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/REQUIREMENTS.md
priority: low
ordinal: 15000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
事例から原則・制約・Skill 候補を圧縮提案しつつ、境界回帰テスト不合格時には自動昇格をブロックする安全な知識昇華パイプラインを構築する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 反例・境界テスト付きで原則候補を提案できる
- [ ] #2 境界回帰テスト不合格時に昇格が自動ブロックされる統合テストが通過する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 必要（境界回帰テスト不合格時の自動昇格ブロック確認） / 形式検証: 推奨（verify-bitemporal-distribution の NoUnapprovedPromotion と整合確認） / poteto-mode: 推奨
<!-- SECTION:NOTES:END -->
