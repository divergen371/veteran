# 理論背景と数理モデル — Agent Knowledge Warehouse

**版:** 0.2-design / 2026-11-15  
**区別:** [既存] は既存の数学・研究の一般的枠組み、[提案] は本プロジェクトの設計用に導入する定式化。**提案式は実験で有効性を確認するまで、性能保証でも確立された理論でもない**。

## 0. 問題を形式化する

時点 \(t\) の新規タスクを \(q_t\)、その観測可能な文脈を \(x_t\)、未知の文脈を \(u_t\)、過去の事例集合を \(\mathcal C\)、抽象化した原則集合を \(\mathcal P\) とする。取得した知識 \(K_t\) と行動 \(a_t\) を選び、結果 \(y_t\) を観測する。

設計目標は次の三つを**同時に**満たすこと。

1. 過去の経験を別環境へ適用できるかを、条件差とともに判断する。
2. 知識が増えてもモデルへの入力（Active Context）を必要十分に保つ。
3. 判断の根拠、時点、観測漏れ、将来の反証可能性を保持する。

### 0.1 主要変数

| 記号 | 意味 |
|---|---|
| \(q\) | 現在の問い合わせ・タスク |
| \(c_i=(x_i,a_i,y_i,e_i)\) | 過去の文脈・行動・結果・根拠を持つCase |
| \(p_j=(h_j,D_j,E_j)\) | 原則の内容・適用領域・反証／例外集合 |
| \(x\) | 観測された型付きContext Features |
| \(m\) | 観測マスク（未知は未知として保持） |
| \(A\) | 今回有効化するSkill／知識の集合 |
| \(B\) | コンテキスト予算（トークン・時間・金額など） |
| \(R\) | 証拠・対象・派生物の有向関係グラフ |

---

## 1. Case-Based Reasoning（CBR）[既存]

Aamodt & Plaza (1994) の4R：**Retrieve → Reuse → Revise → Retain**。本システムではReuseの前に文脈差の説明と保留を明示する。

### 1.1 類似度と関連度を区別する

異種特徴を比較するための設計例：

\[
S(c_i,q)=\frac{\sum_{k=1}^{d} w_k m_{ik}m_{qk}s_k(x_{ik},x_{qk})}{\sum_{k=1}^{d}w_k m_{ik}m_{qk}} \quad (\text{分母}>0)
\]

- \(s_k\in[0,1]\)：特徴 \(k\) に固有の比較関数、\(w_k\ge0\)：暫定重み。
- 観測マスク \(m_{ik},m_{qk}\in\{0,1\}\)。比較可能な属性がないとき**類似度は未定義**とする。ゼロ扱いにしない。
- **[提案]**: 類似度 \(S\) は候補を見つける目的のみ。適用許可を意味しない。

同じ言語／技術だから似ているとは限らない。設計判断を変える特徴（例：共有可変資源の有無、排他可能性、トランザクション境界）を重みとして学習する余地を残す。重みは履歴に基づき検証・版管理する。

### 1.2 ケースを別環境へ転用する際の未観測差

単純な \(\operatorname{sim}(c_i,q)\) を行動提案に直結させず、\(\Delta_{i\to q}\)（一致・相違・未知）を出力する。

\[
\Delta_{i\to q}=(\Delta^{\mathrm{match}},\Delta^{\mathrm{different}},\Delta^{\mathrm{unknown}})
\]

\(\Delta^{\mathrm{unknown}}\) に適用決定に不可欠な条件が含まれるときは保留する。**未観測と否定は異なる**。

## 2. Knowledge Compaction：最小情報で能力を保つ [提案]

文章圧縮ではなく、Case集合の重要な判断能力をPrinciple・Constraint・Testへ移す操作と定義する。

### 2.1 レート・歪み（Rate–Distortion）とのアナロジー

情報理論のRate–Distortionの着想から、知識集合 \(K\) を短い表現 \(Z=g(K)\) に写す最適化を定義する。

\[
\min_{g}\quad \underbrace{\mathbb E_{q\sim Q}[L(f(q,K),f(q,g(K)))]}_{D(g):\,\text{判断の変化}} + \lambda\,\underbrace{\operatorname{Cost}(g(K))}_{\text{入力コスト}}
\]

- \(Q\) は評価対象タスクの分布。**評価母集団の偏りに強く依存**する。
- \(f\) は同じ基盤モデル・同じ採点規則による判断／実行結果。
- \(L\) は単なる文章類似度ではなく、誤適用や取りこぼしへの損失。
- これはShannonの厳密なRate–Distortion定理そのものではなく、**本プロジェクトの意思決定圧縮の目的関数**。

トークン削減だけでなく、決定的に重要な反例を維持することが目標。

### 2.2 コンパクションの制約

\[
\min_{A\subseteq K}\operatorname{Tokens}(A)
\quad\text{s.t.}\quad
\operatorname{Risk}_{Q}(A)\le\epsilon,\;
\operatorname{Coverage}_{\text{boundary}}(A)\ge\tau
\]

- \(\epsilon,\tau\) は実験で決める運用パラメータで、**保証値ではない**。
- \(\operatorname{Coverage}_{\text{boundary}}\) は境界・反例・稀な事例に対する事前登録テストの合格割合。
- 選別対象は**現在のコンテキストに載せる表現**。Lakeの原始証拠は別の保持・削除ポリシーで管理する。

### 2.3 冗長事例だけ削らない [既存＋提案]

CBRのCase-Base Maintenance研究は、事例集合のサイズだけでなく**問題を解ける範囲（competence）**を保つことを重視する。独自の近似スコアとして：

\[
\operatorname{MarginalCoverage}(c_i)
=\operatorname{Coverage}(\mathcal C)-\operatorname{Coverage}(\mathcal C\setminus\{c_i\})
\]

0に近い事例でも、例外や新しい分布を代表する可能性があるため即削除しない。被覆集合とテストケースの定義が不可欠。

## 3. 知識の適用可能性：検索と判定は別 [提案]

候補検索ではハードな権限制約を適用し、残りは構造化検索・全文検索・ベクトル検索の和集合を作る。

\[
\mathcal K_{\mathrm{cand}}= \bigl(\operatorname{FTS}_k(q)\cup\operatorname{Vec}_k(q)\cup\operatorname{Struct}_k(x)\bigr)\cap\mathcal K_{\mathrm{authorized}}
\]

ただし実装上は検索後だけの権限適用ではなく、**各検索サブクエリの実行段階でアクセス制御**する必要がある。上式は集合の意味を示す記法。

### 3.1 順位統合：RRF [既存]

\[
\operatorname{RRF}(d)=\sum_{r\in\mathcal R}\frac{1}{k_0+\operatorname{rank}_{r}(d)}
\]

RRFは異なる検索器の順位を統合する既存手法で、\(k_0>0\) は調整値。**適用の正しさを示す確率ではない**。

### 3.2 条件を満たす場合だけ適用

対象原則 \(p\) の必要条件を \(N_p\)、禁止条件を \(X_p\) とし、三値論理 \(\{T,F,U\}\) で評価する。

\[
\operatorname{Permit}(p,x)=
\begin{cases}
\mathrm{deny} & \exists n\in N_p:\ n(x)=F\ \lor\ \exists e\in X_p:\ e(x)=T\\
\mathrm{review} & \exists n\in N_p:\ n(x)=U\ \lor\ \exists e\in X_p:\ e(x)=U\\
\mathrm{eligible} & \text{その他}
\end{cases}
\]

`eligible` は**自動でPromotedの原則を適用してよい**という意味ではない。権限・時間・検証・承認の条件を追加確認する。判定の入力条件自体が未整理なら `review`。

### 3.3 類似事例の転用と因果推論 [既存＋注意]

Pearl & Bareinboimの**transportability**は、環境差があるとき効果を転用できる条件を分析する研究分野である。形式的には、一般に

\[
P_{\mathrm{target}}(Y\mid do(A=a))
\ne P_{\mathrm{source}}(Y\mid do(A=a))
\]

であり得る。**等しいと仮定してはいけない**。同じPrincipleが別Projectにも成立する保証には、因果構造・観測可能な環境差・識別可能性等の条件が必要。今回のMVPは完全な因果輸送アルゴリズムを実装しない。まず構造的差分・仮説・検証要求を扱う。

## 4. 時間・改訂・再解釈 [既存＋設計]

### 4.1 Bitemporal：いつ正しいと見なしたかと、いつ適用されるか

ある知識の版 \(v\) が、適用時刻 \(t_v\) と台帳知識時刻 \(t_s\) の両方で可視かどうか：

\[
\operatorname{Visible}(v;t_v,t_s)
= \mathbf1[t_v\in\operatorname{ValidRange}(v)]\cdot
\mathbf1[t_s\in\operatorname{SystemRange}(v)]
\]

過去に何が「既知」だったかを再現する `as_known_at` と、現在知っている事実から当時を再解釈する `as_corrected_now` を分ける。

記録時刻を後から改変すると、過去の可視性を偽装してしまう。訂正はイベント追加と改訂投影で行う。

### 4.2 状態変更は因果的結論を意味しない

\[
\operatorname{Promote}(p,t) \not\Rightarrow \operatorname{True}(p)
\]

`Promoted` は運用上の承認状態。根拠不足や反証により後日 `Challenged / Deprecated` となりうる。単一の昇格スコアから正しさを断定しない。

## 5. Evidence / Provenance / Lineage [既存]

W3C PROVモデル（`Entity / Activity / Agent`）を参考に、根拠 \(e\)、変換 \(a\)、生成物 \(z\) の関係を保存する。

\[
\operatorname{GeneratedBy}(z,a)\land\operatorname{Used}(a,e)
\Rightarrow e\leadsto z
\]

右辺は**派生経路が存在する**という意味であり、\(z\) が真であることを意味しない。Knowledge Compactionでは、\(e\to\mathrm{Case}\to\mathrm{Principle}\to\mathrm{Skill}\) のトレースを保存する。

内容ハッシュの例：\(h=\operatorname{SHA256}(\mathrm{bytes})\)。一致は同一バイト列の照合であり、記録内容が真であることの保証ではない。

## 6. 生存者バイアス・選択バイアス・欠測 [既存＋提案]

最も重要な設計要件の一つ。「成功と判定されたもの」だけを記録すると、結果に応じて標本が偏る。

### 6.1 観測選択過程を明示する

\(S_i=1\) はケース \(i\) が観測できたこと、\(Y_i\) は真の結果、\(X_i\) は事前に取得した属性とする。

\[
P(Y\mid S=1)\neq P(Y)
\]

これは一般に**等しくない可能性がある**という警告で、必ず不等という意味ではない。Task Opportunity（試行対象候補）を早い段階で登録し、未着手・中断・未検証も追跡する。

### 6.2 条件付き観測確率を使える場合 [既存]

観測確率 \(\pi_i=P(S_i=1\mid X_i)\) が適切に推定でき、条件付きの観測欠落が説明でき、\(0<\pi_i\) などの前提を満たす場合、平均のIPW推定量は

\[
\widehat\mu_{\mathrm{IPW}}
=\frac{\sum_i S_iY_i/\widehat\pi_i}{\sum_i S_i/\widehat\pi_i}
\]

と書ける（正規化付き比推定の一形態）。**MNARや未知の機会が存在する場合、この推定だけでは補正できない**。因果効果を推定するなら交絡等について追加の仮定が要る。MVPでは安易にIPWを適用せず、収集率・欠測理由・感度分析を優先する。

### 6.3 未確認を失敗へ変換しない

\[
Y_i\in\{\text{success},\text{failure},\text{unknown}\},\quad
\text{unknown}\not\equiv\text{failure}
\]

真の結果とラベルを区別して記録する。\(\text{verified}=false\) で \(\text{success}\) がログにあっても、「エージェントが成功と言った」という観測でしかない。

## 7. d1 / Decision Model と選択的分類 [既存＋提案]

Liquid AI d1のようなモデルは、候補ラベルのスコア／確率を返す。\(p_\theta(y\mid z)\) を推定値とし、\(z\) は構造化された文脈・根拠・条件差である。

### 7.1 棄権付き判断

\[
\delta(z)=
\begin{cases}
\arg\max_{y\in\mathcal Y}p_\theta(y\mid z) & \max_y p_\theta(y\mid z)\ge\tau\ \land\ \operatorname{Gates}(z)\\
\text{abstain} & \text{otherwise}
\end{cases}
\]

- \(\operatorname{Gates}(z)\) は必要な観測・認可・矛盾不在などの検証条件。
- \(\tau\) は本用途の評価集合で調整する閾値で、**任意に0.9と決めない**。
- ソフトマックス出力をそのまま真偽の確率とはみなさない。校正後でも、分布外の事例では誤る可能性がある。

### 7.2 選択的リスクとカバレッジ

\[
\operatorname{Coverage}(\tau)=P(\delta_\tau(Z)\neq \text{abstain})
\]

\[
\operatorname{Risk}(\tau)=P(\delta_\tau(Z)\neq Y\mid\delta_\tau(Z)\neq\text{abstain})
\]

評価時はCoverageを高めるとRiskがどう変化するかを曲線で測る。重大な判断の誤承認を避ける場合、保留増加を受容する方が適切な可能性がある。**生成LLMとd1を同じ情報・同じラベルで比較**する。

### 7.3 意思決定の期待損失 [提案]

\[
 a^*(z)=\arg\min_{a\in\{\mathrm{apply},\mathrm{reject},\mathrm{review}\}}
 \sum_y L(a,y)\,\widehat P(y\mid z)
\]

\(L\) は誤適用、見落とし、追加調査のコストを表す。入力スコアが校正されていること、損失値がプロジェクト方針として合意されていることが前提。

## 8. アクティブコンテキストの予算管理 [提案]

\(z_i\in\{0,1\}\) を候補知識 \(i\) をコンテキストに載せるかの指示変数とし、\(c_i\) をトークンコスト、\(u_i(q)\) をタスク関連の推定価値とする。

\[
\max_{\mathbf z}\ \sum_i u_i(q) z_i
\quad\text{s.t.}\quad \sum_i c_i z_i\le B,
\quad z_i\le \operatorname{Authorized}_i
\]

これは0–1ナップサック型の**簡略化モデル**。依存関係や相補関係があれば加法的価値関数は不正確になるため、Skillグラフ上の制約や組合せ効果を追加する。

\(u_i(q)\) をLLMが推定した値だけで決定しない。必須制約、未解決の反例、監査上の固定情報を優先する。

## 9. 仮説を棄却できる実験設計 [提案]

**仮説H1:** 文脈復元を加えると、ベクトル検索のみの場合より「意味的には似るが不適用」の誤承認率が低下する。

**仮説H2:** d1は、同じ入力を用いる小型生成LLMと比較し、一定の選択的リスク下で推論コストまたは応答時間を下げる（**未検証**）。

**仮説H3:** Knowledge Compactionは、従来の全事例提示と比べて、境界事例の成績を有意に悪化させずトークン数を削減する（**未検証**）。

**仮説H4:** 選択過程を収集すると、成功ログのみの集計では見えなかった欠測や非試行が可視化される（**未検証**）。

評価手順・比較群・実験指標は `EVALUATION_PLAN.md`。特に「過去の原則の再使用が明白に誤りになる」ケースを最低限含める。

---

## 10. 理論の境界：やらないこと

- 既存の事例に類似しているだけで、原因や効果が同一と宣言しない。
- 高スコアの分類器を、証明器・真理判定器として扱わない。
- 原則への昇格をもって観測事実に変換しない。
- 過去の全作業機会が記録できたと主張しない。
- 形式化していない自然言語の原則を機械検証済みだと称しない。
- 知識を抽象化したことと、モデルが未知事例に転用できることを同一視しない。

## 参照先

各理論の一次情報・文書への対応は `REFERENCES.md` を参照。特にCBR、W3C PROV、Rubinの欠測理論、Pearl & Bareinboimの転用可能性、Liquid AI d1、pgvectorを確認。
