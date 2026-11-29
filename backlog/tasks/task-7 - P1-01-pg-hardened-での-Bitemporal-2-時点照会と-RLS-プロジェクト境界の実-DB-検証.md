---
id: TASK-7
title: 'P1-01: pg-hardened での Bitemporal 2 時点照会と RLS プロジェクト境界の実 DB 検証'
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:37:00Z'
updated_date: '2026-11-29T05:08:00Z'
labels:
  - p1
  - db
  - elixir
dependencies:
  - TASK-6
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/DATA_MODEL.md
priority: high
ordinal: 7000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
最初の一件（P1-01）として、Bitemporal の 2 時点照会・重複投影拒否・RLS による別プロジェクト遮断が実 DB 上で機能することを ExUnit 統合テストで証明する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 同一知識の 2026-01 判断と 2026-03 遡及訂正に対し、known_at=2026-01 が旧版、known_at=2026-04 が新版を返す
- [x] #2 valid_range と system_range が重複する正本投影の挿入が exclusion_violation で拒否される
- [x] #3 app ロール（NOBYPASSRLS）上で project_only / global_approved の RLS ポリシーにより別プロジェクト行への検索・参照・並列更新が DB 層で遮断される
- [x] #4 実行 SQL・PG/拡張バージョン・テスト結果が記録されている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. knowledge_items / knowledge_revisions / knowledge_effective_states へ FORCE RLS ポリシーを追加するマイグレーションを作成する 2. ExUnit 実 DB 統合テスト（Bitemporal 2時点照会, exclusion_violation 拒否, RLS 境界・フェイルクローズ・DISABLE RLS 拒否）を実装する 3. コネクションプール再利用時の SET LOCAL による RLS 非漏洩を TLA+ (RlsConnectionPoolIsolation.tla) で形式検証する 4. pg-hardened 実 DB で migrator 適用 + app ロール統合テスト + TLC 検証を実行する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
FORCE ROW LEVEL SECURITY マイグレーション（20261129000002_enable_rls_project_boundaries.exs）、ExUnit 実 DB 統合テスト（test/veteran/bitemporal_rls_integration_test.exs）、およびコネクションプール再利用時の SET LOCAL 非漏洩定理（formal/tla/RlsConnectionPoolIsolation.tla）を実装。pg-hardened (db) 上で migrator 適用 + app ロール (NOBYPASSRLS) 統合テスト 2 passed (0.08s: 2時点照会・exclusion_violation 23P01 拒否・project_only/global_approved RLS 遮断・フェイルクローズ・DISABLE RLS 拒否)、通常 mix test 7 passed (0.05s)、TLC 25 固有状態エラー 0 件を確認。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
P1-01 として Bitemporal 2 時点照会・重複投影拒否・FORCE RLS プロジェクト境界を実 DB と TLA+ の両面で検証した。
<!-- SECTION:FINAL_SUMMARY:END -->
