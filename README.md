# Veteran — Agent Knowledge Warehouse

**Version:** 0.3 (Elixir/OTP + `pg-hardened` Local-First)  
**Status:** P0〜P1（ハードニング PostgreSQL 18.7、`migrator`/`app` ロール分離、v0.3 Ecto スキーマ、Bitemporal + FORCE RLS 実 DB 検証、TLA+ 形式検証）および P2 の取込基盤（`Ingestion.Adapter` / `Runner` / Command Code JSONL 読み取り専用アダプター・`NoiseFilter`）が実装・テスト済み。

AI エージェントの作業履歴を、**Case → Principle → Constraint / Verification / Skill** に昇華し、特定の状況に適用できるかを証拠・反例・時点（Bitemporal）・権限境界（FORCE RLS）付きで判断するためのローカルファースト知識基盤です。

## 主な構成

| パス | 内容 |
|---|---|
| `lib/veteran/` | Elixir/OTP コア（`Repo`, `ContractValidator`, `Ingestion.Adapter`, `Runner`, `NoiseFilter`, `Adapters.CommandCode`） |
| `priv/repo/migrations/` | v0.3 コアスキーマ（33 テーブル・GiST 排他制約・`vector(1024)`）および FORCE RLS マイグレーション |
| `pg-hardened/` | PostgreSQL 18.7 + `pgvector` 0.8.7 + `btree_gist` + `pgcrypto`（`migrator`/`app` ロール分離、`postgres` TCP 拒否、リソース制限） |
| `formal/tla/` | TLA+ / TLC 形式検証モデル（Bitemporal×配布失効、3 値論理ゲート×`REQ-08`、RLS プール分離、取込冪等性） |
| `.agents/skills/` | 管理専用 Skills および形式検証スキル（`verify-bitemporal-distribution`, `verify-decision-gate`） |
| `schemas/` / `fixtures/` | Draft 2020-12 JSON Schema 3 種および評価フィクスチャ（`E01`〜`E12`、すべて架空データ） |
| `docs/` | 要件定義（`REQUIREMENTS.md`）、理論・数式、データモデル、判定プロトコル、評価計画、ADR 0001〜0003（既存判断）、ADR 0004〜0008（Proposed、採否・PoC未承認） |
| `backlog/` | `backlog` CLI 管理タスク（`TASK-1`〜`TASK-22`） |

## 設計を再検討する事例

[過去の経験で問いが変わったとき、何を引き継ぐか](docs/adp/cases/2026-12-20-dialogue.md)（ADP Case・open）。日誌と Wiki だけで足りる条件を、[判断の経緯を復元する比較試験](docs/EVALUATION_PLAN.md#8-dialogue-replay)で検討する。

## 検証コマンド

```bash
# 1. オフライン契約・単体テスト（Python 非依存）
mix deps.get && mix test

# 2. pg-hardened ハードニング検証（Docker 必要）
cd pg-hardened && make test

# 3. 実 DB 統合テスト（Bitemporal 2 時点照会・FORCE RLS・増分取込）
# pg-hardened 起動後、migrator で migrate し、app ロールで :db テストを実行
PG_USER=migrator mix ecto.migrate
VETERAN_START_REPO=true PG_USER=app mix test --only db
```

## 開発順序

1. `THEORY_AND_MATH.md` と `DATA_MODEL.md` を合意する。特に「観測」と「後日の解釈」を混ぜない。
2. `fixtures/` を使って、同じ文字列でも不適用／異なる技術でも適用／未知なら保留、を検証する。
3. PostgreSQLにEvidence、Context、Case、Knowledge Revisionを構築し、**as-of検索**を実装する。
4. pgvector＋全文検索の候補探索と、d1（または代替Decision Model）の判定を比較する。
5. DuckDBで横断分析し、Knowledge Compactionの提案→レビュー→昇格を実装する。
6. MCP・他ハーネスとの接続、TimescaleDBの高頻度イベント分析、UIは順次追加する。

## 非交渉の不変条件

- **不明を成功／失敗に変換しない**。未着手、観測欠落、未検証を分ける。
- **類似度を適用可能性と混同しない**。関係・時間・適用条件を復元する。
- **生データと解釈を区別する**。原始証拠と推論を別ID・別出典で記録する。
- **権限で検索範囲を制限する**。ベクトル検索後のフィルタだけでは不十分。
- **LLM／d1に承認権限を渡さない**。昇格・降格・公開範囲はポリシーで強制する。
- **圧縮 ≠ 消去**。コンテキストから外しても、根拠は保存ポリシーに従って管理する。
- **Skillsを増やすことを目的にしない**。可能な限り決定論的検証へ置換する。

## 公開前に解決すること

`docs/SECURITY_AND_GOVERNANCE.md` の収集同意・機密情報処理・削除方針を確定すること。別プロジェクトへの検索・再利用は初期状態で禁止。モデル判断の確信度は、そのまま真偽の確率とは扱わない。
