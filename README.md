# SC Tools

独立 Godot 4.6.2 工具项目。双击 `start.cmd` 启动，或在 Godot 中导入本目录的 `project.godot`。

主界面提供 Spine Viewer、Story Viewer、Catalog 和三个预留入口。三个工具使用原生独立窗口，可以同时打开；重复点击入口会激活已打开的窗口。关闭工具或使用顶层返回只关闭该工具，关闭主界面退出整个应用。

## 模块与界面

- `app/launcher.gd`：工具选择界面。
- `app/tool_catalog.gd`：入口注册；填写预留项的 scene、title、size 即可启用新模块。
- `app/tool_windows.gd`：原生窗口的打开、聚焦、关闭；不持有播放状态。
- `app/tool_theme.gd`：白色底、浅紫边框、粉紫选中态。标题使用用户提供的 FZFWQingYinTiJWE，正文使用系统黑体（优先 Microsoft YaHei UI）。
- `game/scripts/spine/`：原 Spine Viewer，保留动画、素材浏览、横竖屏与拖拽。
- `game/scripts/story/`：原 Story Viewer 的目录、阅读器、反应预览、阅读记录与完整演出运行时。Story 自己持有资源解析器、演员、音频、翻译及播放状态。

剧情选择按“卡牌／活动 → 章节”展示。Produce／Support 按剧情 ID 的 2／3 前缀区分；图标通过 CommuList 的 enzaId 关联到 `images/content/idols/icon` 或 `images/content/support_idols/icon`。马拉松活动按 albumId 五位补零匹配 `images/content/produce_marathons/album_banner`。特殊活动不套用同号马拉松 banner，缺图时仍能浏览和播放。

`support_skills/<角色>/...` 统一归类为支援技能剧情，保留每份原始文件。阅读记录也使用同一分类规则，并在卡牌／活动父节点显示图片；旧自动目录标签会更新，自定义标签保留。

## 卡牌与资料管理

从启动器打开 **Catalog** 浏览卡池日历，通过 **全局更新** 预检和提交 AI 生成的 JSON。字段说明、命令行用法和资料归放见 [sc_catalog/README.md](sc_catalog/README.md)。

## 资源

Viewer 代码与转换后的 Spine ZIP 已复制到本项目，不需要运行或引用 `S:\sc_minigame_project`。当前附带 Windows x64 的 Godot、Spine 与视频扩展。

沿用原工具的外部资源库（没有复制庞大的图片、音视频原始库）：

- `SC_ASSET_ROOT`，默认 `S:/shinycolors-assets-downloader/assets`。
- `SC_EVENT_VIEWER_ROOT`，默认 `S:/ShinyColorsDB-EventViewer`，提供 CommuList、翻译与演出素材。
- `SC_FFMPEG`，默认从 PATH 运行 `ffmpeg`，用于语音解码。

Story 菜单可配置资源目录。配置、阅读记录和缓存存放在 SC Tools 自己的 Godot `user://` 目录，与原游戏的用户目录分开。

## 验证

在本目录执行：

```powershell
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --headless --editor --path . --import --quit
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --headless --path . --script res://tools/godot/check_project.gd
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --path . --script res://tools/godot/test_tool_windows.gd --quit-after 800
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --headless --path . --script res://tools/godot/test_card_catalog.gd
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --path . --script res://tools/godot/test_story_catalog_ui.gd --quit-after 5000
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --headless --path . --script res://tools/godot/test_story_viewer.gd --quit-after 5000
.\tools\godot\Godot_v4.6.2-stable_win64_console.exe --path . --script res://tools/godot/test_story_media.gd --quit-after 5000
```

截图与验证日志输出到 `logs/`。目录测试使用独立的测试 catalog；剧情播放回归会在 SC Tools 用户配置中记录最后打开的测试剧情。

## 项目知识库

项目级知识文档位于 [project_knowledge/](project_knowledge/)。
