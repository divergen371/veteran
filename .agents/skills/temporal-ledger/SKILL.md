---
name: temporal-ledger
description: Model bitemporal knowledge revisions, lifecycle events, historical as-of queries and PostgreSQL referential integrity. Use when changing schemas, history queries, event processing or promotions/demotions.
---
# Temporal Ledger

## 手順

1. `occurred_at`, `recorded_at`, `valid_range`, `system_range` を別概念として記述する。
2. Knowledge Revisionの本文をイミュータブルに保つ。運用上の状態は2期間の投影で管理する。
3. 各 `(item_id, valid_at, known_at)` に対して有効な正本Revisionは高々1つ。
4. 投影と状態イベントの更新を同一トランザクションで行い、重複イベントと同時更新を検査する。
5. 遡及訂正後も `known_at=当時` で以前の認識を再取得できることをテストする。
6. レコード削除／更新禁止は宣言だけにしない。DB権限・トリガ・監査設計を実装対象として明示。

## 必須の境界テスト

- 有効期間・登録期間の重複／隣接／空範囲
- 同時昇格と訂正、イベント再送、同じ過去時点の後日再解釈
- 別Projectへの出典参照漏出

## 参照

`../../../docs/DATA_MODEL.md`、`../../../database/migrations/0001_core.sql`、`../../../docs/adr/0002-immutable-evidence-mutable-interpretations.md`。
