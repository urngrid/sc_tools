# 卡牌与资料管理

这是 SC Tools 的卡牌资料工作目录。范围包括角色持有与特训、历年卡池与活动产卡、旧工作簿中的其他专题记录，以及商业联动和演唱会美术。

## 文件放在哪里

| 位置 | 用途 |
| --- | --- |
| `sc_catalog/` | 数据结构说明、旧表字段映射、来源记录和迁移笔记，随项目版本管理。 |
| `sc_catalog/local/source/` | 原始工作簿 `!PSSR轮次2604.xlsx`、BRILLI@NT JSON 快照和其他待导入资料。 |
| `sc_catalog/local/data/` | 工作数据库、迁移预览和导出文件。 |
| `sc_catalog/local/media/gasha/` | 卡池主宣传图与同池备用宣传图；路径写入卡池记录。 |
| `sc_catalog/local/media/events/` | 活动宣传图；清单保存活动记录 ID、真实活动日期与原始官图日期。未计入定例日历的宣传图继续独立归档。 |
| `sc_catalog/local/media/` | 其他新整理的商业联动、演唱会等本地图片。已有游戏素材沿用项目的 `SC_ASSET_ROOT`，索引保存相对路径。 |

`local/` 下的子目录按需创建。原始资料、个人持有数据和大型图片可放在这里，Git 会跳过整个 `local/`。Godot 也会跳过 `sc_catalog/` 的资源扫描，后续工具可以按路径读取其中的数据。

### 资料图命名

所有已归档资料图采用时间在前的命名，日期为 `YYYY-MM-DD`，便于文件名排序。卡池主图使用 `{卡池开始日}_{Catalog记录ID}_banner.ext`；备图使用 `{卡池开始日}_{Catalog记录ID}_banner_alt_02.ext` 起的原有编号。卡池 ID 本身含有日期时仍保留完整 ID，以便追溯。

活动图和待关联图优先使用清单中的官图日期作前缀，例如 `{官图日期}_{类别}_{推文ID或原图编号}_banner.ext`。官图日期为空、但图片已经核对并关联活动时，可使用 `event_start` 作前缀；改名前必须核对清单中的活动标题、开始日、结束日与数据库记录一致，`official_post_date` 保持原值，不将活动开始日写成发布日期。两类日期均未确认的图片使用 `undated_` 前缀，排在日期图片之后。保持原图格式和内容，清单中的 `source_image` 保留原始来源文件名。

改名时必须同步数据库的 `banner_path`／`alternate_banner_paths`／`local_path` 及现用媒体清单。`python sc_catalog/rename_media_by_date.py` 可预览迁移计划，加 `--apply` 执行；迁移记录包含原路径、新路径和 SHA-256。历史批次与来源快照保留旧路径作为归档证据，不作为当前媒体路径清单。

归档前先核对图像用途。卡池图应交叉核对醒目的角色名、卡名、P／S 稀有度以及「ガシャ」、抽卡概率、印章或阶梯奖励等信息；同日活动的剧情海报、团体口号和活动奖励宣传不应列为卡池主图或备图。标题相同、角色相同或开始日期相同，都不足以确认图片属于卡池。活动目录清单的 `event_title`、`event_start`、`event_end` 可另存图上明确的活动资料，`official_post_date` 和原始来源文件名继续保留各自的来源含义。

活动图统一使用 `{日期}_event-{category}_{原图编号或推文ID}.ext`（推文图保留 `_banner`）。`category` 依据シャニマス攻略 Wiki「イベント情報」及「開催情報log01/log02」表格的 **系統** 栏核实，用标题、活动开始日及奖励卡确认具体期次，不能按角色、奖励稀有度或海报布局猜测。已关联活动的文件名和清单类别与 Catalog 的 `event_type` 同步；`wiki_type`、`wiki_source` 保留 Wiki 原文及表格定位。

| 文件名类别 | Wiki 系統 | 含义 |
| --- | --- | --- |
| `scenario` | シナリオ | 剧情活动 |
| `box` | ボックス | Box 活动，包括 Wiki 列为此类的 say ”Halo” -around- |
| `training` | 育成 | 偶像强化周等育成活动 |
| `fes` | フェス | 季节 Festival 活动 |
| `collab_fes` | コラボフェス | 游戏内协力 Fes 活动；不是外部 IP 联动 |
| `fes_tours` | フェスツアーズ | Fes Tours 活动 |
| `collaboration` | シナリオ（コラボ） | 本地联动剧情视图类别，Wiki 主类仍为剧情 |
| `login_bonus` | 不对应上述系統 | 根据图片明确的登录奖励文字归档，不进入定例活动日历 |

旧文件名中的 `event_promo`／`promo` 表示泛称“活动宣传图”，不是活动种类；`story_event` 和标题英文简称为早期归档名称。2026-11-19 已核对并统一现用清单的 257 张图，其中 254 张与 Wiki 表格及活动记录匹配，3 张为登录奖励宣传。Wiki 说明 2023 年起不汇总一般 campaign，因此不能把不在该表中的登录图伪标为某个 Wiki 系統。原始资料与迁移前快照保留历史名称；未入清单的收件图片不自动改名。校对证据和备份见 `local/source/20261119-event-type-audit/`。

同日又将 `events/new/` 的 51 张图片逐张核对后并入现用档案，目录清空；清单现为 308 张（305 张活动图、3 张登录宣传）。`image_role` 区分 `primary`、`alternate`、`campaign`；同活动的预告版与正式上线版均保留。新增图补齐 40 期缺图活动，9 期育成活动将默认图从预告版换为正式版，2 期已有较高清主图的 Box 保留原主图。`source_post_url` 保存新图原帖链接。`import_event_media_inbox.py` 使用本地逐张核对清单及 Wiki HTML 快照生成预检和可回滚迁移，默认仅预览，`--apply` 提交；本次来源、逐图映射、SHA-256、数据库／清单备份和 1 份重复原件保存在 `local/source/20261119-event-new-import/`。再次生成历史活动批次时保留清单已确认的主图选择。

随后补入用户提供的 22 张独立正式官图，当前档案 **330 张**，299 期活动均有图片；本批补齐剩余 17 期缺图活动并替换 5 张现用预热主图。对原有 308 张逐图检查「近日開催」标记，共确认 33 张预热图，其中 26 张已有正式版替换默认显示，7 张仍待正式版。清单的 `has_upcoming_marker` 记录图片上是否有该标记；`poster_stage: preview` 与 `replacement_status: awaiting_launch/replaced`、`replacement_path` 保存预热身份、替换状态及正式版路径。无该标记的旧图标为 `no_preview_marker`，不因未发现标记就一律断言是正式上线图；已核实的正式版标为 `launch`。用户指定／清单已确认的预热主图可在后续补入正式版时自动替换，原图作为备图保留。逐图审核、7 项待替换清单及备份见 `local/source/20261119-event-supplement-preview-audit/`。

**2026-11-20 更新：**用户已提供剩余 7 期的正式上线图，全部核对并替换默认主图，待替换数归零。当前档案 **337 张**，299 期活动均有图片，33 张已识别预热图全部作为备图保存并关联正式版。`events/new/` 为空。最新替换清单、零待办清单、验证与备份见 `local/source/20261120-event-final-launch-replacements/`；之前来源目录中的待办列表保留为当时的历史快照。

## 日历与全局更新

在 SC Tools 启动器打开 **Catalog**。卡池日历、卡牌资料、活动资料和联动素材各有独立选项卡，全局更新入口位于顶部。

### P／S 卡持有统计

**卡牌资料**内可切换 P 卡和 S 卡。P 卡使用第一张工作表的 `A1:AP33`，保留 12 个团体服装轮次，マイコレ、パラコレ、キャスコレ和 UR 各有独立列。S 卡使用 `B46:AP78` 的 Support 区，保留 10 个轮次及币兑换、魔法少女、投票等分类。批注用于匹配卡名，`〇` 或 `○` 表示持有且未突破，`①`–`③` 表示突破次数，`◆` 表示满破。有卡名但没有持有符号的格子显示暗色卡图标。点击图标可查看卡面和详情，P 卡还可切换 Fes 卡面。

更新工作簿后，可以重新运行导入脚本。第一个路径是工作簿，第二个路径是用于匹配 enza ID 的 `idolcardhash.json`。脚本分别生成本地的 `p_card_holdings.json` 和 `s_card_holdings.json`，保存在 `sc_catalog/local/data/`。重新打开 Catalog 后读取。

```powershell
python sc_catalog/import_p_card_holdings.py 'Q:/Documents/!PSSR轮次2604.xlsx' 'S:/shinycolors-assets-downloader/log/json/idolcardhash.json'
python sc_catalog/import_p_card_holdings.py 'Q:/Documents/!PSSR轮次2604.xlsx' 'S:/shinycolors-assets-downloader/log/json/idolcardhash.json' --type s
```

キャスコレ的同主题 P 卡可在 Fes 卡面模式点击「查看同主题 Fes 拼图」。弹窗按卡牌记录的方向拼接两张图，并支持跳转到另一张卡。

### 卡池日历

卡池日历按连续月份滚动，每月等高，可组合 P／S、角色和标签筛选。旬的分界由独立的 **游戏定例更新日** 决定，不再按公历 1／11／21 日、卡池覆盖天数或主池起止日推算。每个更新日明确记录对应的显示月份和上／中／下旬。例如 2026/10/30、11/10、11/18 分别对应 11 月上、中、下旬。

与定例更新同日上线的卡池，其起始边界贴齐对应旬格左边缘；在两次更新之间上线的卡池，起点位于当前更新周期的旬格中部。主池只在上线时的一个旬格显示，跨越多次更新也不延长占格；若主池异步上线，则从格子中部画到该格右边缘。同格多个主池合并显示。副池起止端点都按独立更新时间轴定位，在更新日结束时止于该更新的左边缘；异步端点落在当前周期中部。两端落在同一位置的短池在该格中部显示一小段，不改变日期。没有主池更新时，主格保持空白，副池照常按该期更新时间定位。筛选主池、角色、P／S 或标签均不改变时间轴。详情保留真实起止日期。

每个月行固定预留 8 像素副池轨道，主池区域为 32 像素高；副池填色高 6 像素，上下各留 1 像素。副池文字标签高 12 像素，主池文字在主池区域垂直居中。带 `filter_only: true` 的池只在选择匹配标签时进入日历；筛选专用的纯 S 池临时填入主池格，详情仍保留其原始次级池属性。有偿限定、小时限定、生日、PR offer、ピンナップ、ワーキングスナップ、动画纪念、打ち上げ、シチュドラマ、シャッフリングアクティビティ及コヒーレントライト联动等特别池使用「特别卡池」标签，默认隐藏。My Songs Collection 与【推しの子】联动池属于次级池。

「トワコレ」「キャスコレ」「パラコレ」「プレコレ」是可筛选的 `type_tags`，不影响日历可见性。AXE8 特别偶像池同时带 AXE8 类型标签和「特别卡池」标签，默认隐藏。主日历分别以深蓝、红、紫标记前三种系列；UR 格子使用白底，角色名使用白字和彩虹描边。

卡池日历直接读取本地资料库。空库显示「资料库暂无卡池」，读取失败时可在侧栏查看具体错误并重新读取。

在右上角打开 **全局更新**，复制 [JSON 模板](update-example.json) 给 AI，附上要处理的公告或表格、已有记录 ID 和以下字段约定。粘贴 JSON，先点 **预检**，选择记录核对变更和来源，再点 **提交整批**。预检期间若另一个进程提交了更新，需重新预检。项目使用 Python 3.10+ 自带的 SQLite，默认从 PATH 启动 `python.exe`，也可将 `SC_CATALOG_PYTHON` 设为解释器的绝对路径。数据库位于 `sc_catalog/local/data/catalog.sqlite3`。

### 活动日历

**活动资料**使用与卡池日历接近的 350 像素窄表，全部月份按时间连续竖向滚动，跨年不分页；「定位年份」只移动滚动位置。每月 40 像素高，格内仅显示奖励偶像卡的角色简称，多名奖励角色并列。点击角色查看真实活动日期、活动类型、已核对的宣传图和奖励卡牌。保留活动类型筛选，移除角色筛选；筛选不改变月份轴和旬位。

旬位参考 `!PSSR轮次2604.xlsx` 工作表 `1` 的 BV:BZ（年、月、上旬、中旬、下旬），并与卡池历史、独立定例更新日交叉核对。`calendar_month`、`calendar_slot` 保存确认后的归属；没有显式旬位的后续资料按独立更新时间轴定位。主池是否更新不参与活动定位，长活动只占开始时的一旬。资料库预检禁止同一视图内两期有奖励卡的非复刻活动占用同一显式旬位。

主视图只计入首次举办且有奖励偶像卡的定例活动。复刻、Produce Cup、无奖励卡的特别剧情、愚人节企划等不进入表格。类型筛选中的 **联动活动** 是独立视图，`event_type: "collaboration"` 仅在明确选中该项时显示，默认「全部定例活动」及其他定例类型均隐藏。同旬的定例活动与联动剧情可分别保存，互不占位；每个视图内仍每旬最多一期。`collab_fes` 指协力 Fes，与 IP 联动剧情分开。

【推しの子】联动视图收录 2023/7/10–8/9「Belles of three.Stray match」（奖励【Be yellow】MEMちょ）及 2024/8/7–8/30「Actors」（奖励【Actors】黒川あかね），已有宣传图和奖励卡均已关联。`python sc_catalog/import_collaboration_events.py` 可准备这两期的普通更新批次，不直接提交。来源、图片清单和提交前备份见 `local/source/20261119-event-continuous-collaboration/overview.md`。来源角色表与已确认奖励卡不一致时，保留原单元格证据，标签使用实际奖励卡角色，差异写入校对报告。

`python sc_catalog/import_event_calendar.py` 解析已保存的 Wiki 来源与角色格子，输出选取、排除、奖励卡未匹配和旬位冲突报告；加 `--batch` 使用已目视核对的图片关联生成普通 Catalog 批次，不直接提交。2026-11-18 首次整理共 297 期、309 张新增奖励卡资料、238 期有宣传图（250 张图）。原工作簿与持有统计未修改。详细记录在 `local/source/20261118-event-calendar/overview.md`。

### 批次格式

- 根对象含 `version: 1`、唯一 `batch_id` 和 `updates` 数组。每项含 `kind`、稳定 `id` 和 `data`。ID 使用字母、数字、下划线、点、冒号或连字符，以字母或数字开头。更新已有记录时沿用其 `kind` 和 `id`。
- 新增时填写该类必填字段。更新时只提供要修改的字段。数组按整个数组替换，可选字段传 `null` 可清除或恢复默认。每类都需要 `title` 和 `sources`，可选 `tags`。每条来源需有 `label`，并带 `url` 或 `reference`。`reference` 可写工作表名和单元格等定位信息。
- 日期用 `YYYY-MM-DD`。同批次可以引用先后任意顺序的卡牌和活动，脚本会检查引用。若身份、日期、同池关系或来源待核实，先保留为待整理资料。

| kind | 额外必填 | 可选 |
| --- | --- | --- |
| `calendar_update` 定例更新 | `date`（游戏更新日）、`month`（显示月份 `YYYY-MM`）、`slot`（`early`／`mid`／`late`） | 可不含任何卡池；更新日和显示旬位须分别唯一，日期与旬位顺序一致。每次定例更新都应登记，即使当期没有新主池。 |
| `pool` 卡池 | `start`、`end`、`entries` | `tier` 取 `main` 或 `secondary`。有 P 默认主力，纯 S 默认次级。开服初期的纯 S 主力池显式填 `main`。`filter_only` 可设为 `true`，让记录只在匹配标签筛选时显示。每项 `entries` 含 `type`（`P` 或 `S`）、`character` 和可选 `card_id`。可选 `gasha_id`、`banner_path`、`alternate_banner_paths`、`catchphrase` 分别保存游戏卡池资源 ID、主宣传图相对路径、同池备用宣传图路径数组和ガシャキャッチフレーズ；无法核实时使用字符串 `unknown`。详情区展示主图，并在存在多张有效图片时提供切换按钮。`type_tags` 与 `character_tags` 分别保存卡池类型和角色标签，均参与标签筛选；`tags` 保存其他通用标签。 |
| `card` 卡牌 | `character`、`type`（`P` 或 `S`） | `released`、`enza_id`。卡牌 `id` 和游戏 `enza_id` 各自保存。同主题 P 卡用 `same_theme_card_id` 填写另一张卡的记录 ID，双方须互相引用。横拼的 `fes_pair_side` 分别为 `left`、`right`，竖拼分别为 `top`、`bottom`。 |
| `event` 活动 | `start`、`end` | `reward_card_ids` 引用奖励卡；`event_type` 为 `scenario`、`fes`、`box`、`training`、`collab_fes`、`fes_tours` 或 `collaboration`（仅联动筛选显示）；`calendar_month`（`YYYY-MM`）和 `calendar_slot`（`early`／`mid`／`late`）同时填写；`banner_path` 使用相对路径；`is_rerun` 标记复刻。 |
| `asset` 素材 | `local_path` 或 `image_url` 至少一项 | `event_id`。路径使用相对路径，链接使用 HTTP(S)。 |

CLI 支持同样的预检和事务提交。`list` 可导出已有 ID，供下一次生成更新使用。可附加 `--db` 指定测试库。相同内容和 `batch_id` 重复提交会跳过，修改过内容的批次应使用新 ID。

### 用游戏时间戳校对日期

卡池开始、结束日期分别以游戏 `openAt`、`closeAt` 为准，转换为日本时间的游戏日历日期；卡牌登场日以 `idolcardhash.json` 的 `openAt` 为准。`gasha_id` 是游戏卡池 ID，和本地记录 ID 分开保存。同名的トワイライツコレクション、プレリュードコレクション等每期都有独立 ID，不能只按标题关联或共用 ID。

运行 `python sc_catalog/audit_catalog_dates.py` 可只读检查当前 Catalog，生成本地报告与待预检批次。脚本读取下载器的 `gashahash.json`、备份及更新汇总（含历史 ZIP）恢复被资源索引合并流程省略的时间戳。缺少已有 ID 时，只接受名称加开放日期或本期卡牌对应关系唯一的候选；缺少时间戳或存在歧义时列为待核对。脚本不会直接修改数据库；无待修正项时，生成的批次文件为 `null`。有修正项时使用上面的 `preview`、`apply` 流程提交。

### 登记独立定例更新日

每次更新的批次中加入 `kind: "calendar_update"`，明确游戏日期、显示月份和旬位；没有新主池时也照常登记。日期修正沿用原记录 ID。未来已公告的更新时间可先标为预定，实际更新时再核对。示例：

```json
{
  "kind": "calendar_update",
  "id": "update-2026-11-18",
  "data": {
    "title": "2026 年 11 月下旬 · 定例更新",
    "date": "2026-11-18",
    "month": "2026-11",
    "slot": "late",
    "sources": [{"label": "游戏更新", "reference": "2026-11-18 定例更新"}]
  }
}
```

2026-11-18 已一次性迁移既有历年更新周期到独立记录，并补齐没有新主池的更新日。旧 `empty_slot` 记录保留但不绘制，也不再承担定位；后续无需新增空池。时间轴缺少某期时应补充定例更新资料，不以主池或活动时长代替。

### 命令行用法

```powershell
python sc_catalog/catalog_update.py list
python sc_catalog/catalog_update.py preview --input path/to/batch.json
python sc_catalog/catalog_update.py apply --input path/to/batch.json --token <预检返回的token>
```

## 原始资料迁移

1. 从 `!PSSR轮次2604.xlsx` 第 1 张工作表开始，分别整理 P／S 持有矩阵和按年、月、旬记录的发行履历。映射记录写明工作表、单元格、原符号和统计口径。未确认的符号保留原值。
2. 用 [BRILLI@NT 卡牌 JSON](https://brilliant.avalon-studio.work/asset/shinycolors_ext.json) 补充卡名和登场日，用本地 CommuList 的 `enzaId` 关联图标与剧情。记录来源链接和取得日期，站点 ID 与游戏 ID 分字段保存。
3. 卡牌登场、入池和活动产卡分别登记。联动与演唱会美术按活动归档，每条素材可同时记录本地路径、官方原帖和原图地址。

当前已导入第 1 张工作表的 P 卡与 Support 区持有和突破记录，以及 BV:BZ 的活动奖励角色月份一览。其他专题仍待迁移。
