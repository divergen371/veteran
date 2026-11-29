---
name: skill-routing
description: Select approved task-relevant skills by metadata, dependencies and context budgets without loading worker skill bodies. Use when generating context manifests, pruning activated skills or managing context overflow.
---
# Skill Router and Context Budget

## 手順

1. タスク原文、必要な知識、認可範囲を固定する。管理エージェントが原要求を言い換えて上書きしない。
2. Skillsの `name/description/version/hash` のみで候補を探す。作業用Skillの全文は管理側に常駐させない。
3. 必須依存関係、既知の競合、承認済み版を検査する。
4. コンテキストのトークン予算を確認し、必須制約・未知・反例を優先してManifestを作る。
5. `metadata_only / on_demand / active` を明示する。実際のコンテキスト解放はハーネス能力を確認。
6. Skillの依存・競合・有効期間を台帳に記録する。削除や改変をAI単独で実行しない。

## 注意

- Skillsの増加自体を目標にしない。
- 具体的な失敗の機械検証化が可能なら、Skill追加より型／Lint／テストを優先する。
- 長文の参考資料は必要な節のみ取り込む。

## 参照

`../../../docs/DECISION_PROTOCOL.md`、`../../../schemas/context-manifest.schema.json`。
