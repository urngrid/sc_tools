# 验证记录 · 2026-09-20

环境：Windows x64，Godot 4.6.2，OpenGL Compatibility，NVIDIA GTX 1660 SUPER。测试通过程序化调用真实按钮信号／窗口关闭信号执行，并在原生窗口渲染后截取画面。

| 检查 | 结果 |
| --- | --- |
| 独立窗口、重复聚焦、关闭重开、横竖屏隔离 | 19 / 19 |
| 卡牌分类、支援技能合并、标签迁移、图标与 banner、目录 UI | 23 / 23 |
| 原剧情解析、四份实际剧情、布局切换、阅读器与反应预览 | 28 / 28 |
| M4A 解码、视频、暂停恢复、缺音频回退及长按行为 | 11 / 11 |
| 两份修改版 Spine 资源 | 2 / 2 |
| 脚本与场景加载 | 34 个通过，0 个失败 |
| 工作台启动 | 通过 |

最终日志经 Godot skill 的日志解析器检查，错误、解析错误和警告均为 0，详见 `logs/validation_summary.json`。原生操作系统鼠标点击未单独人工验收；窗口与按钮回调、真实资源加载和渲染均已实际运行。

界面截图：`logs/launcher.png`、`logs/catalog_produce.png`、`logs/catalog_support.png`、`logs/catalog_events.png`、`logs/catalog_skills.png`、`logs/catalog_records.png`、`logs/spine_viewer.png`。

已确认支援技能剧情为 64 份，合并的是展示分类，原始剧情路径不变。特殊活动与马拉松活动的 albumId 分开处理；没有匹配图片时保留文字入口。
