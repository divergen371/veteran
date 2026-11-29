---
id: TASK-8
title: Veteran.Ingestion.Adapter Behaviour 定義と増分取込・冪等性基盤
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-11-29T05:37:00Z'
labels:
  - p2
  - ingestion
  - elixir
dependencies:
  - TASK-7
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/REQUIREMENTS.md
priority: medium
ordinal: 8000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
複数ハーネスを低コストで追加できるよう、ハーネス固有パーサーと正規化 Evidence 層を分離し、増分カーソル・冪等性・消失検知の共通基盤を Elixir/OTP で確立する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Veteran.Ingestion.Adapter Behaviour が定義されている
- [x] #2 ingest_receipts による冪等な再取込と増分カーソル管理が動作する
- [x] #3 ソース消失時に vanished 状態として検知・記録されるテストが通過する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. Veteran.Ingestion.NormalizedEvent と Veteran.Ingestion.Adapter Behaviour を定義する 2. Veteran.Ingestion.Runner で ingest_checkpoints / ingest_receipts / evidence (vanished tombstone) のトランザクション内増分取込を実装する 3. オフライン単体テスト + pg-hardened 実 DB 統合テスト (test/veteran/ingestion_test.exs) および TLA+ 冪等性・消失検知モデル (IngestionIdempotency.tla) を検証する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Veteran.Ingestion.NormalizedEvent, Veteran.Ingestion.Adapter Behaviour, Veteran.Ingestion.Runner（ingest_checkpoints / ingest_receipts / evidence vanished tombstone の単一トランザクション処理）および TLA+ モデル IngestionIdempotency.tla を実装。TLC 15 固有状態エラー 0 件、pg-hardened 実 DB 統合テスト 3 passed (0.09s)、オフライン mix test 8 passed (0.05s) を確認。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ハーネス非依存の Ingestion.Adapter Behaviour と増分・冪等・消失検知 Runner 基盤を実装し、実 DB と TLA+ で検証した。
<!-- SECTION:FINAL_SUMMARY:END -->
