# 项目标识与资源路径约定

## 角色 ID

角色 ID 是稳定的三位数字字符串。ID 与名称分开保存；显示名称使用短名称，完整名称用于消歧和资料展示。以下顺序及 ID 由项目维护者指定，不能根据名称、拼写或首次登场顺序重新排序。

### 283 Production 偶像

| ID | 完整名称 | 短名称 |
| --- | --- | --- |
| `001` | 櫻木真乃 | 真乃 |
| `002` | 風野灯織 | 灯織 |
| `003` | 八宮めぐる | めぐる |
| `004` | 月岡恋鐘 | 恋鐘 |
| `005` | 田中摩美々 | 摩美々 |
| `006` | 白瀬咲耶 | 咲耶 |
| `007` | 三峰結華 | 結華 |
| `008` | 幽谷霧子 | 霧子 |
| `009` | 小宮果穂 | 果穂 |
| `010` | 園田智代子 | 智代子 |
| `011` | 西城樹里 | 樹里 |
| `012` | 杜野凛世 | 凛世 |
| `013` | 有栖川夏葉 | 夏葉 |
| `014` | 大崎甘奈 | 甘奈 |
| `015` | 大崎甜花 | 甜花 |
| `016` | 桑山千雪 | 千雪 |
| `017` | 芹沢あさひ | あさひ |
| `018` | 黛冬優子 | 冬優子 |
| `019` | 和泉愛依 | 愛依 |
| `020` | 浅倉透 | 透 |
| `021` | 樋口円香 | 円香 |
| `022` | 福丸小糸 | 小糸 |
| `023` | 市川雛菜 | 雛菜 |
| `024` | 七草にちか | にちか |
| `025` | 緋田美琴 | 美琴 |
| `026` | 斑鳩ルカ | ルカ |
| `027` | 鈴木羽那 | 羽那 |
| `028` | 郁田はるき | はるき |

### 事务所相关角色

| ID | 完整名称 | 短名称 | 类别 |
| --- | --- | --- | --- |
| `091` | 七草はづき | はづき | 事务所职员 |

### 【推しの子】联动角色

| ID | 完整名称 | 短名称 | 类别 |
| --- | --- | --- | --- |
| `801` | 星野ルビー | ルビー | 联动角色 |
| `802` | 有馬かな | かな | 联动角色 |
| `803` | MEMちょ | MEMちょ | 联动角色；官方资料以此名义显示，未列姓氏 |
| `804` | 黒川あかね | あかね | 联动角色 |

## 卡牌归属

- 每张卡牌必须且只能归属于本表中的一个角色 ID。
- 卡牌记录以角色 ID 作为归属键；完整名称和短名称从角色资料表读取，不把名称文本当作角色身份键。
- 卡池条目中的角色也应引用同一角色 ID，确保卡牌、卡池和筛选标签指向同一角色记录。
- 新角色或联动角色只有在角色资料表分配 ID 后，才能用于卡牌记录。不得通过名称自行生成或猜测 ID。

## 当前实现状态

本规则记录目标数据规范。当前 Catalog 的卡牌记录和卡池条目仍保存 `character` 名称文本，尚未改为 `character_id` 外键；将数据库、批次格式和界面迁移到角色 ID 仍需单独实现。

## 其他模块的资源 ID 与获取路径

### 共用资源根目录

游戏资源通过相对于资源根目录的路径读取。`ExternalAssetResolver.resolve_external_path()` 负责将相对路径拼到游戏资源根目录，并拒绝越出根目录的路径；资源相对路径统一使用 `/`，不得包含 `..`。

| 环境变量／根目录 | 默认值 | 用途 |
| --- | --- | --- |
| `SC_ASSET_ROOT` | `S:/shinycolors-assets-downloader/assets` | 游戏图片、剧情 JSON、Spine 原始骨骼文件等；Story 和 Spine 的主要资源入口。 |
| `SC_EVENT_VIEWER_ROOT` | `S:/ShinyColorsDB-EventViewer` | CommuList 元数据、翻译和字体等 Story 补充资料。 |
| 项目内修改版 Spine 根目录 | `res://game/assets/story_spine_modified/` | Story 播放器优先查找的本项目修改版 Spine ZIP。 |

Story 文件通常通过 `assets.external("json/" + 相对剧情路径)` 读取，例如 `json/produce_events/202100711.json`。CommuList 索引由补充根目录下的 `assets/data/CommuList_card.json`、`CommuList_idol.json`、`CommuList_events.json`、`CommuList_playlist.json` 和 `CommuList_favorites.json` 提供。补充根目录可由 `SC_EVENT_VIEWER_ROOT` 覆盖。相关实现见 [story_assets.gd](../game/scripts/story/story_assets.gd) 与 [story_catalog_store.gd](../game/scripts/story/story_catalog_store.gd)。

### Story Viewer

Story 中有多种不同命名空间的 ID，不能只凭数字外观互相替代。

| 字段／ID | 含义与匹配规则 |
| --- | --- |
| `path` | 剧情文件相对路径，是本地剧情目录与阅读记录的稳定键，例如 `produce_events/202100711.json`。目录类别也是区分同名文件的一部分。 |
| `eventId` | CommuList 中的剧情条目 ID；导入时作为相应剧情目录下的文件名（加 `.json`）。若来源 JSON 把数字序列化成带 `.0` 的文本，导入逻辑会去掉末尾 `.0`。若原路径不存在，只允许在磁盘索引中同名候选唯一时按 basename 解析；有歧义则不猜路径。 |
| `enzaId` | 十位数字卡牌 ID，不是角色 ID。位段规则见下节。卡牌剧情归属键使用剧情组别加 `enzaId`；图标路径为 `images/content/idols/icon/{enzaId}.png` 或 `images/content/support_idols/icon/{enzaId}.png`，卡面图通常位于相应类别的 `card/{enzaId}.jpg`。作为资源文件名时会去掉尾部 `.0`。 |
| `albumId` | 活动专辑 ID，单独使用不保证全局唯一；活动归属键必须同时带 `eventType`。仅当 `eventType == "produce_marathon"` 时，横幅按 `images/content/produce_marathons/album_banner/{albumId补足5位}.png` 查找。 |
| `still` | 活动静止图 ID，路径为 `images/event/still/{still}.jpg`；值 `off` 表示关闭该图层。 |
| `stillType` + `stillId` | 卡牌静止图资源类别与 ID，组合路径 `images/content/{stillType}/card/{stillId}.jpg`。二者必须配套使用。 |
| `bg` / `fg` | 活动背景或前景资源 ID，分别解析到 `images/event/bg/{id}.jpg` 和 `images/event/fg/{id}.png`。 |
| `charId` | 剧情演出中的 Spine 资源 ID，不等同于本文件前面的角色目录 ID。与 `charType`（默认 `idols`）和 `charCategory`（默认 `stand`）组成 `spine/{charType}/{charCategory}/{charId}`。 |

### enza 卡牌 ID 位段

卡牌 `enzaId` 按固定十位数字字符串解析，保留前导零，不应先转换为整数。

| 位数 | 长度 | 含义 | 编码 |
| --- | ---: | --- | --- |
| 第 1 位 | 1 | 卡牌类别 | `1` 为 P 卡；`2` 为 S 卡。 |
| 第 2–3 位 | 2 | 稀有度 | `01` 为 N；`02` 为 R；`03` 为 SR；`04` 为 SSR；`05` 为 UR。 |
| 第 4–6 位 | 3 | 角色 ID | 引用本文件的角色注册表。 |
| 第 7–10 位 | 4 | 该角色该卡种的卡牌序号字段 | 按用户提供的编码说明，末四位以十为单位编码序号；解析序号时将该字段除以 10。 |

不同卡牌必须保留完整 `enzaId` 作为稳定资源键。卡种、稀有度、角色和序号是可解析属性；不能用这些拆分字段拼出另一个 ID，也不能把卡牌序号当作角色 ID。

### 特殊卡牌前缀

以下前缀是标准位段规则的例外：第 2–3 位不再表示普通稀有度代码，而是作为特殊卡牌系列标记。判断时仍应保留并匹配完整十位 `enzaId`，不能仅依据该前缀推导卡牌序号。

| 前缀 | 卡种与级别 | 系列含义 | 资源对应规则 |
| --- | --- | --- | --- |
| `193` | P 卡，SR | 偶像之路（Idol Road）奖励卡，由角色初始 P 卡进化而来。 | 对应角色初始卡立绘的 Spine ID 使用同一 `193` 前缀；语义上是初始立绘的副本。资源目录中的文件可能因分类或处理不同而不逐字节相同。 |
| `194` | P 卡，SSR | 偶像之路（Idol Road）奖励卡，由角色初始 P 卡进化而来。 | 对应角色初始卡立绘的 Spine ID 使用同一 `194` 前缀；语义上是初始立绘的副本。资源目录中的文件可能因分类或处理不同而不逐字节相同。 |
| `102` | P 卡，初始 R | 角色初始 R 稀有度 P 卡。 | 当前资源索引有卡牌元数据、卡面和图标，但没有对应前缀的 Spine 普通立绘目录。 |
| `293` | S 卡，SR | 八周年 Produce Cup（PCup）活动的 SR 级别奖励卡。 | 卡牌元数据、卡面和图标按完整 `enzaId` 查找；不对应 `293` 前缀的 Spine 立绘目录。 |
| `294` | S 卡，SSR | 八周年 Produce Cup（PCup）活动的 SSR 级别奖励卡。 | 卡牌元数据、卡面和图标按完整 `enzaId` 查找；不对应 `294` 前缀的 Spine 立绘目录。 |

本地资源镜像的核对结果（`log/json/idolcardhash.json` 与 `assets/`）为：上述五类前缀各有 28 条元数据记录；每条记录均有对应卡面和图标。`193`、`194` 各有 28 个 `spine/idols/stand/` 目录，且每个目录均包含 `data.json`、`data.atlas`、`data.png`；`102`、`293`、`294` 在该立绘类别下均没有前缀匹配的 Spine 目录。此状态描述当前本地镜像，不保证远端资源全集或未来更新状态。

下载器维护的卡牌元数据索引位于 `log/json/idolcardhash.json`，以 `id` 字段匹配 `enzaId`，可提供名称、角色 ID、稀有度、卡面哈希和排序信息。此索引属于资源下载器数据，不由 SC Tools 当前运行时自动读取。

### 皮肤 ID（`300` 前缀）

普通偶像服装皮肤的 `idolId` 使用十位数字字符串，结构为 `300` + 三位角色 ID + 四位皮肤编号。末尾的 `0` 是四位皮肤编号的一部分，应保留在完整 ID 中，但没有单独的语义；不得将其剥离后当作独立字段。皮肤编号可与下载器的皮肤 ID 清单及 `costumehash.json` 交叉核对，同一套皮肤会按角色分别记录。

`costumehash.json` 以 `idolId` 匹配皮肤资源，并提供 `characterId`、`id`／`skinId`、`name`、`kind`、`hash`、`isSkin`、`isEvolutionSkin` 等信息。资源路径中的角色类别由皮肤所属卡种决定：P 卡／偶像服装使用 `idols`，S 卡／Support 服装使用 `support_idols`。因此静态立绘路径为 `images/content/{idols或support_idols}/costume_stand/{资源ID}.png`，Spine 立绘路径为 `spine/{idols或support_idols}/stand/{资源ID}/`；Spine 目录内按 `data.json`、`data.atlas`、`data.png` 三件套读取。不能把 `idols` 固定写成所有皮肤的类别目录，也不能只凭 ID 前缀决定类别，应根据卡种／元数据和实际资源目录确定。不同资源类型或皮肤记录可能只有静态图或 Spine 资源其中之一，需分别检查文件是否存在。

资源路径与编号均使用完整十位 ID。`id`／`skinId` 是元数据中的皮肤记录标识，`idolId` 是角色对应的资源 ID；二者虽然相关，但字段格式和用途不同，不应互换。核对时可结合角色 ID、皮肤名称及整套服装的其他角色记录，不能只按皮肤编号推断单条记录的角色归属。

部分剧情文件名本身也编码角色或组合 ID。当前代码按剧情目录和文件名解析如下：

| 路径／文件名模式 | 当前解析方式 |
| --- | --- |
| `support_skills/{三位角色ID}/...` | 目录第二段直接作为角色 ID，例如 `support_skills/001/promise_recover.json`。 |
| `produce_communication*` 家族下 11 或 12 位纯数字文件名 | 取第 2–4 位作为角色 ID。 |
| `produce_events` 下 9 位纯数字，首位为 `1`、`2`、`3`、`6` 或 `7` | 取第 2–4 位作为角色 ID。 |
| `produce_events` 下 9 位纯数字且首位为 `5` | 取第 2–4 位作为组合 ID，不是角色 ID。 |
| `produce_events` 下 10 位数字且以 `2000` 开头 | 取第 5–7 位作为角色 ID。 |
| `produce_events` 下 10 位数字且首位为 `1` | 取第 2–4 位作为角色 ID。 |
| `business_unit_communication` 下 8 位数字且以 `99` 开头 | 取第 3–4 位并补成三位，作为组合 ID。 |
| `mypage_communications/halloween2019_{...}` | 取后缀前 3 位作为角色 ID。 |
| `mypage_communications` 下 9 位数字且以 `490` 开头 | 取末 2 位并在前面补 `0`，作为角色 ID。 |

`eventSourceData.idolId` 也会补成三位后查角色表。以上是针对特定目录/来源的解析规则，不能推广成所有资源的通用 ID 格式。当前映射实现在 [story_presentation.gd](../game/scripts/story/story_presentation.gd)，其中角色名表与本文件的 `001`–`028`、`091`、`801`–`804` 对照。剧情分组、卡牌和活动归属及美术路径也由该文件处理。

### Spine Viewer

Spine Viewer 的 `full_id` 是 Spine 资源目录 ID，默认示例为 `1930010010`。它与角色 ID、卡牌 `enzaId`、剧情 `eventId` 属于不同命名空间。当前路径构造为：

| 选择 | 原始资源目录 |
| --- | --- |
| 普通立绘 | `spine/idols/{stand或stand_costume}/{full_id}/` |
| Q 版 | `spine/idols/{cb或cb_costume}/{full_id}/` |
| 觉醒立绘 | `spine/awake_idols/{stand或stand_costume}/{去掉_awake后的ID}/` |
| 进化皮肤 | `spine/idol_evolution_skins/{stand或stand_costume}/{full_id}/` |

每个 Spine 目录按 `data.json`、`data.atlas`、`data.png` 三件套读取。输入以 `_awake` 结尾时识别为觉醒资源；移除该后缀后，ID 长度为 12 会被识别为进化皮肤。代码当前按字符串后缀和长度分流，没有对所有 Spine ID 执行统一格式校验，因此不要把这些分流条件视作完整的发行 ID 规范。选中资源目录时，Viewer 会从路径推断 mode、category 和 full ID。

转换后的 ZIP 位于项目内 `res://game/assets/converted_spine/{原Spine相对路径去掉spine前缀}.zip`；Story 使用的修改版 ZIP 位于 `res://game/assets/story_spine_modified/{同一相对路径去掉spine前缀}.zip`。运行时临时解包到系统临时目录下的 `sc_minigame_project_spine/` 会话目录，退出时清理。外部 Spine 文件和共享路径规则见 [external_asset_resolver.gd](../game/scripts/assets/external_asset_resolver.gd)，控件默认值与分类选项见 [spine_viewer.gd](../game/scripts/spine/spine_viewer.gd)。

## 名称核对来源

- 283 Production 偶像完整名称：Bandai Namco 官方 [偶像介绍与下载页](https://shinycolors.idolmaster-official.jp/special/download/)。角色顺序与 ID 以本表维护者给定序列为准。
- 七草はづき：Bandai Namco 官方 [动画角色介绍页](https://shinycolors-anime2nd.idolmaster-official.jp/character/)。
- 联动角色：官方《推しの子》[电影角色页](https://oshinoko-lapj.com/movie/)；另见[动画角色页](https://ichigoproduction.com/Season1/chara/)。
