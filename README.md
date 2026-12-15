# 轻心记 · MoodLite 2.0

HarmonyOS 原生离线心情日记。**源码候选版，不是应用市场正式包。**

- 今日：轻点一个表情，写入成功后就能看到记录、撤销或补一句。无需打开键盘。
- ＋：选择“此刻的情绪”或“整天的心情”。轻点表情或滑动五档刻度。选好后即可完成，不强制补写。
- 记录：同一天可以有多条瞬时记录和一份整天总结。再次选择已有总结会打开原文，编辑不会新增一份。
- 回顾：按月切换“此刻 / 整天”，日历、详情、比例、常见感受和关联事件只计算所选类型。当天的整体感受由自己填写，不是几次速记的平均值。
- 设置：纸白或墨黑两种外观，可单独关闭轻振、减少动态效果或减少透明效果；桌面 2×2 卡片只读取情绪摘要，不显示感受词、笔记、标签或位置。

![轻心记 2.0 界面设计示意，非设备截图](docs/moodlite-v2-preview.svg)

## 此刻与整天

- 感受词（如安心、疲惫）和相关事件（如运动、考试）分两组，可多选、可留空。可自定义事件，也可只写笔记。修改后返回前会确认是否放弃。
- 完整新建以打开编辑器时显示的日期和时间为准。夜里跨过零点保存仍归原日。首页速记始终是点下时的“此刻”，补写保留时间和类型。
- 1.0 和较早 2.0 记录没有整天标记，保持原有瞬时语义。旧标签不变，不自动推断感受。卡片取当天最新一条，整天总结加“整天”前缀；连续天数按日期去重。
- 交互参考 [Apple 心理状态指南](https://support.apple.com/zh-cn/guide/iphone/iph6a6decb13/ios) 及 [WWDC24 记录模型](https://developer.apple.com/videos/play/wwdc2024/10109/)。没有复刻原图或接入健康数据。保留原五档整数，在一页内完成记录并按需补充细节，不额外申请权限。

## 界面与资源

不再读取 1.0 的彩色主题偏好，不影响日记和已保留的深色设置。启动窗口、页面、按钮和 2×2 卡片保留中性底色。五枚表情像印在纸上的小色章，从紫藤、杏子到鼠尾草、薄荷和蜂蜜；文字、表情轮廓和读屏说明不依赖颜色。操作用松绿，删除与放弃用红色。日历仍以 −、○、+、± 和文字呈现低落、平静、愉悦与混合心情。四个标签页没有空白占位，＋是独立新建动作。底栏不遮挡列表末尾。

### 操作层的材质

速记卡、选择心情的卡片和底栏使用 ArkUI 中性透底、光边与短按高光。高光只响应按下的位置，松开或取消后恢复，不持续跟踪手指。只有底栏请求半径 8 的背景模糊，滚动卡片不采样背景；纯色底上模糊本身很轻微。列表、日历、笔记与桌面小卡片保留实底。

- 「减少透明效果」切回实底、常规描边，去掉高光、阴影和模糊。「减少动态效果」单独关闭按压高光变化，保留静态材质。
- 这里借鉴 [Apple 的操作与内容分层](https://developer.apple.com/design/human-interface-guidelines/materials)，用 [ArkUI 背景模糊](https://developer.huawei.com/consumer/en/doc/doccenter-references/api/ts-universal-attributes-background/)及[线性渐变](https://developer.huawei.com/consumer/cn/doc/HarmonyOS-references/ts-universal-attributes-gradient-color/)实现轻量近似，不是 iOS 渲染器或物理折射。以上开关为应用本地设置，不假定系统偏好自动同步。静态图不能证明动态手感与设备性能。

首页取当天数据，记录与回顾只取当前月份。原始数据仍保留在应用内存索引，不夸大为分页数据库。直接比较 main 基线 `3c38e9f` 与 2.0 候选的资源树：两个模块的 media 文件从 53 个、12,346,866 字节变为 24 个、103,755 字节（少约 11.68 MiB）。这是未打包的源文件，不是安装包大小、启动或内存性能。

按下表情时轻微收缩，松开后由实际提交结果决定是否出现选中态和回执。写入成功只请求一次 14 毫秒触感，撤销成功为 8 毫秒，160 毫秒内合并，设备不支持或系统拒绝时不阻塞。回执中的“补一句”复用原记录，不新增一条。减少动态效果后取消按压缩放、进出场位移、标签切换动画和滚动回弹，保留文字和选中提示。实际触感随设备与系统设置不同。

## 开发

使用配套 HarmonyOS SDK 26.0.0 的 DevEco Studio 打开仓库根目录，同步依赖并构建 entry 模块。目标 API 26.0.0；最低兼容 6.0.1(21)。不提交证书、签名密码、SDK 绝对路径或真实日记。旧版覆盖验证必须使用同应用身份与匹配签名，在测试设备上操作，禁止先卸载。

宿主回归使用 Node.js 24、TypeScript 5.9.3 和 Node 内置 SQLite，测试只有虚构样本，不会读取设备日记：

```sh
CHECKS="$(mktemp -d)"
npm install --prefix "$CHECKS" --ignore-scripts --no-audit --no-fund typescript@5.9.3
export MOODLITE_TYPESCRIPT="$CHECKS/node_modules/typescript"
node scripts/verify-offline.mjs
node scripts/verify-lightweight-scope.mjs
node scripts/verify-release-hygiene.mjs
TZ=Asia/Shanghai node --test scripts/*.test.mjs
TZ=America/Los_Angeles node --test scripts/journal-v2.test.mjs
```

## 数据和发布边界

升级时以只读源读取 1.0 记录，逐项校验后在事务中写入新库；旧副本保留在应用沙箱内。2.0 的删除不会擦除旧副本。数据库已有迁移标记时绝不重复导入。应用不需要联网、注册或第三方分析服务。

[发布与兼容性要求](docs/V2-RELEASE.md) · [开发计划](docs/superpowers/plans/2026-12-15-moodlite-2.md)
