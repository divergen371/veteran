---
id: TASK-11
title: ハイブリッド検索とローカル Embedding（Port 分離）の実装
status: To Do
assignee: []
created_date: '2026-11-28T09:38:00Z'
updated_date: '2026-12-02T15:28:00Z'
labels:
  - p2
  - retrieval
  - elixir
  - pstack:poteto-mode
  - pstack:architect
dependencies:
  - TASK-7
documentation:
  - docs/IMPLEMENTATION_BACKLOG.md
  - docs/DECISION_PROTOCOL.md
  - docs/adr/0003-elixir-otp-python-free-local-first.md
priority: medium
ordinal: 11000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
pgvector + PostgreSQL FTS + 構造検索（RRF）と 1〜2 ホップの証拠・反例復元を実装し、Python 非依存のローカル Embedding ワーカーを Elixir Port で安全に分離する。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 権限境界を先に適用した上で pgvector + FTS + 構造検索の RRF 候補抽出と 1〜2 ホップ証拠・反例復元が動作する
- [ ] #2 Python を使わず Elixir Port 経由のローカル Embedding ワーカー（Rust/fastembed-rs/ort または llama.cpp）でベクトル生成できる
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
【実行方針】敵対的レビュー: 必要（検索前RLS強制・Portワーカー異常終了時の安全性） / 形式検証: 推奨（RlsConnectionPoolIsolation.tla 準拠確認） / poteto-mode: 推奨（Port分離ワーカー連携を含むため）

【pStackスキル選択】
- ワークフロー（着手時に選択）:
  - [ ] 推奨: `architect` → `poteto-mode` + `interrogate`（Playbook: `feature.md`）
  - [ ] 代替: `arena`
- 適用 Principles / 補助スキル:
  - `principle-boundary-discipline`, `principle-prove-it-works`, `principle-separate-before-serializing-shared-state`
<!-- SECTION:NOTES:END -->
