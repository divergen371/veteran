---
id: TASK-22
title: '第 4 群アダプター: Antigravity / Command Code / Cursor 横展開と一括失効追跡'
status: To Do
assignee: []
created_date: '2026-11-28T09:39:00Z'
updated_date: '2026-11-29T05:10:00Z'
labels:
  - p4
  - ingestion
  - distribution
dependencies:
  - TASK-20
  - TASK-13
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/HARNESS_COMPATIBILITY.md
priority: low
ordinal: 22000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
全 6 ハーネスを共通台帳へ統合し、原則の失効時に全ハーネス横断で artifact_distributions の失効追跡を行えるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Antigravity / Command Code / Cursor が JSONL 共通基盤へ接続されている
- [ ] #2 全 6 ハーネスで共通台帳の参照と artifact_distributions の一括失効追跡が検証されている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 推奨（全6ハーネス横断での配布失効漏れ確認） / 形式検証: 推奨（verify-bitemporal-distribution の多ハーネス適用確認） / poteto-mode: 推奨
<!-- SECTION:NOTES:END -->
