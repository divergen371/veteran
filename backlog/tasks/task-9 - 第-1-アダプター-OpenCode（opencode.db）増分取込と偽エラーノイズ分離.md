---
id: TASK-9
title: '第 1 アダプター: OpenCode（opencode.db）増分取込と偽エラーノイズ分離'
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-11-29T05:49:00Z'
labels:
  - p2
  - ingestion
  - opencode
dependencies:
  - TASK-8
  - TASK-2
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/HARNESS_COMPATIBILITY.md
priority: medium
ordinal: 9000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
第 1 垂直スライスとして OpenCode のローカル一次ソース（opencode.db）を安全に読み取り専用で増分取込し、探索コマンド由来の偽エラーノイズと実障害を分離する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 許可済みプロジェクトの project / session / message / part が読み取り専用で増分取込され、Evidence / Observation / Task Opportunity へ正規化される
- [x] #2 探索コマンド由来の偽エラーノイズと実障害を分離するルールが fixtures の境界ケースで検証されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 探索コマンド由来の偽エラーノイズと実障害を分離する Veteran.Ingestion.NoiseFilter を実装する 2. sqlite3 -readonly -json を用いた読み取り専用アダプター Veteran.Ingestion.Adapters.OpenCode を実装し、project/session/message/part を NormalizedEvent へ増分取込・vanished 検知できるようにする 3. 架空 opencode.db フィクスチャを用いた ExUnit テストを通過させ、Implementation Notes の方針に従い敵対的レビューを実施して指摘を反映する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Veteran.Ingestion.NoiseFilter と Veteran.Ingestion.Adapters.OpenCode（sqlite3 -readonly -json -cmd ".timeout 5000" による読み取り専用増分取込、(last_time_updated, last_part_id) 複合カーソル、vanished 検知）を実装。独立敵対的レビューを実施し、WAL busy_timeout、Path.expand による CLI オプションインジェクション防止、複合カーソル、パイプ/チェイン/副作用コマンド・stderr 構文エラーの誤分類防止を修正。mix test で 10 passed (0.05s) を確認。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
第 1 アダプターとして OpenCode (opencode.db) の読み取り専用増分取込と偽エラーノイズ分離を実装し、敵対的レビュー指摘を反映してテスト通過を確認した。
<!-- SECTION:FINAL_SUMMARY:END -->
