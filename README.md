# MoonTextGrid

纯 MoonBit 的 **Praat TextGrid 语言时间标注库**，模块为 `Zh666-lab/moontextgrid@0.2.10`，MIT 许可证。

语料维护者可以导入并规范化标注；媒体片段工具可以编辑、裁剪和拼接标注；语音训练与评估团队可以导出结构化数据、统计覆盖时长并比较两份标注。核心库只处理内存中的数据，不依赖音频、文件系统、Python 或外部服务。

## 已实现的能力

- 文档层保留弱域不一致，显式桥接严格编辑模型并报告域调整和补白。
- 长、短文本 TextGrid 解析及规范化输出，双引号转义、中文、多行与补充平面字符。
- UTF-8，以及带 BOM 的 UTF-16LE / UTF-16BE 严格解码和输出；畸形编码报错。
- 连续完整区间分区、严格有序点序列；资源预算；防御性复制。
- 区间拆分、合并、改标签、移动边界、相邻同标签合并；点插入、移动、删除及改标签。
- 层查找、筛选、插入、替换、删除、重命名；标签映射与时间窗口查询。
- 平移、正比例缩放、重定位、裁剪、兼容层拼接及接缝点冲突检测。
- 双指针区间重叠与标签掩码；标签时长、覆盖率和最长区间查询。
- 按时长加权的混淆表、一致率、Cohen kappa；一对一点匹配与内部边界匹配。
- 版本化 JSON 与六列记录 CSV 的完整导入导出，保留空点层和重名层。

不支持 Praat 二进制 TextGrid、Latin-1/MacRoman、ELAN、音频处理、自动语音识别、强制对齐、图形编辑器或磁盘读写。可以在调用端使用任意 I/O 库读取文件，再交给 `parse_document_bytes`，或对已符合严格编辑模型的文件使用 `parse_bytes`。

**交给 Praat 前请检查标签**：本库保留嵌入的 NUL、CR 和 CRLF；实测 Praat 6.1.38 读取再另存时会删除 NUL，并将 CR、CRLF 变为 LF。前导 U+FEFF 的查询与另存结果也可能不同。详见[兼容性说明](docs/compatibility.md)。

## 一致性指标的语义与精度

`agreement` 按时间加权，而不是按区间条数计票。相邻同标签区间在计算前合并为语义连续段，因此只改变切分方式不改变结果。空字符串也是有效类别，不会被忽略。

- `observed` 是同标签时长 / 总时长；`expected` 是各类别边际占比乘积之和。
- 数学上 κ = (observed − expected) / (1 − expected)。设总时长为 D、匹配时长为 M、两侧同名标签时长的乘积之和为 E。实现按输入 `Double` 的二进制值精确累计时长和乘积，由 `(M × D − E) / (D² − E)` 直接求 κ，只在返回结果时舍入。
- 完全一致且至少有两个类别时，`kappa` 为 `Some(1)`；两份标注始终为同一个单一标签时，κ 的分母为零，返回 `None`，而不是凭空报告 1。两个不同的常量标签返回 `Some(0)`。
- 极端不均衡时，公开的 `Double` 型 observed/expected 可能都舍入为 1，但 κ 仍可有定义；不要用显示出的舍入值反算 κ。没有用 epsilon 把少数类别抹去，也没有把错误 κ 简单截断至合法范围。

**拼接后的 Boundary F1**：把 `A[0,2) | B[2,3]` 在第 1 秒切开，再用 `concatenate` 拼回，两个 `A` 之间的接缝会保留。`match_boundaries` 统计所有内部边界，容差为 0 时，拼接层的 `{1, 2}` 与原层的 `{2}` 只匹配一处，F1 为 `2/3`。若只评估标签切换，先对两层分别调用 `coalesce`，本例 F1 恢复为 `1`。各时刻的标签没变，`agreement` 给出的 Cohen κ 在合并前后均为 `Some(1)`。

`summarize` 直接用有标签区间的精确总时长计算覆盖率，不再相加已经舍入的各标签时长。全标注区间层的覆盖率为 1，点层为 0。极短空白仍可能在最终 `Double` 中不可见；如需确认没有空标签，请比较 `labelled_entries` 与 `entries`。`longest_intervals` 按端点的精确差值排序，仅真正等长时保留原顺序。

`python tools/agreement_oracle.py` 使用 Python 标准库 `Fraction` 的精确有理数和独立的两两交集算法，逐项核对 745 组原创样本的输入、混淆表、边际相关指标、κ、标签时长、覆盖率和最长区间顺序；该开发测试不增加库的运行时依赖。

## 环境与安装

使用 **moonc 1.0.0-rc3+59b6157b9** 及配套 core、moon/moonrun `0.1.20261218`。CI 固定同一版本、校验官方归档 SHA-256，并在 Ubuntu 24.04 检查 `wasm-gc`、`wasm`、`js`、`native`。JS 需要 Node.js；native 需要 C 编译器。Windows 本地验收使用 wasm-gc/wasm/JS，Linux native 使用 GCC；没有承诺 Windows MSVC 验收。

Linux x86-64 可执行：

```sh
bash scripts/install-moon.sh "$HOME/.local/share/moontextgrid-1.0.0-rc3"
export MOON_HOME="$HOME/.local/share/moontextgrid-1.0.0-rc3"
export MOON_TOOLCHAIN_ROOT="$MOON_HOME"
export PATH="$MOON_HOME/bin:$PATH"
moon version --all
```

安装脚本要求目标目录尚不存在。官方归档链接若被移除会明确失败，不自动切换未知编译器。其他平台请从 [MoonBit 官方下载页面](https://www.moonbitlang.com/download/) 安装兼容工具链。

在空目录 `consumer` 创建以下三个文件。示例依赖锁定本版，消费者自身的版本可以独立指定。使用公开包不需要 MoonCakes token。

`moon.mod`：

```moonbit
name = "demo/textgrid_consumer"
version = "0.1.0"
import {
  "Zh666-lab/moontextgrid@0.2.10",
}
```

`moon.pkg`：

```moonbit
import { "Zh666-lab/moontextgrid" @tg, }
pkgtype(kind: "executable")
```

`main.mbt`：

```moonbit
fn main {
  try {
    let words = @tg.interval_tier("words", 0, 2, [
      { start: 0, end: 1, label: "你好" },
      { start: 1, end: 2, label: "世界" },
    ])
    let g = @tg.grid(0, 2, [words])
    let text = @tg.write_long(g)
    let restored = @tg.parse_text(text)
    println(@tg.write_json(restored))
  } catch { e => abort("\{e.to_repr()}") }
}
```

从 MoonCakes 安装时，在 `consumer` 内运行：

```sh
moon update
moon check --deny-warn
moon run .
```

也可以直接验证同版源码，不用等待索引更新：在新的空目录中并排放置 `moontextgrid`（本版源码）与 `consumer`（上面三个文件），在两者的父目录运行：

```sh
moon work init ./moontextgrid ./consumer
cd consumer
moon check --deny-warn
moon run .
```

输出 JSON 的 `schema` 为 `moontextgrid/1`，区间标签依次是 `你好`、`世界`，时间域为 `[0, 2]`。

## 四个完整工作流

从仓库运行：

```sh
git clone https://github.com/Zh666-lab/moontextgrid.git
cd moontextgrid
moon run examples/import
moon run examples/clips
moon run examples/evaluate
moon run examples/compatibility
```

|示例|输入 → 处理 → 输出|预期关键输出|
|---|---|---|
|`examples/import`|中文短格式 → 解析、长格式规范化、重读 → 语料统计|`import: tiers=1 entries=2 coverage=1`|
|`examples/clips`|原始标注 → 改区间、裁剪归零、拼接 → CSV 导出并重读|`clips: start=0 end=3 entries=3`|
|`examples/compatibility`|弱域文本 → 文档保留、显式补齐、分割编辑 → 可严格重读的文本|`compatibility: preserved=true changes=3 edited_intervals=4`|
|`examples/evaluate`|两份区间标注 → 时长一致性与边界匹配 → JSON 导出并重读|`evaluate: observed=0.75 boundary_f1=1 exported_tiers=2`|

这些示例使用公开 API 和原创合成数据；边界容差使用与输入相同的时间单位，约定通常为秒。

## 常用 API 与组合

```moonbit
// 以下代码放在能传播 GridError 的函数或 try/catch 中。
let g = @tg.parse_bytes(bytes)
let t = @tg.get_tier(g, 0)
let edited = @tg.split_interval(t, 1.25, "前半", "后半")
let changed = @tg.replace_tier(g, 0, edited)
let clip = @tg.crop(changed, 0.5, 2.5, rebase_to_zero=true)
let output = @tg.write_bytes(clip, encoding=Utf16LE)
```

该片段要求输入域包含 `[0.5,2.5]` 且 1.25 严格位于一个区间内部。完整可运行输入见四个示例。[接口清单](pkg.generated.mbti) 与 [语义说明](docs/semantics.md) 说明边界、复杂度、数据所有权和错误行为。[交换格式](docs/exchange.md) 定义 JSON/CSV。

主要入口：`parse_text` / `parse_bytes` / `write_long` / `write_short` / `write_bytes`，`interval_tier` / `point_tier` / `grid`，`crop` / `concatenate`，`overlaps` / `summarize` / `agreement` / `match_boundaries`，`parse_json` / `write_json` / `parse_csv` / `write_csv`。

## TextGrid 文档兼容与严格编辑

`parse_document` / `write_document_long` / `write_document_short` 保留官方文本允许的弱域不一致：层与网格范围不同、区间首尾未覆盖层、点位于声明域之外。`document_to_grid` 默认要求已对齐；显式选择 `ExpandAndPad` 可扩展共同时间域、补外侧空白，并返回每项变更记录，再使用全部原有编辑 API。原标签与时间戳不移动、不截断。

```sh
moon run examples/compatibility
```

示例完整展示有效输入、保留输出、三条变更记录、分割编辑及最终输出。具体输入输出文件、模型约束、三类边界案例和实际 Praat 引擎验证见 [兼容与桥接说明](docs/compatibility.md)。

## 语义和限制

- 文档模型允许有限有序的独立声明域和域外条目，仍要求区间正长度且相邻、点时间唯一递增；严格编辑模型要求有限正时长、各层与网格同域，区间完整覆盖且点在闭域内。原 `parse_text` / `parse_bytes` 继续要求严格模型；通用导入使用 `parse_document` / `parse_document_bytes`。层名可重复，以索引定位。
- TextGrid 按自由数值、引号字符串和存在标志读取；展示索引不影响语义。全角空格、不换行空格等 Unicode 空白也能分隔字段；词首 `!` 到 CR、LF 或文件末尾之间的内容不作为数据。引号内的空白与 `!` 原样保留。输出规范化布局，不保留原缩进、注释或数值字面形式。
- 时间为 IEEE-754 Double，边界相等使用精确比较，不自动吸附。仿射变换与重定位按输入的二进制值计算，最后只舍入一次。溢出或不同原时刻映射到同一时刻（包括跨层）会报 `GridError`。显著不同比例的数据应先选择合适时间原点和单位。
- 查询内部边界归右侧区间，最终右端点归最后区间；裁剪保留窗口两端的点。拼接要求层数、名称、顺序、类型相同；接缝同标签点去重，冲突标签报错。
- 连续一致率含空标签；κ 只在两份标注始终为同一个常量标签时返回 `None`，不由舍入后的 `expected` 判定。点与边界都按时间贪心匹配，最大化匹配数。`same_label` 仅对真实点比较标签；内部边界由空标签点表示，该字段恒为 `true`，不代表两侧区间标签相同。请用 `agreement` 比较区间标签。匹配不承诺最小总时间差。F1 直接按 `2 × 匹配数 / (参考数 + 候选数)` 计算，避免先舍入 precision 和 recall 再组合导致阈值误判。各指标分母为零时该项记为 0。
- TextGrid 允许 `s = 0 e = 2` 一类展示字段；`!` 只在词首引入行注释。附加说明 `frame step = .1s` 中的 `.1s` 不算数据，不能代替必填时间；引号内的 `".1s"` 原样保留。独立的 `.5` 仍按数值读取，纯数字说明请放在 `!` 后。以数字或正负号开头的 `0.1s`、`-.1s` 等非法数值会被拒绝。TextGrid、CSV、JSON 文本按原始数字解析时间，拒绝溢出及非零时间下溢为零，仍接受真正的零和可表示的次正规值。`from_json` 在数字保留原文时按原文解析，否则只能校验已有的 `Double` 值。
- 默认预算为 8,000,000 UTF-16 单元、1,000,000 TextGrid token、1,000 层、总计 100,000 条目。JSON 深度上限 16，拒绝重复键；CSV 为本项目的记录模式。预算不等于进程内存上限，已经构建的模型由调用者负责控制大小。
- 纯数据函数返回独立数组；公开结构仍可由调用者修改，后续严格操作会重新校验。错误消息不回显标注内容。

## 测试与复现

```sh
moon info
moon fmt --check
moon check --deny-warn --target wasm-gc
moon test --deny-warn --target wasm-gc
moon build --deny-warn --target wasm-gc
# 可将 target 分别换为 wasm、js、native；native 需 C 编译器。
```

`python3 tools/timeline_oracle.py --target wasm-gc` 使用 Python 标准库 `Fraction` 独立核算 512 组时间映射，验证端点、内部点及必须报错的精度塌缩；可用 `--seed` 更换样本。

测试覆盖模型/所有权、长短格式、中文与代理项、畸形编码、资源预算、编辑失败与原数据保护、时间变换、裁剪拼接、重叠、统计、匹配、JSON/CSV，以及原创外部互操作向量。还包括 1,024 组点匹配与穷举最优解对照、二次区间交集基线和 32 组多格式不变量。

可选独立对照（运行库无需 Python）：

```sh
python -m pip install -r tools/oracle-requirements.txt
python tools/differential.py
# 不需要第三方 Python 包的精确数学对照（可加 --target js/wasm/native）
python tools/agreement_oracle.py
```

新增 [实际 Praat 引擎对照](docs/compatibility.md)：64 份文档/转换输出由 Praat 6.1.38 读取，32 份反向输出由 MoonBit 读取；通过 `tools/praat-requirements.txt` 安装测试依赖后运行 `python tools/praat_differential.py`。

固定 `TextGridTools (tgt) 1.5`：24 份本库输出由外部读取；24 份外部生成的长/短格式向量由 MoonBit 测试读取。样本由本项目原创生成，含空标签、中文、重音字符及引号。该对照覆盖两者共同文本子集；tgt 的逐行读取方式不能验证多行标签，多行部分依据 Praat 文档和本库独立边界测试。这一 tgt 对照不覆盖全部 Praat 行为；新增引擎对照的版本与样本范围如上。[CI](https://github.com/Zh666-lab/moontextgrid/actions) 在每次推送运行四后端与独立对照。

## 来源、许可证与 AI 披露

原创实现，采用 [MIT](LICENSE)。仅运行时依赖 MoonBit core；没有复制 GPL TextGridTools、Praat 或其他项目源代码。开发时参照 [Praat TextGrid 格式说明](https://www.fon.hum.uva.nl/praat/manual/TextGrid_file_formats.html)，使用外部参考实现验证行为，详见 [来源说明](THIRD_PARTY.md)。AI 参与需求研究、实现、测试和文档，项目维护者仍对结果负责。未宣称组委会已验收或已完成报名。
