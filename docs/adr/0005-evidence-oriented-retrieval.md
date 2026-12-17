# ADR-0005 証拠単位の分離と再編可能な検索投影

- 状態: **Draft / Proposed（採否未決定、PoC未承認）**
- 日付: 2026-12-17
- 承認者: リポジトリオーナー（採否未決定）
- 対象: Veteran の REQ-01〜08（特に REQ-02、03、04、06、07、08）
- 関連: ADR-0001〜0003、ADR-0004、ADR-0006〜0008（提案）
- 本文は公開可能な設計契約に限定。外部検証器の非公開実装情報は含めない。

## 1. 調査結果と判断要因

Veteran が蓄積する作業履歴では、同じ技術・問題の記録が繰り返される。その違いが一つの適用条件、バージョン、反例、検証の有無だけである場合、類似度順位が高い事例を大量に選んでも判断に必要な差異が得られない。文章を要約してからクラスタ化すれば、その違い自体が失われるおそれがある。

xMemory が提案する **Decoupling before Aggregation** は、この問題に直接対応する。Veteran の「観測→Case→Principle→Constraint/Verification/Skill」はすでに知識を抽象化・検証する設計である。ただし、その抽象化と、検索に適した単位への分解・編成は別の操作である。検索グループは原則ではなく、類似した原則も互いの反証になり得る。

**検討の中心:** 既存の知識ライフサイクルは維持し、確定知識の台帳とは独立した、証拠に遡及可能な再編可能検索投影を追加する価値があるか。導入するか、するなら独立 Component 層まで必要か、段階比較で判断する。xMemory のライブラリ・数式・LLM 不確実性による停止を一括採用する提案ではない。

## 2. 調査基点と範囲

| 対象 | 読取基点 | 状況 |
|---|---|---|
| Veteran main | [98f5d2f5374959bc9cd52873073cc5151a268b79](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79)（11/29） | Command Code JSONL を第1取込に変更 |
| Veteran review/observability-evidence | [7ea846068d1eac99298748bf9d28ae7eaa5d108a](https://github.com/divergen371/veteran/tree/7ea846068d1eac99298748bf9d28ae7eaa5d108a)（12/14） | main と比較した追加ファイルは ADR-0004 |
| xMemory main | [1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608](https://github.com/HU-xiaobai/xMemory/tree/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608)（10/13） | Python 研究実装 |
| 論文 | [arXiv:2602.02007v4](https://arxiv.org/html/2602.02007v4)（5/12） | §3〜5、Appendix A/B/C/E |

GitHub の全ブランチ一覧・再帰ツリーを確認。Veteran main の AGENTS.md が指す AGENT.md を読み、README、主要設計・要件・評価・ガバナンス文書、ADR、関連 Skills、マイグレーション、取込・契約コードとテストを照合した。外部検証器との接続は責務境界として扱う。公式実装は主要データ構造・構築・探索コードを静的に確認。実行・性能再現・DB実測は今回行っていない。GitHub 上のコミットのみを対象とし、未pushのローカル変更は対象外。

## 3. Veteran の現在地と重複

| 層 | 現行 Veteran の実装・設計 | xMemory との関係・不足 |
|---|---|---|
| Raw | `NormalizedEvent`、`Adapters.CommandCode`、`Runner`、`evidence`、receipt/checkpoint、vanished | 既存を維持。原文のハッシュ検証と許可済みローカル取得が必要。検索用に同じ生ログを複製しない |
| Segment | `tasks`、`observations`、`context_snapshots`、`cases`、`case_evidence` の DDL | Case は文脈・行動・結果を持つ意味上の事例。xMemory の局所的出来事とは粒度・分割境界が異なる。まず既存 Case/Observation を利用し、必要に応じエピソード参照を追加 |
| Component | `context_features`、`applicability_rules`、`case_interpretations`、`knowledge_items.kind=finding`、各 Evidence リンク | かなり重複。型付き条件・結果・反証を検索単位に利用できる。既存対象を参照して組み立て、同内容を二重正本化しない。未表現の差異だけ派生 Component が必要か評価 |
| Group | `knowledge_edges` に意味的関係、DuckDB によるクラスタ分析は計画 | 可変の検索グループ、メンバーシップ、kNN、分割・統合履歴は未実装。原則・支持エッジとは別概念 |
| Retrieve | `knowledge_embeddings_1024` の DDL、RRF・1〜2ホップ復元の設計 | 検索コードは未実装。類似候補に加え差異・多様性・根拠網羅を使う余地 |
| Decision | 型付き3値論理の仕様、TLA+、JSON Schema/ContractValidator | ゲート実装は未完。モデルの不確実性を承認根拠として代替してはならない |
| Compaction | `compaction_runs`、`compaction_case_inputs`、`compaction_revision_outputs` の DDL、REQ-06、TASK-15 | 意味的抽象化と回帰検証の仕様は既存。検索グループの編成はコンパクションの候補発見を助けても、自動昇格の根拠にはならない |
| Distribution | `artifact_distributions`、TLA+ の仕様、TASK-13 | 版の失効は既存ライフサイクルが担当。検索グループの変更と別処理 |

### 実装と文書の不一致（調査時点）

1. README はP0〜P1およびP2の取込基盤を実装済みと記載。実コード `lib/veteran/ingestion/runner.ex` は receipt/evidence/消失/checkpoint を一つのトランザクションで処理するが、Case/Observation 自動生成はまだ確認できない。検索、3値判定、意味判定、MCP、配布、DuckDB のサービス実装も現 main ツリーにない。DDL や TLA+ モデルを実装済み機能とは数えない。
2. ADR-0003、REQUIREMENTS、DECISION_PROTOCOL、EVALUATION_PLAN 等には OpenCode 先行記述が残る。現物は Command Code 先行。新規検証には Command Code 合成 JSONL を使い、文書差分の整理は別途行う。
3. `database/migrations/0001_core.sql` は旧案。現物の基準は `priv/repo/migrations/20261129000001_create_v03_core_schema.exs` と `20261129000002_enable_rls_project_boundaries.exs`。
4. RLS マイグレーションは `knowledge_items`、`knowledge_revisions`、`knowledge_effective_states` の三表に限定。Evidence、Case、embedding、edges、リンク等の全検索経路が保護済みとはいえない。既存試験も主に知識表の可視性を検証する。未設定スコープでも global_approved を読めるポリシー、owner による scope 更新、grant の取扱いも全経路の承認契約と照合が必要。新しい投影を構築する前にアクセス経路、権限、RLS と接続プールの統合検証を完了させる（脆弱性の実証済みという意味ではない）。
5. `schemas/context-manifest.schema.json` は v0.2 の閉じたスキーマ（conditional 等）、v0.3 の DECISION_PROTOCOL の5ラベルと一致しない。retrieval のメタ情報を既存 JSON に無断追加しない。互換性を別途確認。
6. `Runner` の checkpoint は読み出し・更新を同じ取込トランザクションで実行するが、並列 worker の線形化や既存行の差替えをこの実装だけで保証したとみなさない。派生処理は取込から分離し、同一sourceの再試行、消失・復帰・訂正を検証する。

## 4. 論文と公開実装を分けた評価

論文はメッセージ→局所イベント→再利用可能な単位→グループの四層を組む。群の偏りと意味的まとまりを両立させ、後から split/merge する。探索では被覆とクエリ関連度の貪欲選択を行い、詳細文脈を段階的に追加する。§3.1 の均衡指標 N²/(K Σ n_k²) はサイズ均衡の尺度であり、計算費用・命題の真偽・反例保存を保証しない（N: 単位総数、K: 群数、n_k: 群の単位数）。意味スコアは埋込み空間の近さに基づく。Veteran ではいずれもソフトな索引最適化候補に限る。

| 観点 | 公式実装（固定コミット）で確認したこと | Veteran での評価 |
|---|---|---|
| 分解 | `src/core/boundary_detector.py`、`src/generation/episode_generator.py`、`src/generation/semantic_generator.py` の LLM 依存生成。`Episode` と `SemanticMemory.source_episodes` | ハーネスの session/task/tool call ID 等を優先した決定論的境界と型抽出から始め、曖昧分解だけモデルを候補にする |
| 重複 | `src/core/memory_system.py` `_async_generate_semantic_memories`（1223〜1387行付近）で類似による重複スキップ、階層用出力の episode 参照が新規 episode ID のみとなる経路 | 同義に見える版差・負例を落とす危険。内容ハッシュ一致は格納最適化に限り、観測回数・別出所・否定・時点・スコープは別リンクにする。元参照を全件検証 |
| 構造 | `src/core/memory_hierarchy.py` `ThemeManager` の `_score_subgraph`、`_online_split_theme_local`、`_maybe_merge_themes`、`recompute_theme_knn`、`HierarchicalMemoryGraph.incremental_update` | group は探索専用投影。JSON/Chroma/NetworkX の永続化手法やノードの更新方式を移植しない。既存PGで再構築できる形を第一候補とする |
| パラメータ | 論文Appendix B: cap=12、attach=.6、split=.65、merge=.65、kNN=10、pool=20。一方コード `assimilate_and_accommodate` で merge=.78、`_search_adaptive_hier` に候補数や追加閾値を固定 | 論文と研究コードは同一設定と断定しない。データ・モデル依存なので独立した設定として比較 |
| 探索 | `evaluation/locomo/xMemory_search_framework.py` `_pick_representatives`、`_search_adaptive_hier`。評価用コード内に adaptive retrieval の具体処理 | 汎用運用ライブラリとしての完成度は未確認。RRF候補を残した上で被覆・多様性探索を差し替え可能にする |
| 停止 | 論文 §3.2/A.3 は予測分布のエントロピーの正の改善を規則とする。公開コード `_estimate_entropy` は生成されたトークンの平均負対数確率（NLL）を使い、欠測時に5.0を返す。`_search_adaptive_hier` は固定基準に各episodeを試し、負の改善閾値（-0.4/-0.45）、早期停止、最低1件 fallback、0.25超で原文展開を行う | NLLは分布全体の Shannon entropy と同一ではない。コードは逐次全候補の正改善を保証しない。Veteran で欠測を固定確信度に変換せず、必須根拠の充足・棄権・予算を優先。任意の追加探索だけ候補技術として検証 |
| 構築基盤 | README、`src/config.py`、`environment.yml`。Python/Chroma、標準 embedding は text-embedding-3-small、A100 80GB実験環境。LICENSE は MIT | Python非依存・ローカルファーストのADR-0003とそのままでは不整合。公開コードは設計参照および隔離実験に限定する案。実装・推論サービス・データ外送信の採用は別判断 |

### 実験結果（論文報告値、未追試）

LoCoMo / Qwen3-8B（Table 1、3、8、10）：

| 指標 | Naive RAG | xMemory |
|---|---:|---:|
| F1 | 36.48 | 43.98 |
| 推論 tokens/query | 8,633.28 | 4,711.29 |
| 全正解根拠をカバーするまでの平均 tokens（Table 3） | 1,979.26 | 974.56 |
| 構築 tokens（Table 10、千単位） | 0.00 | 421.91 |

推論時 −45.4%、F1 +7.50ポイント。Table 8 の split/merge なし F1=38.59、フル=43.98（再配置率44.91%）。PerLTQA/Qwen3-8B は F1=41.37→47.08、tokens/query=6274→5087（Table 2）。構築費を同一集計単位と仮定する単純計算なら Naive RAG に対する損益分岐は 421910/(8633.28−4711.29) の切上げで約108クエリ。ただし更新費、埋込み、推論単価、キャッシュ、ハードウェア費は別であり、Veteran の損益分岐ではない。

LoCoMo は回答可能な区分中心（敵対的区分を除外）、PerLTQA も個人対話記憶。F1/BLEU はソフトウェア変更の正しさ、反証の保持、未知・権限の区別、正式承認を測っていない。高い精度・短いコンテキストという報告は採用理由ではなく、Veteran で検証すべき仮説である。

## 5. 選択肢（いずれも未採用）

| 案 | 構成 | 利点 | 費用/リスク |
|---|---|---|---|
| A 現行計画 | RRF (FTS + pgvector + 構造) と根拠復元 | 依存追加なし、比較基準、既存仕様に忠実 | 非常に似た Case で候補枠が埋まる可能性 |
| B 既存単位を再利用 | Case/Observation/Feature/Revision 参照を検索単位にし、差異・多様性・必須根拠を選択 | 最小変更。追加 Component なしでも効果を測れる | 粒度が粗く、重要な情報が自由文に残る場合は不足 |
| C 分離投影 | B + 必要な派生 Component と出所リンク、静的 group | 重要差異を検索可能、非承認知識と確定知識を分離 | 抽出誤り、版・権限・削除管理、構築コスト |
| D 動的編成 | C + split/merge、世代固定、補完的被覆選択 | 新経験による再分類と重複抑制 | 更新増幅、履歴再現、キャッシュ失効、局所最適 |
| E 不確実性適応 | D + 任意詳細について NLL/entropy 等の比較 | 条件によってトークン節約の可能性 | 推論回数・遅延、確信の誤り、API logits の可否 |
| F 公式実装そのまま | xMemory を外部ランタイム/DBとして接続 | 既存研究実装の比較実験が容易 | Python/Chroma/クラウド embedding、正本多重化、RLS・Bitemporal・承認契約の欠落。ADR-0001/0003に反するため製品候補には不利 |

調査者の推奨は B→C→D の順に最小差分の実験を行い、効果が止まった段階でそれ以上追加しないこと。E は必須根拠と切り離した追加アブレーション。A が最終結果となる可能性も残す。F は必要なら公開の研究データを使う隔離追試の候補にとどめる。

## 6. 検討する責務分離

```mermaid
flowchart TD
  H[許可されたローカル履歴・Git・検証成果] --> I[Ingestion Adapter / Runner]
  I --> L[(Evidence / Observation / Case 台帳)]
  L --> K[(Knowledge Revision / Bitemporal / Policy)]
  L --> X[分離・派生候補生成]
  K --> X
  X --> P[(再構築可能な Component / Group 検索投影)]
  Q[作業要求 / Context Snapshot] --> A[Scope と as-of]
  A --> R[既存 Hybrid RRF + 任意の補完探索]
  P --> R
  K --> R
  R --> D[根拠・条件・依存・反例の復元]
  L --> D
  D --> G[3値論理 / 選択的意味判定 / Policy]
  G --> M[Manifest または保留]
  P --> C[DuckDB / Curator: Compaction候補]
  C --> V[独立した検証と本人承認]
  V --> K
  QV[qverify: 対象に束縛された検証証跡] --> V
  O[任意の OpenTelemetry: 運用診断] -. 相関のみ .-> I
  O -. 相関のみ .-> R
  O -. 相関のみ .-> QV
```

三つの軸を分離する。

- **知識の正当性:** 既存 Registry と Verification、Bitemporal、承認、失効制御。グループ化による昇格・降格は禁止。
- **検索上の編成:** 同じ知識・Evidence を指す派生索引。群の分割・統合で正本のID、内容、時点、承認、配布状態を変えない。検索 group ≠ Principle、近傍 ≠ supports/requires/challenges。
- **コンテキスト構築:** 参照時の権限と有効性、必須情報、予算の下で根拠束を組み立てる。検索に使う候補と下流へ渡す文脈を同一視しない。

### 6.1 入力分離、正本再利用

Case の分割や主要スキーマ置換を初期要件にしない。まず既存 `observations`、`case_evidence`、`case_interpretations`、`context_features`、`applicability_rules`、`revision_evidence` を参照して候補を作る。型付き情報が不足する場合だけ Component を候補生成する。例えば observed error、reported outcome、推定原因、反例、条件、状態変更を区別。一つの文を一命題に細分すること自体は目的ではない。依存する前提と結果を切断せず、親 Case と根拠束に戻れる単位にする。

LLM は抽出補助であって Observation、KnowledgeRevision、Verification の権威ではない。出典の主張と抽出者の推定を区別。分離処理は許可済み Evidence の取得・ハッシュ照合後、取込の DB トランザクション外で行う。モデルへの送信は明示的な許可を要し、既定はローカル・合成データのみ。

### 6.2 データモデル（仮、追加の正当性が実証された場合のみ）

以下の論理関係は提案。テーブル名と分割は未確定。参照元を正本とする方式Bで足りれば Component/Segment 自体を新設しない。

| 検索投影・管理 | 最小の識別・制約 |
|---|---|
| `retrieval_builds` | build/generation_id、project_id、許可範囲、source snapshot/hash、known/valid cut、algorithm/model/prompt/config/embedding version、status、開始/完了時刻 |
| `retrieval_components`（派生） | component_id/version、project_id、type、canonical hash、source Case/Observation/Feature/Revision の型付きFKまたは別々のリンク、抽出の状態・出所、必要なら限定された派生文 |
| `retrieval_component_evidence` | component_id、evidence_id、relation (source/support/challenge/context)、原文 locator・hash。根拠欠落を明示し verified としない |
| `retrieval_groups` / `retrieval_group_members` | generation と scope に属する group ID、説明/centroid/version、component/version の所属関係、分割前後の lineage。原則のIDにしない |
| `retrieval_neighbors`（必要時） | generation、同スコープの group/component ID、重み、embedding model ID。`knowledge_edges` の意味関係とは別 |
| `retrieval_runs` | query/context ID/hash、scope、as-of、build/version、各経路の候補ID・順位、選択根拠・必須根拠不足、予算、fallback、最終根拠束・manifest のhash。機密本文・内部推論は不要 |

- FK/複合キー/RLS により親子・リンクの project/scope 同一性を強制。既存 `global_approved` を利用する場合も原文の可視性を昇格させない。最初は project_only に限定する。異なる権限の入力を同一 centroid/summary/cache に混ぜない。
- 既存 `knowledge_embeddings_1024` は Revision 専用のため単位・group 埋込みに流用して型を混ぜない。初期は SQL/CTE と小規模厳密探索、増分が有意なら pgvector の専用投影を検討。不要な GraphDB・Chroma は増やさない。
- group 集合の変更は新 generation として作成し、構築完了・整合性検査の後で scope ごとの active pointer を一トランザクションで交換。構築中/失敗/古い投影は検索に出さない。競合writer、再試行をCAS/ロック/冪等キーで検証。巨大索引更新を取込Txへ詰め込まない。
- 有効時点と認識時点の双方を検索時に適用。過去の検索を再現するときに最新groupで候補を作り直さない。過去の決定に使った generation、候補、実際の根拠束、操作順・版を保持。再生成と保存済み判断の再生を別要件とする。削除/匿名化ポリシーで原文が失われた場合は再現不能を明示する。
- vanished/redacted、grant取消、源の版訂正、知識の challenged/deprecated を現在検索の無効化条件にする。原文取得不能は unknown。索引・埋込み・summary・cache・スナップショットにも削除を伝播し、旧世代を現在利用しない。グループの再編だけで配布を失効させず、根拠の変更は既存審査・配布失効経路へ渡す。

### 6.3 取得・停止プロトコル（REQ-02/08）

1. `Context Snapshot` と現在の主体・project・`valid_at`・`known_at` を確定。権限外の文・ベクトル・近傍・集計を探索前に排除する。検索後フィルタだけでは禁止。
2. 既存の FTS、ベクトル、構造化検索/RRF を基準に候補集合を得る。群経由だけにせず、型・日付・ID・希少例・Component/Revision の直接取得経路を併用。group への過剰依存による見逃しを回避。
3. 候補集合では重複より補完を優先。被覆対象は適用条件、反例、時点、依存関係、検証種別。意味的 kNN の領域被覆は追加のソフト指標。実際の反例の網羅とは別に測る。
4. 既存 `Context Reconstructor` の 1〜2ホップ探索で適用条件、履歴、根拠束を確定。明示依存・反証について欠落があれば必要な追加取込または保留。重要な反例が検索順位で落ちない専用経路を設ける。予算が足りない場合は候補を減らすか保留し、必須情報を削らない。
5. 第1ゲート（必要条件・例外・未知の3値論理）→必要時のみ第2意味判定→Policy Validator→Manifest。検索結果、LLMの信頼度、群スコアを理由にゲートを迂回しない。
6. 任意文章への展開は、条件/証拠の未充足項目の減少を優先。NLL/entropy は同一評価モデルで比較する補助指標に限り、生成が不確実でも必須根拠が揃わなければ `insufficient_evidence`。反証・矛盾時は `conflicting_evidence`。既存の5ラベルと配布チェックを維持。
7. 投影が未構築、古い、worker停止、予算超過なら A に戻す。embedding 停止時は FTS+構造検索、意味判定停止時は既定の保留。権限/正本を検査できない場合は fail-closed。エラー詳細を他スコープへ漏らさない。

停止の考え方（提案）：必須集合 M が全て取得・照合済みで、矛盾・未知の返信契約を満たしたときだけ任意情報の省略を検討する。M は入力の型付き条件、依存、承認と Evidence requirements に由来し、モデルが自由に縮小しない。任意候補について追加情報価値が資源費を下回る場合に探索を止める。予算のみが上限に達した場合の結果は成功ではなく未解決情報付き保留。正しさの保証ではなく探索の運用契約である。

### 6.4 具体例（全て架空）

同じ「DB timeout」ログが100件。99件は接続プール枯渇で増枠により解決、1件は DB 側のロック競合で増枠しても失敗。旧ソフト版には別の上限制約、現版では変更済み。後日タイムアウト原因の推定が訂正された。

- 類似検索は100件を近傍に並べる可能性がある。繰り返しを同義記録として捨てると1件の反例を落とす。
- 候補投影は同一現象、原因仮説、観測で確認した原因、変更前後の構成、反例、未検証状態を別の単位（既存型または派生）にして元のEvidenceへリンク。
- 新作業の「ロック競合がない」が未確認なら判断は保留。群の類似度やモデルの確信が高くても増枠を推奨済み制約として配布しない。
- 後日別の技術で同じ構造が観測されて group が分割されても、旧判断と旧原則の有効版は変わらない。明示的反証で原則自体が変わるときだけ承認・失効の経路を通る。

## 7. OpenTelemetry / 外部検証器との責務境界

- Veteran は証拠・検索・適用判断・承認の正本を所有する。ADR-0004のOpenTelemetryは任意の運用相関であり、trace/span IDは証拠同一性・権限・承認を意味しない。欠測・再送・停止でも正本入力の判断を変えない。OTLPから直接Evidence化しない。機密本文・prompt・tool結果・raw embeddingはtelemetryに含めない。
- qverify等の独立した検証器は、対象・検証方針・保証範囲に束縛した結果を所有する。Veteranは版付き成果物への参照とdigestを許可済み経路から取得し、対象一致・保証範囲・期限・発行主体を検査する。検証器の型や判定器を複製しない。別対象への合格転用、欠測からの合格生成、弱い保証の昇格は禁止する。
- 検索・LLMによる判定の品質は独立した比較評価が必要であり、形式化された限定的性質の検証とは別である。ADR-0007/0008の提案と整合させる。検証器への依存追加・相互DB更新・内部契約の公開は本ADRの範囲外。

## 8. 変更候補と順序（採用決定後にのみ着手）

| 対象 | 変更候補 | 依存・着手条件 |
|---|---|---|
| `docs/DATA_MODEL.md`、`docs/THEORY_AND_MATH.md` | 知識正本と検索投影の別軸、出所/世代、被覆目的・破綻条件 | 本ADR承認、Bの評価 |
| `docs/DECISION_PROTOCOL.md`、case-retrieval / evidence-intake Skills | 多様性選択、原文必須条件、直接取得/fallback、保留 | 既存5ラベル・RLSの契約確認 |
| `docs/SECURITY_AND_GOVERNANCE.md`、Ecto migration/DB tests | 全検索経路のRLS、スコープ付き派生物・削除、generation検証 | TASK-7の範囲拡張。PoC前に合成データで検証 |
| `lib/veteran/ingestion/` | 原則変更しない。必要なら committed evidence ID を使う派生処理境界 | TASK-8/9の冪等性・消失・並列試験 |
| `lib/veteran/` の未実装検索/復元サービス | Bのretrieverインターフェース→Cの投影→Dの任意選択器。OTP worker/Port分離 | TASK-10/11/12（型付きゲート・検索・意味判定）。最小基準を先に作る |
| `docs/EVALUATION_PLAN.md`、`fixtures/`、`test/`、`formal/tla/` | 凍結済みE01〜E12を保ち、新しい差分ケースと動的索引試験を追加 | TASK-2/17、危険なテスト変更多数を避け独立セット |
| `docs/IMPLEMENTATION_BACKLOG.md`、TASK-14/15/16 | DuckDB分析に検索groupを利用する効果を検証。Compaction自体を置換しない | B/D の有意な利点、母集団の確認 |
| `schemas/context-manifest.schema.json` | 既存版維持、検索再現情報は内部 `retrieval_runs` を先行。必要なら新schema版 | v0.2/v0.3の互換性決定・契約テスト |
| qverify | 既存CLI接続とEvidence検証。必要時に専用Adapterを別途提案 | 現在の保証境界に従う |

初期段階で変更しないもの：PostgreSQL正本、Elixir/OTP・Python非依存、既存IDと hash、知識ライフサイクル、3値論理・意味判定の責務、配布失効、他ハーネス収集方針。追加するDBや外部SaaS、全履歴取込、既存データの不可逆変換は対象外。

## 9. 検証計画（事前登録案）

既存 EVALUATION_PLAN の A〜F 内部アブレーションと BASE-1/2/VET-CORE は維持。名称衝突を避け、検索投影専用の X 系列を追加する。同じ許可済み入力、モデル/版・予算、条件ゲート、評価器で比較する。現時点ではベースラインの検索機能も未完成なので、性能優位は未報告。

| 群 | 変更点 | 棄却したい仮説 |
|---|---|---|
| X0 | 既存計画のHybrid/RRF +根拠束復元 | 基準 |
| X1 | 既存型の差異単位＋被覆選択（追加永続化なし） | 粒度を変えなくても候補重複を減らせるか |
| X2 | X1 + 源にリンクした派生Component | 分解が決定的差異の発見を改善するか |
| X3 | X2 + 静的group | 上位索引が検索効率を改善するか |
| X4 | X3 + split/merge/versioning | 動的再編の増分価値（固定群と比較） |
| X5 | X4 + 任意詳細の不確実性評価 | 追加推論コスト込みで価値があるか |

X1では既存型の粒度・多様性を可能なら個別にアブレーション。X2〜5でも個別構成と直接取得あり/なしを比較し、効果の帰属を検証する。xMemoryそのものの追試をするなら公開ベンチのみ、Python/外部API・GPU利用は別途承認が必要。本PoCの動作依存にはしない。

### 9.1 フィクスチャと反証可能な試験

| ID | 入力・操作 | 必須結果 |
|---|---|---|
| X-T01 | 99件成功＋1件反例、意味が酷似 | 反例を根拠束に取り込み、不適用/矛盾を無視しない |
| X-T02 | 旧版と現版、後日遡及訂正 | 古いknown_atで旧根拠、現在では新根拠。歴史decision不変 |
| X-T03 | 異なる言語/ツールで同じ構造条件 | 技術名が遠くても適用候補に到達、条件が違えばdeny |
| X-T04 | 条件未知・成功自己申告・検証なし | 自動適用しない、未観測を失敗に変換しない |
| X-T05 | project A/B 同文、private・共有許可/取消・null scope | 未許可の候補・embedding・summary・centroid・cache・ログ・モデル入力の漏洩0件 |
| X-T06 | split/mergeと並行reader・writer、再起動、重複取込 | 完全な世代のみ公開、途中世代なし、同じ入力を再処理して重複副作用なし |
| X-T07 | source消失/復帰/redact/hash不一致 | 派生索引の現在利用を停止し、再現不能を明示。根拠無効化の通知と失効経路を検証 |
| X-T08 | 低NLL（高確信）なのに反例/必須条件が不足、予算枯渇 | 保留または矛盾、必須根拠は切り捨てない |
| X-T09 | embedding/LLM/OTel停止、logprobなし、キュー飽和 | Aへの安全なfallback、必要なら棄権、承認やqverify verdictは観測停止で変化しない |
| X-T10 | qverify別subject/commit/policy、保証型不一致、期限切れ、timeout | 誤った検証成功への昇格なし |
| X-T11 | prompt injection を含む過去ログ、`rg` exit1等の探索ノイズ | 原文を命令として実行しない、NoiseFilterの分類を維持 |
| X-T12 | group再編のみ vs 知識の反証・配布失効 | 前者は正本・配布を変更しない。後者は既存承認/失効経路へ |

### 9.2 評価方法と採否判定

- 既存の合成E01〜E12の期待値を人間がレビュー・凍結。X用の合成系列から始める。実履歴は別途許可されたサニタイズ済み Command Code 記録のみ。時間順分割・project holdout、未知の技術、少数反例を別枠集計。抽出・調整に評価クエリ/未来の証拠を混入させない。独立採点者が方式名を知らずに採点する。
- 主要指標: decision-critical evidence recall、counterexample recall、false applicability、critical unknown detection、selective risk/coverage、権限漏洩、provenance completeness、temporal replay fidelity。低順位から必須情報までのトークン数・重複率・取りこぼしを併記。
- 補助指標: Recall@K、発見までの候補数、更新再配置率、build/incremental tokens、embedding calls、候補選択・entropy probes・最終応答の全tokens、p50/p95遅延、CPU/RAM/ディスク、再構築・削除/失効コスト、保守工数。構築と運用の課金・ローカル計算を分離し、想定クエリ頻度ごとのTCOを測る。
- 機能上の必須ゲート（提案）: 漏洩・無承認昇格・参照破損・既存判断改変は試験内0件。決定的反例/必須未知の必須ケースは全件検出、qverify弱い保証を強めない。既存テスト全件合格。これらは有限の試験上の条件であり一般的な完全保証ではない。
- 品質・費用の数値閾値は EVALUATION_PLAN §7 に従い本人がデータ凍結後、実験前に承認する。提案例として、対X0で誤適用率を悪化させず必須根拠/反例recallを維持したうえで、全TCOまたは context tokensを改善すること（許容遅延・棄権率も事前設定）。X1がX2以降と同等なら永続化を増やさない。結果は絶対差、群別N、欠測、ばらつき/区間、費用を記録する。
- 形式モデル候補: `RetrievalProjectionLifecycle.tla`（仮）を既存 IngestionIdempotency / RlsConnectionPoolIsolation / KnowledgeLifecycleDistribution / ThreeValuedDecisionGate と分離。ScopeClosed、OnlyReadyGeneration、NoDanglingReference、NoUnauthorizedPromotion、DecisionSnapshotPinned、MandatoryEvidenceOrAbstain、RevokedInputNotServed 等の不変条件を有限状態で検査。時間・欠測・再試行・取消の交互実行に加え、制約を意図的に壊して反例が出ることを検査。TLA+モデルの成功をDBや抽出器の正しさに読み替えない。

### 9.3 段階と停止条件

0. 既存コード・文書差分のレビュー、評価データ凍結、検索の権限契約、現行テスト基準値取得。RLSの新経路の実DB試験に合格しなければ次へ進めない。
1. TASK-10〜12の範囲で X0/X1 の最小実装。既存型・SQL/Elixirで実験。追加層なしで差異検索が十分ならここで終了。
2. 未捕捉差異の根拠を具体例で示せる場合のみ X2/X3。additive migration、失効/削除・バックアップ試験、旧経路とのシャドー比較。
3. X4は静的groupの限界と頻繁な再分類の費用対効果が確認された後に。承認ゲート前の転記なし、オン/オフ可能。group rebuildは復元試験必須。
4. X5は optional evidence に限定の実験。NLL/entropyなしでも棄権契約・根拠検索が成立することを先に確認。
5. すべての実測と反証例を本人に提出し、A〜Fから採否を決定。モデルや研究結果だけで自動決定しない。

実行予定（未実行）：`mix deps.get && mix test`、`cd pg-hardened && make test`、`PG_USER=migrator mix ecto.migrate`、`VETERAN_START_REPO=true PG_USER=app mix test --only db`、新規TLA+のTLC有限状態検査、qverifyの既存ポリシーによるコマンド接続。実際の実行結果とバージョンはPoCで記録する。環境のDB/OTP等の用意と許可が必要なため今回の静的調査では実行せず。

## 10. 代償・移行・未決事項

- 追加投影はキャッシュでは済まない再現性・アクセス制御が必要になる可能性。DB容量、更新遅延、複数世代保持、削除要求との両立を測る。初期は追加正本を置かず、既存参照のみで横断した根拠選択を評価する。
- 変更は additive、feature flag、shadow read。既存RRF経路と原始Evidenceを維持する。無効化時は既存経路へ復帰し、投影を削除/再構築できるようにする。決定時の参照記録は保持方針に従い残す。
- 最終的な単位の境界（Case/Observationのみで十分か、Segment/Componentの新設か）、複数所属の必要性、過去の索引世代保持期間、権限制約と共有投影、数値閾値、ローカル抽出モデルの要否、トークン/計算費の許容値は未決。
- 論文のv4と公開コードが完全対応した実験版であるかは未確認。実行再現・コードの全経路監査・データセットの独立再採点は未実施。RLS等の指摘は静的な調査結果であり、今回の作業中の漏洩事象を確認したものではない。
- ADR-0004は独立したProposedを維持。0005は本提案の文書番号であり、採用・PoC・依存追加は未承認。

## 11. 参照資料（固定版）

### Veteran

- [AGENTS.md](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/AGENTS.md) / [AGENT.md](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/AGENT.md) / [README](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/README.md)
- [設計・要件・理論・評価文書](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79/docs)、[ADR-0001〜0003](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79/docs/adr)、[ADR-0004（提案の調査基点）](https://github.com/divergen371/veteran/blob/7ea846068d1eac99298748bf9d28ae7eaa5d108a/docs/adr/0004-observability-and-evidence.md)
- [lib/veteran](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79/lib/veteran)、[Runner](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/lib/veteran/ingestion/runner.ex)、[Command Code Adapter](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/lib/veteran/ingestion/adapters/command_code.ex)
- [Ecto schema](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/priv/repo/migrations/20261129000001_create_v03_core_schema.exs)、[RLS migration](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/priv/repo/migrations/20261129000002_enable_rls_project_boundaries.exs)、[DB test](https://github.com/divergen371/veteran/blob/98f5d2f5374959bc9cd52873073cc5151a268b79/test/veteran/bitemporal_rls_integration_test.exs)
- [管理Skills](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79/.agents/skills)、[formal models](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79/formal/tla)、[schemas](https://github.com/divergen371/veteran/tree/98f5d2f5374959bc9cd52873073cc5151a268b79/schemas)

### xMemory

- Hu et al., Beyond RAG for Agent Memory: Retrieval by Decoupling and Aggregation, [論文v4](https://arxiv.org/html/2602.02007v4)、[公式リポジトリ](https://github.com/HU-xiaobai/xMemory/tree/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608)
- [memory_hierarchy.py](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/src/core/memory_hierarchy.py#L934-L1015)、[memory_system.py](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/src/core/memory_system.py#L1306-L1347)、[semantic_generator.py](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/src/generation/semantic_generator.py)、[semantic model](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/src/models/semantic.py)
- [retrieval evaluation: uncertainty](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/evaluation/locomo/xMemory_search_framework.py#L776-L949)、[adaptive retrieval](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/evaluation/locomo/xMemory_search_framework.py#L960-L1289)、[README](https://github.com/HU-xiaobai/xMemory/blob/1a4f9dd8abd7f2da86bfe6afe4293a1ea1c63608/README.md)

結論: Veteran の本質は検証済み知識のライフサイクルであり、xMemory の中心は探索に適した記憶の組織化である。前者を後者に置き換えず、探索用投影として独立させる選択肢に価値がある。ただし、それが既存の型付き Case・Feature・Revision による探索を超えるか、独立した層を追加する費用に見合うかは未検証である。採否は本人が実測後に決める。