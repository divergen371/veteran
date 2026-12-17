# ADR-0004 運用観測と知識の証拠を分ける

状態: Proposed（提案）。本番採用は保留。承認者は Atsushi さんのみ。
- 日付: 2026-12-14

## 背景

てんてんの静的調査の基点は Veteran main `98f5d2f5374959bc9cd52873073cc5151a268b79`。コンパニオンは qverify ADR-0009。共有可能な契約名は「観測相関語彙 v0.1」。ADR-0001 の PostgreSQL（pg-hardened）正本、0002 の不変の証拠と訂正可能な解釈、0003 の Elixir/OTP・Python 非依存・Local-first を引き継ぐ。0003 と `docs/IMPLEMENTATION_BACKLOG.md` には OpenCode 先行の記述が残る。現行の選択は Command Code で、`docs/HARNESS_COMPATIBILITY.md` と実装が対応する。

`mix.exs` は Elixir ~> 1.20 と Ecto SQL、Postgrex、Pgvector、Jason、JSV を使う。`priv/repo/migrations/20261129000001_create_v03_core_schema.exs` は Evidence、Observation、Case、KnowledgeRevision、Decision、Verification、Skill、配布、課題機会の保存構造を定める。`priv/repo/migrations/20261129000002_enable_rls_project_boundaries.exs` は RLS 境界を実装する。DDL の存在だけでは利用機能の完成を示さない。多段ゲート、検索、DuckDB 実験、MCP、複数ハーネス配布は設計・Backlog にある。

## 判断要因

再取込時にも出所、収集許可、消失と再解釈を説明できること。発生・記録時刻、valid time と system time、プロジェクト境界、適用・配布・失効の承認を維持すること。取込が遅い箇所を知るだけなら、別の正本を運用する費用に見合うかを問う。

## 比較した選択肢

| 案 | 実装・依存と保守 | 移植・運用、欠落時の性質 |
|---|---|---|
| 現状維持（基準） | 追加コード・更新対象なし | 現行のローカル環境で完結。処理をまたぐ待ち時間の切り分けは手作業 |
| SDK のみ | 任意の境界 span、属性許可リスト、初期化と終了処理を各言語で保守 | 常駐不要。互換 exporter を交換可能。終了時の未送信分は欠ける |
| SDK と Collector | 設定、配布、更新、容量監視、障害対応が増える | 複数 producer のローカル集約や経路選択を共通化。停止・キューあふれで欠測 |
| 上記と Weaver | 規約、テンプレート、ツールの版と生成差分を開発時に管理 | dev/CI の drift 検出に有効。実行時の配送保証は増えない |

## 提案する判断

本番は現状維持とし、別途承認を得た場合に限り、明示的に有効化する traces-only SDK の最小 PoC を行う。既定の機能は常駐プロセス、ネットワーク、外部バックエンドを必要としない。OTel 型を観測アダプターの外へ公開しない。

| 分類 | 対象と扱い |
|---|---|
| 1 標準で置換 | 現行の取込に同等物はない。今後の汎用相関・転送は Trace Context と OTLP を利用する |
| 2 カスタム計装 | `lib/veteran/ingestion/runner.ex` の取込境界に任意の span。読取と確定のどちらで待つかを測る。件数カウンタは後続候補 |
| 3 組合せ | 出所照合、許可付きインポート、欠測調査、知識評価の診断に span を使い、結論は正本で照合する。ハーネスの安全なネイティブ計装が同等と実証された場合だけ実行時間・診断相関を委ねる |
| 4 維持 | `lib/veteran/ingestion/adapters/command_code.ex` の行カーソル、元オブジェクト ID、URI、SHA-256、時刻、欠落・消失通知を保つ。Runner の receipt、Evidence、vanished tombstone、checkpoint は同一 PostgreSQL トランザクションで確定する。`normalized_event.ex` の Evidence 契約、`noise_filter.ex` の偽エラーノイズ分類は span status に移さない。`lib/veteran/contract_validator.ex` はドメイン JSON Schema と評価 fixture を検査する |
| 5 条件付きで見送り | `database/migrations/0002_timescale_events_optional.sql` の execution_events は任意の SQL 例。運用分析だけなら TASK-18 の TimescaleDB 隔離実験と将来の独自転送を見送れる。ドメイン監査の app.knowledge_events は維持する |

現行 Evidence 取込の削減量はゼロ。他ハーネスのログ解析は構想であり、未実装の TimescaleDB 運用分析が見送りを検討できる対象である。

## 根拠

OTLP 1.12.0 の traces、metrics、logs の転送仕様は Stable。gRPC/HTTP の相互運用性と SDK の成熟度は別で、Erlang/Elixir は traces が Stable、metrics/logs は Development、Rust は traces が Beta、metrics/logs は Stable。実際のハーネス対応は未確認である。[OTLP](https://opentelemetry.io/docs/specs/otlp/)・[言語別状況](https://opentelemetry.io/status/)・[Erlang/Elixir](https://opentelemetry.io/docs/languages/erlang/)・[Rust](https://github.com/open-telemetry/opentelemetry-rust)

ログの時刻・相関と metrics の集計は運用投影に使える。生の実行結果、証拠の完全性や個別判定は集計から復元できない。CI/CD の概要・span は Release Candidate で、個々の項目には Development もある。ローカル実行を CI pipeline と分類するには実際の CI 文脈が必要である。[ログモデル](https://opentelemetry.io/docs/specs/otel/logs/data-model/)・[metrics](https://opentelemetry.io/docs/concepts/signals/metrics/)・[CI/CD](https://opentelemetry.io/docs/specs/semconv/cicd/)

GenAI v0.1.0 の execute_tool は load skill、read skill resource、command を扱い、個別の evaluation.result とともに Development。AI ツールとして呼ばれた場合だけ対応する規約を使う。Skill の読込を観測しても有効性は推定できない。実験・テストケースの RFC #80 は Closed で、#79 の議論も採用済み契約の根拠にはしない。[ツール](https://github.com/open-telemetry/semantic-conventions-genai/blob/v0.1.0/docs/gen-ai/execute-tool.md)・[エージェント](https://github.com/open-telemetry/semantic-conventions-genai/blob/main/docs/gen-ai/gen-ai-agent-spans.md)・[評価イベント](https://github.com/open-telemetry/semantic-conventions-genai/blob/v0.1.0/docs/gen-ai/gen-ai-events.md)・[提案 #80](https://github.com/open-telemetry/semantic-conventions-genai/issues/80)・[議論 #79](https://github.com/open-telemetry/semantic-conventions-genai/issues/79)

## 影響

観測相関語彙 v0.1 は双方の ADR で同じ版を使う。正本側は対象リポジトリ識別子と commit、該当する run、attempt、decision、Evidence の ID を保持し、必要時は policy、evaluator、subject も束縛する。任意の trace_id/span_id は別管理・別バージョンとする。Evidence 発行前の timeout は attempt ID のみ。独立した非同期実行は Span Links、後日の照合は外部索引で結び、既存のハッシュ入力に観測 ID を加えない。伝播した親の文脈は信頼、承認、同一候補を証明しない。[Context 伝播](https://opentelemetry.io/docs/concepts/context-propagation/)・[Span Links](https://opentelemetry.io/docs/specs/otel/trace/api/#link)

語彙の分岐が実害を生んだ段階で、小さな非公開の独立レジストリを共同管理する。Veteran は観測語彙、qverify は検証語彙の変更を担当し、双方がレビューし Atsushi さんが採否を決める。公式名前空間を改変せず、標準化までは自組織の prefix を使う。公開側へ非公開契約を逆輸出しない。

## リスクと軽減策

- 配送は一ホップごとの best effort。送達応答の喪失・再試行で重複し、欠落・順序逆転も起こる。OTLP の部分成功応答を受けた要求は再送しない。Collector 永続キューも容量・保持・再送に限界がある。AlwaysOn 単体や tail sampling は完全性を保証しない。Collector 障害時の観測は unknown、正本の書込・照合失敗は従来どおり fail-closed とする。[OTLP](https://opentelemetry.io/docs/specs/otlp/)・[Collector の耐障害性](https://opentelemetry.io/docs/collector/resiliency/)・[sampling](https://opentelemetry.io/docs/concepts/sampling/)
- trace・logs は許可した属性だけを送る。stdout/stderr、argv、prompt、tool 引数・結果、絶対パス、秘密は既定で除外し、baggage に機密を載せない。送信前に除去し Collector は二段目とする。export する ID の閲覧権限・保持期間・私的識別子の漏洩をレビューし、共有時は必要に応じてスコープ内の不透明 ID を使う。[機密情報の取扱い](https://opentelemetry.io/docs/security/handling-sensitive-data/)
- Canonical Evidence の Veteran への取込は将来、明示許可と、出所・内容・権限を検証済みのローカル経路を要する。OTLP ingest から直接 Evidence を生成しない。

## 移行方針

まず現状維持を基準に、架空 fixture による SDK の短い実験だけを別途提案する。export は正本のトランザクション外に置き、flush に待機上限を設ける。複数 producer の集約・ルーティングが具体的な日常判断に必要になれば Collector を評価し、使う component ごとの安定度と更新費を確認する。規約の drift が実害になるまで Weaver は見送る。導入時も dev/CI の check、generate、live-check に限定し、言語別テンプレートを管理する。全言語の型が自動で得られる前提を置かない。v0.29.0 の v2 破壊的変更を踏まえ版を固定する。[Collector components](https://opentelemetry.io/docs/collector/components/)・[Weaver の利用法](https://github.com/open-telemetry/weaver/blob/v0.29.0/docs/usage.md)・[独自スキーマ](https://github.com/open-telemetry/weaver/blob/v0.29.0/docs/define-your-own-telemetry-schema.md)・[v0.29.0](https://github.com/open-telemetry/weaver/releases/tag/v0.29.0)

## 受入基準

1. 次段の PoC は Collector なしで、計装なしを基準に同じ fixture を実行する。exporter なし・停止・遅延・キュー満杯・意図的欠落・再送について、次を確認する。
   - 同一の正本入力を gate に渡すと、判定と終了コードが基準と一致する。
   - 各試行で Evidence の生成条件、対象への束縛、ハッシュ検証を維持し、同一 attempt で確定する Evidence は最大 1 件とする。独立試行間の照合では、時刻とランダムな attempt UUID は比較用の写しだけで正規化し、保存済み成果の識別子は保持する。
   - 終了待機は上限内に収まり、秘密を模した値は送信前に除去される。
2. 遅延、CPU、メモリ、配布バイナリサイズを観測系から独立して測り、日常のどの不具合を切り分けられたかと併記する。価値が示せない、許容コストを超える、情報を保護できない場合は現状維持へ戻す。
3. Skill 効果を評価する場合は、実験 ID、課題機会の母集団、主要判定を事前登録する。同一モデル・設定・タスク条件で on/off を割り付け、独立した判定者を割付に対してブラインドにする。未着手・離脱・未観測・失敗を区別し、群別欠測率を調べる。分母は課題機会数とし、raw run outcome、確認済み Evidence、資源費用、手直し時間、評価器の版を保存する。観測、因果推定、採用承認は別の段階である。

## 未決事項

PoC 前に、対象とするデバッグ上の問い、許容遅延と flush 上限、再照合索引の閲覧者・保持期間を決める。ハーネスごとの native span 対応と属性除去は未検証。今回の提案には依存追加、計装実装、障害試験や効果の実測を含めない。

## 参考資料

既存判断は ADR-0001 から ADR-0003、評価の母集団は `docs/EVALUATION_PLAN.md`、運用境界は `docs/SECURITY_AND_GOVERNANCE.md` を参照。対応する提案は qverify ADR-0009。外部仕様は各論点に併記した。
