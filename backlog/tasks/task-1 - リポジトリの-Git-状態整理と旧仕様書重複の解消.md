---
id: TASK-1
title: リポジトリの Git 状態整理と旧仕様書重複の解消
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:37:00Z'
updated_date: '2026-11-28T10:30:00Z'
labels:
  - p0
  - housekeeping
dependencies: []
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
priority: high
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
v0.3 移行に伴い初期設計資料と現行ドキュメントの重複が残ると、作業エージェントが古い前提を参照する原因になる。Git 状態とルート直下の旧資料の扱いを確定し、正本構造を明確にする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Git リポジトリの状態と .gitignore の除外対象が整理されている
- [x] #2 ルート直下の旧 agent-knowledge-warehouse-architecture-v0.1.md 等の扱いが決定・反映されている
- [x] #3 README.md の索引と実ファイル構成に不整合がない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
git status / ls -la で旧 agent-knowledge-warehouse-architecture-v0.1.md および旧 Python 資産が Achieve/ へ退避済みであることを確認。.gitignore に states/ を追加し、README.md の索引・説明を v0.3 実ファイル構成へ更新。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
リポジトリ構成・.gitignore・README.md の索引を v0.3 実ファイル構成と整合させた。
<!-- SECTION:FINAL_SUMMARY:END -->
