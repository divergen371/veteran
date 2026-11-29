# 参考資料・根拠（2026-11-15確認）

以下は本設計に使用した主要な学術・公式資料。学術理論を利用する箇所と、当プロジェクト固有の仮説・評価関数は `THEORY_AND_MATH.md` で区別している。

| 領域 | 資料 | 設計への関係 |
|---|---|---|
| CBR | Aamodt & Plaza, *Case-Based Reasoning: Foundational Issues, Methodological Variations, and System Approaches* (1994). https://www.cs.auckland.ac.nz/research/groups/ai-cbr/classroom/cbr-review.html | Retrieve / Reuse / Revise / Retainの4R。|
| CBRメンテナンス | *Remembering to Add: Competence-preserving Case-Addition Policies for Case Base Maintenance* (IJCAI 1999). https://ijcai.org/proceedings/1999/35 | Caseの保持・削減を件数だけでなく能力で判断する。|
| 出典 | W3C, *PROV-O: The PROV Ontology*. https://www.w3.org/TR/prov-o/ | Entity / Activity / Agentと派生関係。|
| 観測欠落 | Rubin, *Inference and missing data*, Biometrika (1976). https://doi.org/10.1093/biomet/63.3.581 | MAR等の欠測メカニズムの取り扱い。|
| 選択バイアス | *A Tutorial for Propensity Score Weighting Methods Under Violations of the Positivity Assumption* (2025). https://pmc.ncbi.nlm.nih.gov/articles/PMC12659692/ | IPWの前提・positivityへの注意。|
| 領域間転用 | Pearl & Bareinboim, *Transportability of Causal and Statistical Relations: A Formal Approach* (AAAI 2011). https://doi.org/10.1609/aaai.v25i1.7861 | 環境差を無視した転用をしない。|
| RAG | Lewis et al., *Retrieval-Augmented Generation for Knowledge-Intensive NLP Tasks* (2020). https://arxiv.org/abs/2005.11401 | 外部メモリの取得と生成の分離。|
| PostgreSQL 18 | https://www.postgresql.org/docs/18/sql-createtable.html | `WITHOUT OVERLAPS`、`PERIOD`と時間制約。二軸Bitemporalは追加実装が必要。|
| pgvector | https://github.com/pgvector/pgvector/blob/master/README.md | ベクトル距離・FTS連携・RRF・近似索引の注意。|
| TimescaleDB | https://github.com/timescale/docs/blob/latest/use-timescale/hypertables/hypertables-and-unique-indexes.md | Hypertableの一意キーにはパーティション列が必要。|
| DuckDB | https://duckdb.org/docs/stable/extensions/postgres | PostgreSQLデータへの分析接続。読取専用を推奨。|
| d1 | Liquid AI, *Introducing d1: The most capable decision model, now with vision* (2026-10-05). https://www.liquid.ai/blog/d1-decision-model | ラベル別判断の確率／スコア。自社ベンチマーク結果はこの用途の保証ではない。|
| Agent Skills | https://agentskills.io/specification / https://github.com/agentskills/agentskills | SKILL.mdの仕様・段階的読み込み。|

**注**: Rate–Distortionに着想を得たコンパクション関数、適用条件の三値判定、コンテキスト予算の最適化式は**当プロジェクト独自の設計モデル**であり、上記論文の主張を直接転記した定理ではない。
