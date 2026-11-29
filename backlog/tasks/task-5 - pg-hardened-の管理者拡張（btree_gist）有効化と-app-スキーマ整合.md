---
id: TASK-5
title: pg-hardened の管理者拡張（btree_gist）有効化と app スキーマ整合
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:37:00Z'
updated_date: '2026-11-29T04:14:00Z'
labels:
  - p1
  - db
dependencies:
  - TASK-3
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/DATA_MODEL.md
  - docs/adr/0001-postgresql-source-of-truth.md
priority: high
ordinal: 5000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
app ロールは NOSUPERUSER / NOBYPASSRLS で運用するため、btree_gist や pgcrypto 等の拡張は管理者ロール（postgres）側で事前有効化し、app スキーマ運用と整合させる必要がある。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 pg-hardened の db サービスで管理者ロールにより btree_gist（必要に応じ pgcrypto）が有効化される初期化 SQL・手順が整備されている
- [x] #2 app ロール（NOSUPERUSER, NOBYPASSRLS）で app スキーマへの DDL 適用が権限エラーなく完了する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. pg-hardened/init/10-init.sh で管理者ロールにより btree_gist / pgcrypto を有効化し app ロールの search_path を app, public に設定する 2. pg-hardened/scripts/test.sh に app ロールでの GiST 排他制約テーブル作成検証を追加する 3. make test で通過を確認する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
pg-hardened/init/10-init.sh で管理者ロールにより vector / btree_gist / pgcrypto を有効化し、migrator（app スキーマ所有・DDL 専用）と app（DML 専用・NOBYPASSRLS・statement_timeout=30s・idle_in_transaction_session_timeout=60s）を分離。pg_hba.conf を原子的に書き換えて postgres の TCP 接続を拒否。compose.yaml に pids_limit=200 / mem_limit=1g と migrator_password シークレットを追加し、scripts/secrets.sh の rm -f 修正を実施。cd pg-hardened && make test が非対話で終了コード 0 通過（stderr 理由検証・relrowsecurity/relowner 維持確認・pg_dump/pg_restore 含む）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
pg-hardened の管理者拡張有効化、migrator/app ロール分離による RLS 保護、postgres TCP 拒否、リソース/タイムアウト制限、secrets.sh 非対話化を実装し make test で検証した。
<!-- SECTION:FINAL_SUMMARY:END -->
