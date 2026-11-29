# ADR 0003 — Elixir/OTP メイン・Python 非依存・完全 Local-first・OpenCode 先行採用

- **状態:** **採用（設計確定・実装着手前）**
- **日付:** 2026-11-22

## 背景

2026-11-22 の再評価で、既存 SaaS／クラウド型ツール（Braintrust Cloud、Hindsight Cloud 等）を個人開発で長期併用すると、月額固定費・毎ターン推論トークン代・保持期限・複数ハーネス間の設定保守負債により費用対効果が悪化することが明確になった。一方、機能を削りすぎて単純なメモ帳や手動ルール表へ縮退させると、異種ドメイン転用や反例に基づく適用判断ができず既存ツール以下になる。

また、個人開発の長期運用基盤として Elixir/OTP を中核に据え、Python ランタイム依存を排除したいという明確な技術方針がある。さらに稼働中の 6 ハーネス（OpenCode, Codex, Hermes Agent, Antigravity, Command Code, Cursor）のうち、最初に正規化パイプラインと配布閉ループを固める基準器を選ぶ必要がある。

## 判断

1. **コアは Elixir / OTP で実装し、Python 依存を持たない**
   - 台帳操作（Ecto / Postgrex）、状態機械、イベント駆動インジェスト、決定論的3値論理ゲート、MCP/CLI サーバー、および契約テスト（ExUnit）を Elixir/OTP に統一する。
   - 現行スターターに含まれる `tools/validate_project.py` / `tests/test_contracts.py` は Elixir プロジェクト立ち上げ後に段階的に置換・廃止する。
2. **DuckDB およびローカル Embedding／小型推論は Elixir Port で分離する（Python 以外）**
   - DuckDB は常駐サーバーとせず、分析・Knowledge Compaction 実行時のみ `duckdb` バイナリ（または薄いネイティブワーカー）を Port 経由で起動し、完了後にメモリを OS へ返却する。
   - ローカル Embedding（BGE-M3 等）および小型意味判定は、薄い **Rust** ワーカー（`fastembed-rs` / `ort` 等）または **`llama.cpp`** バイナリを Port（またはローカルループバック）経由で呼び出す構成を第一選択とする。NIF（Rustler / `duckdbex` / `Ortex`）は Port のオーバーヘッドが実測で問題になった箇所に限定して検討する。
3. **完全 Local-first・選択的イベント駆動＋多段ゲートで TCO を最小化する**
   - 外部 SaaS を必須前提とせず、ローカルの一次記録（ハーネスのローカル DB／transcript、Git、テストログ）を正本 Evidence として取り込む。
   - 検索前フィルタ → 決定論的 3 値論理ゲート → ローカルハイブリッド検索（`pgvector`＋FTS） → 絞られた少数候補のみ意味判定、という多段構成で推論コストを抑える。
4. **第 1 取込・配布アダプターは OpenCode とする**
   - `Veteran.Ingestion.Adapter` Behaviour を定義し、第 1 実装として **OpenCode**（SQLite `opencode.db` + `.agents/skills/` + MCP）を先行実装する。
   - OpenCode で「取込 → 正規化 → 適用判定 → Skill/ルール配布・失効」の垂直スライスを固めた後、JSONL 系の基準器として **Codex** を第 2 実装とし、続けて Hermes Agent（SQLite 系展開）、Antigravity / Command Code / Cursor（JSONL 系展開）へ拡張する。

## 他案と不採用理由

- **Python モノリスで実装する案**: ML/DuckDB ライブラリの初期接続は速いが、Elixir/OTP の障害隔離・長期運用の堅牢性・開発者の主軸技術方針に反するため不採用。
- **すべてのネイティブ計算を NIF として BEAM 内へ組み込む案**: 推論や大規模分析でネイティブ側がクラッシュ・メモリ肥大化した際に BEAM 全体が巻き込まれるリスクがあるため、初期は Port によるプロセス隔離を優先する。
- **Cursor や複数ハーネス同時対応から始める案**: クローズド仕様の欠損補完やハーネス差異の吸収に初期工数が吸われ、Veteran コアの正規化契約と閉ループ検証が遅延するため不採用。

## 代償

- Elixir と外部バイナリ（`duckdb` / Rust / `llama.cpp`）間の Port プロトコル（JSONL 等）およびタイムアウト・エラー処理を設計・保守する必要がある。
- 初期段階では OpenCode 以外の 5 ハーネスは順次対応となるため、共通正規化スキーマが OpenCode 固有の概念（`part` 構造等）に引きずられないよう Behaviour 境界を厳格に保つ必要がある。

## 検証

- Elixir Port 経由の DuckDB スナップショット分析およびローカル Embedding 生成が、タイムアウト・異常終了時にも親 OTP Supervisor に影響を波及させず縮退（保留モード）できることを統合テストで確認する。
- OpenCode の許可済みテスト用 `opencode.db`（またはサニタイズ済み複製）に対して、再取込の冪等性、プロジェクト境界分離、および `.agents/skills/` 配布・失効の往復を検証する。
