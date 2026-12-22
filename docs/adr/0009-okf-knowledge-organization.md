# ADR-0009 — OKFによる知識交換と図書館情報学に基づく知識組織化を検討する

- 状態: **Proposed（採否未決定、PoC未承認）**
- 日付: 2026-12-23
- 承認者: リポジトリオーナー
- 関連: REQ-01〜08、ADR-0001〜0008（特に0001、0002、0005、0007）
- 調査基点: Veteran main `745478d5068cab8f711bb1cf390f7ca1920491f2`。GitHub上の文書・既存ADRを確認。実行・性能測定、未push変更の確認は行っていない。

## 背景と判断要因

Veteranはエージェントの作業経験をCase、Principle、Constraint/Verification/Skillへ編纂し、証拠・反例・適用条件を復元する知識基盤である。現行ADR-0001はPostgreSQL（pg-hardened）をRegistryの唯一の正本と定める。Bitemporal、行レベルセキュリティ（RLS）、型付き適用条件、承認・配布失効、追記イベントにはこの設計上の理由がある。実装済みの取込、Ectoスキーマ、3値論理ゲート、形式モデルを捨てることを前提としない。RLSが全経路で完成したとの前提も置かない（ADR-0005の指摘参照）。

一方、知識の表現形式とその管理・検索・判定の実装を独立させると、特定ハーネスやDBに依存せず、長期に知識を読める可能性がある。複数エージェントが知識を生産する環境では、検索速度だけでなく、同一概念の同定、版と出典の識別、分類、選択、訂正、保存・廃棄が課題になる。ここには図書館情報学（LIS）、知識組織化（KO/KOS）、書誌・典拠管理、アーカイブズ学・記録管理の既存知見を適用できる可能性がある。

着想となった2026-12-19〜21の公開投稿では、OKF Markdown + Gitを正本、SQLite FTS5を再構築可能な索引とし、編纂知識と活動エピソードを分けていた。投稿は設計上の着想であり、Veteranの要求を満たすことや性能を立証するものではない。本ADRはその実装の複製ではなく、独立した比較検討である。

## OKF v0.3 の範囲とギャップ

[Open Knowledge Format v0.3](https://github.com/open-knowledge-format/open-knowledge-format/blob/main/SPEC.md) はMarkdown + YAMLのディレクトリ型交換仕様。concept IDはbundle内の相対パスに由来し、`type`が必須。出典、生成・確認主体と時刻、鮮度・ライフサイクル、計算のattestation、拡張規約を定義する。特に§5、§6、§7、§10〜12を参照。v1.0以前はminor版で破壊的変更があり得るため、検証時の仕様版・取得コミットを記録する。

| 領域 | OKFで利用できるもの | Veteran固有の保証・拡張候補 |
|---|---|---|
| 識別 | concept path、type、resource | 移動しても変わらない item/revision ID、bundle identity、digest |
| 来歴 | sources、generated、verified、actor | Evidenceの原本hash、producer/版、観測と解釈、根拠/反証の関係 |
| 信頼 | 現行verification eventから算出するtrust tier | derivation、support、独立検証、承認を別軸に保つ。human-reviewedはpromotedではない |
| 時間・状態 | status、stale_after、superseded_by | valid/systemの2時点、異議・反証・配布失効、旧状態の再生 |
| 関係 | 方向付き非型付きリンク、path field | 型付きRevision edge、FK、導出系譜、条件。v0.3 §12.2では型付き関係は未標準化 |
| 検証 | Attested Computationの記述 | qverify等の結果の対象digest・保証範囲・期限と独立承認。実行・attester隔離は別責務 |
| 認可 | 交換フォーマットの範囲外 | project scope、権限強制、削除・保持、配布取消 |

OKFの妥当な構文、リンク、trust tierは真実性や適用可能性の保証ではない。actorの自己申告を認証・承認とみなさない。OKF仕様の拡張キーは名前空間 `x-` を利用し、Veteran独自約束と標準部分を区別する。未知の拡張を読み飛ばせてもVeteranとして不可欠な意味が失われる場合は、適用せず保留する。

## 比較案（採否未決定）

| 案 | 正本と責務 | 利点 | 制約 |
|---|---|---|---|
| A 現行 | PG Registry + Evidence Lake | 現行資産・制約を維持 | 独自表現に依存、交換とオフライン閲覧の手間 |
| B OKF交換・投影 | PG正本。認可済みsnapshotからOKFを生成、外部OKFは提案として取込 | 可搬・検査可能、既存制約を生かす、小さな変更 | 意味の往復検証、投影の鮮度・認可が必要 |
| C OKF正本化 | Markdown/Gitを知識正本、PGまたはSQLite/FTS5を派生索引にする | DBに依存しない知識保持、差分可視化 | 競合、認証、履歴削除、時点整合、RLS相当、複数対象の原子的状態更新、失効の再構成が必要 |

**提案:** Aを対照、Bを最初の比較候補、Cを独立した隔離実験候補にする。BではPGとOKFの二重正本・双方向自動同期を禁止。OKFを取り込んでもRegistryの知識状態を直接変更しない。Cを選ぶ場合はADR-0001を明示的に改訂・置換する別判断が必要。Gitは版管理であり、それ自体がBitemporalや認可・トランザクションを保証するわけではない。

## 知識組織化の設計原理

情報を保存する操作と、情報を知識として組織化する操作を区別する。Veteranを単なるagent memoryではなく、エージェントと人間が共同利用する編纂・目録・検索・適用判定の基盤として捉える。次の領域を理論的な比較基準にする。標準をまとめて導入する提案ではない。

| 既存領域・標準 | 導入を検討する原理 | Veteranでの候補 |
|---|---|---|
| 典拠管理、書誌記述、IFLA LRM | 同一実体・異名・版・実体と記録の区別、探索者の行為（発見・同定・選択・取得・探索） | Knowledge Item/Revision、Evidence、actorの識別、関連版の探索。LRMの実体をそのままDB表にしない |
| ファセット分類（Ranganathan等）、統制語彙、SKOS | 多面的分類、優先/別名、階層・関連、版付き語彙 | 領域、対象技術、失敗モード、前提、検証種別等の独立ファセット。feature vocabularyと整合させる |
| W3C PROV-O、記録管理 | 生成物・活動・主体・派生の識別、保持と廃棄 | Evidence/Observation/Case/Revision/Verificationの来歴を辿る。PROV-Oは必要なら交換連携を評価 |
| アーカイブズ学、コレクション構築 | 原資料と目録の分離、収集範囲、評価選別、保存と廃棄 | 取込同意、原始証拠、編纂された知識、却下・反証・欠測、削除tombstone |

グループや分類上の所属（ADR-0005のxMemory型投影）、論理的な支持・反証・依存、適用条件は異なる。SKOSのbroaderや近傍をsupportsやrequiresに読み替えない。分類・同義語の改訂を新しい語彙版として扱い、過去の判断を改変しない。表記の統一を根拠に別出典・反例を削除しない。実体の同定と異なる主張の存在を両立させる。

## 責務境界と交換契約の候補

```mermaid
flowchart TD
  E["許可済みエージェント履歴・論文・成果物"] --> I["Ingestion / Evidence / Observation"]
  I --> C["Case / Principle / Revision / 承認・失効"]
  Q["qverify等の独立検証結果"] --> C
  O["OpenTelemetry: 診断・相関"] -.観測.-> I
  C --> G["認可・時点固定・エクスポート"]
  G --> B["OKF bundle: 交換・閲覧用snapshot"]
  B --> X["任意のSQLite FTS5 / graph / vector index"]
  C --> R["既存検索・ADR-0005の派生投影・適用判定"]
  B --> P["外部編集・外部OKF: import候補"]
  P --> V["構文・意味・権限検査 → 提案 / 保留"]
  V --> C
```

- OKF: 記述・交換。Veteran: 編纂、典拠・語彙管理、時点・権限、根拠検索、適用判定、状態遷移・配布。qverify: 独立検証の所有者。OTel: 活動の観測。ADP-harness: Case/設計原理の資料供給・候補抽出。これらの承認境界は変更しない。
- 相互運用profile（仮）として `x-veteran` に永続ID、revision digest、型付き参照、時点、状態を記述する案。生Evidenceは無制限にコピーせず許可済みlocatorとhashを使用する。個別の型・正準化・schemaはPoCで定義する。
- 編纂知識（Case/Principle等）と活動エピソード・一次証拠を論理的に分離する。後者の追加を前者の承認・昇格に結び付けない。却下された判断は保持・削除ポリシーの下で参照可能にする。
- 生成snapshotは認可scope、valid_at/known_at、source revision、profile/仕様版、内容digest、generation IDを明示する。index.md/log.mdは説明・探索補助であり監査台帳の代替ではない。検索投影は世代ごとに生成・検査して交換し、古い権限や失効した版での利用は禁止する。
- 外部OKFからの書込は未知の出典・ID・署名・不整合・対応不能な状態を明示する。承認されていない本文・リンク・実行コード・指示はデータとして扱う。既存IDと版が競合する場合、自動上書きせず提案を隔離する。

## 不変条件・セキュリティ

- 権限境界は検索・投影・生成・取得の前に強制する。Git共有先やOSファイル読取権限も境界に含む。単一の全プロジェクトrepoを全エージェントにcloneさせる方式は初期対象外。scope別の独立bundleを使用し、非公開リンク・断片・索引・ログによる漏洩を試験する。
- Gitの通常の削除コミットは過去履歴からの消去にならない。機密原文を公開repoや許可外リモートへ保存しない。保持期間、clone、バックアップ、キャッシュの削除・失効を含めて評価する。失効したオフライン複製は現在の適用根拠にならず、同期不能は保留。
- 索引は破棄・再構築可能。承認履歴・判断・一次Evidenceを索引にしか保存してはならない。構築途中・破損・古い世代に切り替えない。
- 改訂、再試行、複数writer、リンク移動、削除、異版競合で既存の生記録・承認・配布状態を改変しない。YAMLの安全なパース、サイズ限界、重複キー、path traversal/symlink、外部リンクの自動取得を検査する。
- Cでは上記に加え、正本のコミット単位と同時更新・排他・履歴再生、派生索引との整合、失効・認可の強制を具体化する。保証できなければ正本化しない。

## 検証計画（未実施、別承認後）

既存fixturesと架空のCommand Code JSONLを用いる。既存のBASE/VET-CORE比較にA/B/Cを追加する独立軸とし、xMemory等の効果を混ぜない。SQLiteはB/C内の任意の索引比較であり必須依存ではない。

| ID | 試験 | 受入条件候補 |
|---|---|---|
| OKF-T01 | 1件のObservation→Case→Principle→反例→Verification→却下候補のexport/import | ID、型、出典・hash、未知・否定、版と関係を保全。変換できない意味は明示して保留 |
| OKF-T02 | 旧版・遡及訂正・rename・同名別概念・異名 | 旧valid_at/known_atと判断の参照版を再現。別概念を誤統合しない |
| OKF-T03 | 2 project、grant取消、redacted/vanished、機密を含むsource | 許可外への本文・metadata・索引・ログ露出0件。保持・削除・失効が伝播 |
| OKF-T04 | 人間確認後の本文変更、他対象qverify結果、偽actor、重要な未知 | 自動promote/approve/apply 0件、旧確認を新revisionに継承しない |
| OKF-T05 | 索引消失・再構築・構築中断・同時更新・重複取込 | 世代固定で再構築後の意味的集合が一致、再試行で重複確定なし、原本変更なし |
| OKF-T06 | 同義語・複数facet・別版・類似だが不適用・少数反例 | Aを対照にRecall@K、反例Recall、誤適用率、識別精度、保留・文脈量を測定 |
| OKF-T07 | Cのみ: 同時writer、途中クラッシュ、時点照会、取消と配布 | 既存PG基準の一貫性・認可・Bitemporal・配布失効の回帰なし。既存TLA+不変条件および新しい同期/切替モデルを検証 |
| OKF-T08 | 無通信・別ハーネス・異なるOKF consumer、仕様版違い | 認可済み知識の閲覧可能性、交換の損失、未対応拡張、保守量を報告。オフライン権限失効を保証したと偽らない |

比較指標: 往復時の意味保全率（項目/関係別）、検索品質、誤同定、漏洩・誤昇格、時点再現、索引構築/更新費用、保存容量、依存数、コード・保守工数、可搬性、復旧時間。分母・欠測・評価者・fixture版・コストを固定して記録し、閾値は基準線取得後・比較開始前に承認する。有限試験内での無認可公開、無承認の昇格、原始証拠の改変は0件を必須とする。試験成功だけで一般的な安全性を保証しない。

## 段階的移行・切り戻し

1. 仕様版を固定し、Aと既存不変条件を棚卸し。架空fixtureの小規模・読取専用exportでOKF適合性と自己完結性を確認する。
2. Bに限り隔離されたimport候補、認可されたscope、再構築可能な索引を比較する。必要になった独自拡張と保守負担を列挙し、比較前に独自schema追加を確定しない。
3. Bの効果が不足し、またはCで正本化の明確な利点がある場合のみCを別承認で試験する。バックアップ/復元、互換性、formal model、同期・旧参照・運用コストを検証する。
4. Bを中止するなら投影・索引・交換アダプターを停止・廃棄し、PGとEvidenceを変更しない。Cへの切替はADR-0001の別判断と完全な復旧試験なしに行わない。いずれも二重書込・不可逆マイグレーションを初期段階で導入しない。

本ADRは実装、PoC実行、依存追加、既存知識の移動・公開、外部履歴収集、OKFの本採用を承認しない。まず知識基盤の表現・編纂・正本管理を分離できるかを検討し、採否は比較結果を受けて本人が判断する。

## 原典・参照

- [OKF v0.3 SPEC](https://github.com/open-knowledge-format/open-knowledge-format/blob/main/SPEC.md)（特に§3–7、§10–12）
- [Google Cloud: Introducing OKF v0.3](https://cloud.google.com/blog/products/data-analytics/introducing-okf-v0-3)（2026-11-18）
- [IFLA Library Reference Model (2017)](https://ifla.org/wp-content/uploads/2019/05/assets/cataloguing/frbr-lrm/ifla-lrm-august-2017.pdf)
- [W3C SKOS Reference](https://www.w3.org/TR/skos-reference/)
- [W3C PROV-O](https://www.w3.org/TR/prov-o/)
- [AGENT](../../AGENT.md)、[DATA_MODEL](../DATA_MODEL.md)、[DECISION_PROTOCOL](../DECISION_PROTOCOL.md)、[EVALUATION_PLAN](../EVALUATION_PLAN.md)、[SECURITY_AND_GOVERNANCE](../SECURITY_AND_GOVERNANCE.md)
- [ADR-0001](0001-postgresql-source-of-truth.md)、[ADR-0002](0002-immutable-evidence-mutable-interpretations.md)、[ADR-0005](0005-evidence-oriented-retrieval.md)、[ADR-0006](0006-failure-analysis-and-detectors.md)、[ADR-0007](0007-domain-boundaries-and-governance.md)、[ADR-0008](0008-improvement-evaluation-and-lineage.md)
