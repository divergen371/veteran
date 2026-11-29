---
id: TASK-4
title: Elixir/OTP プロジェクト整備と静的契約チェックの ExUnit 移植（Python 依存解消）
status: Done
assignee:
  - '@antigravity'
created_date: '2026-11-28T09:37:00Z'
updated_date: '2026-11-28T17:27:00Z'
labels:
  - p1
  - elixir
dependencies: []
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/adr/0003-elixir-otp-python-free-local-first.md
priority: high
ordinal: 4000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ADR 0003 に従い Python 非依存の Elixir/OTP コアへ移行するため、mix.exs の依存関係を整え、既存の静的契約検証を ExUnit で実行できるようにする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 mix.exs に Ecto, Postgrex, Pgvector および JSON Schema 検証等の必要依存が定義されている
- [x] #2 既存の tools/validate_project.py および tests/test_contracts.py 相当の静的契約チェックが ExUnit で通過する
- [x] #3 Python 実行なしで契約検証が完結する
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. mix.exs に Ecto/Postgrex/Pgvector/JSV 等の依存を追加し mix deps.get を実行する 2. 旧 validate_project.py 相当を lib/veteran/contract_validator.ex へ移植する 3. test/veteran/contracts_test.exs に正常系・ネガティブ境界テストを実装し mix test 通過を確認する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
mix.exs に ecto_sql (3.14.0), postgrex (0.23.0), pgvector (0.4.2), jason (1.4.5), jsv (0.28.1) を追加。lib/veteran/contract_validator.ex と test/veteran/contracts_test.exs へ静的契約チェック・境界ネガティブテストを移植し、mix deps.get && mix test で 7 passed (1 doctest, 6 tests, 0.06s) を確認。Python 実行なしで完結。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Elixir/OTP 依存を整備し、旧 Python 静的契約検証と境界テストを ExUnit へ移植した。
<!-- SECTION:FINAL_SUMMARY:END -->
