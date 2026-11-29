---
id: TASK-6
title: v0.3 コアスキーマの Ecto マイグレーション化
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:37:00Z'
updated_date: '2026-11-29T04:56:00Z'
labels:
  - p1
  - db
  - elixir
dependencies:
  - TASK-4
  - TASK-5
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/DATA_MODEL.md
priority: high
ordinal: 6000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
0001_core.sql をベースに v0.3 追加要素を Ecto マイグレーションとして定義し、再現可能なスキーマ管理と Elixir/OTP コアからの永続化基盤を確立する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 正規化 evidence, applicability_rules, context_comparisons, decision_features, decisions（評価時点列含む）, sharing_scope, artifact_distributions が Ecto マイグレーションとして定義されている
- [x] #2 pg-hardened の app スキーマへ mix ecto.migrate で適用・ロールバックできる
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Veteran.Repo と Postgrex/Pgvector 型設定、config/config.exs および config/runtime.exs を追加する 2. 0001_core.sql + v0.3 追加要素（正規化 evidence, ingest_checkpoints, sharing_scope, knowledge_project_grants, applicability_rules, context_comparisons, decision_features, decisions 評価時点列, artifact_distributions）を Ecto マイグレーション化する 3. pg-hardened の db サービスに対し migrator ロールで mix ecto.migrate / mix ecto.rollback / 再 migrate を実 DB 検証し、mix test 通過を確認する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Veteran.Repo / Veteran.PostgrexTypes / config/config.exs / config/runtime.exs と priv/repo/migrations/20261129000001_create_v03_core_schema.exs（33テーブル: 0001_core.sql + v0.3 追加要素）を実装。一時 pg-hardened コンテナ (db) に対し migrator ロールで mix ecto.migrate -> mix ecto.rollback --all -> mix ecto.migrate を実行し 0.0s で通過、mix test も 7 passed (0.04s) を確認。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
v0.3 コアスキーマ（全 33 テーブル）を Ecto マイグレーション化し、pg-hardened の app スキーマ上で適用・ロールバックを実 DB 検証した。
<!-- SECTION:FINAL_SUMMARY:END -->
