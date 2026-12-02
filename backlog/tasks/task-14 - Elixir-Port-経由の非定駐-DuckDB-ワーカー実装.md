---
id: TASK-14
title: Elixir Port 経由の非定駐 DuckDB ワーカー実装
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p3
  - analytics
  - elixir
  - pstack:poteto-mode
  - pstack:tdd
dependencies:
  - TASK-7
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/adr/0001-postgresql-source-of-truth.md
  - docs/adr/0003-elixir-otp-python-free-local-first.md
priority: low
ordinal: 14000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
定駐メモリ消費を抑えつつ PostgreSQL スナップショットに対する横断分析を再現可能に実行するため、Elixir Port 経由の非定駐 DuckDB バッチワーカーを実装する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 PostgreSQL Snapshot またはエクスポート Parquet に対してバッチ分析を実行できる
- [ ] #2 分析完了後に DuckDB プロセスが終了しメモリが解放されることを確認できる
- [ ] #3 input_snapshot_sha256 を用いて分析結果の再現性が検証できる
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 推奨（非定駐プロセス終了・メモリ解放・スナップショット一貫性） / 形式検証: 不要 / poteto-mode: 推奨

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `poteto-mode` + `interrogate`（Playbook: `feature.md`）
  - [ ] 代替: `tdd`
- 適用 Principles / 補助スキル:
  - `principle-boundary-discipline`, `principle-prove-it-works`, `principle-make-operations-idempotent`
<!-- SECTION:NOTES:END -->
