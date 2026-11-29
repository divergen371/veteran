# ハーネス別の取込・Skills 配置・段階導入計画（2026-11-22 改訂）

プロジェクトの管理用 Skills は **`.agents/skills/` のみを正本**にする。同じ `SKILL.md` を複数の設定フォルダへ複製すると版の不一致を招く。配布先の追跡・失効管理は Veteran の `artifact_distributions` 台帳（[DATA_MODEL.md](./DATA_MODEL.md) 第 8 節）で行う。

---

## 1. 稼働 6 ハーネスの比較と段階導入順序（`REQ-01`, `REQ-05`）

Elixir 側で共通 Behaviour（`Veteran.Ingestion.Adapter`）を定義し、6 ハーネスを **SQLite 系** と **JSONL 系** の 2 系統に分けて段階導入する。**第 1 実装は OpenCode** とし、取込〜適用判定〜配布・失効の垂直スライスを固めてから他ハーネスへ展開する（[ADR 0003](./adr/0003-elixir-otp-python-free-local-first.md)）。

| 導入順 | ハーネス | 保存系統・一次ソース（公開仕様ベース） | Skills / ルール配置 | 連携上の注意・確認事項 |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 1（第 1 基準器）** | **OpenCode** | **SQLite**（`~/.local/share/opencode/opencode.db`: `project`, `session`, `message`, `part`） | `.agents/skills/<name>/SKILL.md`（公式互換）、MCP、`opencode.json` | OSS でスキーマが透明。Elixir（`exqlite` または Port DuckDB）から読み取り専用で増分取込し、プロジェクト境界・正規化契約・配布閉ループの基準器とする。 |
| **Phase 2（JSONL 基準器）** | **Codex** | **JSONL**（`~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl`） | `.agents/skills/<name>/SKILL.md`、`AGENTS.md`、`hooks.json`、MCP | 追記型 JSONL と `hooks.json`（`Stop` / `SessionEnd` 等の `transcript_path`）でイベント駆動取込の基準器を作る。CLI 更新によるイベント形状変化に備え防御的パーサーとする。 |
| **Phase 3（SQLite 展開）** | **Hermes Agent** | **SQLite WAL**（`~/.hermes/state.db` / プロファイル別 `state.db`、`parent_session_id` 系譜） | `.agents/skills/<name>/SKILL.md`（Git ルート依存）、MCP | SQLite 読取は OpenCode 基盤を流用しやすい。Gateway 排他書込への非干渉（read-only 接続）、プロファイル分離、初回 `hermes skills trust`、および Python 非依存の連携経路を確認する。 |
| **Phase 4a（JSONL 展開）** | **Antigravity** | **JSONL**（`<appDataDir>/brain/<conversation-id>/.system_generated/logs/transcript.jsonl` / `transcript_full.jsonl`） | MCP、Skills、Hooks | compact / full の 2 層 JSONL 構造に対応。`PreInvocation` が毎ステップ発火するなどフック固有挙動に注意し、セッション／ターン境界で選択取込する。 |
| **Phase 4b（JSONL 展開）** | **Command Code** | **JSONL**（`~/.commandcode/projects/`・`sessions/`・`history.jsonl`） | `.agents/skills/<name>/SKILL.md`（ただし `.commandcode/skills` が重複名時に優先）、Hooks、MCP | 重複名優先ルールによる版ズレを `artifact_distributions` の `artifact_sha256` 検査で検知する。 |
| **Phase 4c（JSONL/DB 展開）** | **Cursor** | **JSONL**（`~/.cursor/projects/<encoded>/agent-transcripts/`）＋ **SQLite**（`store.db` / `state.vscdb`） | `hooks.json`（`CURSOR_TRANSCRIPT_PATH`）、MCP、Rules/Skills | クローズド仕様でバージョン更新時の形式変更・時刻推定や再構成が発生しやすい。正規化契約と偽エラーノイズ除去が安定してから接続する。 |

---

## 2. 共通の安全・運用上の注意

- **自動一括収集は初期状態で無効**: [SECURITY_AND_GOVERNANCE.md](./SECURITY_AND_GOVERNANCE.md) および [AGENT.md](../AGENT.md) に従い、明示許可したプロジェクト／パスのみ取り込む。
- **Git ルートの前提**: Hermes の Project Local Discovery 等は Git ルートに依存する。スターター展開直後（`.git` 不在）では一部ハーネスでローカル Skills が自動発見されない場合があるため、`git init` 後に動作確認する。
- **管理用 Skills の分離**: `.agents/skills/` の各ファイルは Veteran の管理用。別プロジェクトの作業用 Skills を本リポジトリへ複製しない。
- **`AGENT.md` と `AGENTS.md`**: `AGENT.md` を正本とし、`AGENTS.md` を対応ハーネス向け入口として維持する。
- **実機版の検証**: 上表のローカル保存パス・フック仕様は各ハーネスの公開資料および調査時点の知見に基づく。各フェーズの着手時に、実際に稼働中のハーネス版で読み取り専用のスキーマ確認・自動発見確認を行う。
