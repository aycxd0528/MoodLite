# 轻心记 · MoodLite 2.0

HarmonyOS 原生离线心情日记。**源码候选版，不是应用市场正式包。**

- 今日：轻点一个表情，写入成功后就能看到记录、撤销或补一句。无需打开键盘。
- ＋：想慢慢写时选心情，再按需添加笔记和标签。返回会确认未保存的修改。
- 记录：按月和日期浏览，保留同一天的多次记录。
- 回顾：点日期直接展开当天各条记录，选一条就能看详情。月度摘要和标签分布也在这里。
- 设置：纸白或墨黑两种外观，可单独关闭轻振、减少动态效果；桌面 2×2 卡片只读取情绪摘要，不读取笔记、标签或位置。

![轻心记 2.0 界面设计示意，非设备截图](docs/moodlite-v2-preview.svg)

## 界面与资源

不再读取 1.0 的彩色主题偏好，不影响日记和已保留的深色设置。启动窗口、所有页面及 2×2 卡片均使用中性色。五种心情由轮廓表情、文字和读屏说明共同区分；回顾日历以符号和文字表示心情，不依赖颜色。四个标签页没有空白占位，＋是独立新建动作。底栏不遮挡列表末尾。

首页取当天数据，记录与回顾只取当前月份。原始数据仍保留在应用内存索引，不夸大为分页数据库。直接比较 main 基线 `3c38e9f` 与 2.0 候选的资源树：两个模块的 media 文件从 53 个、12,346,866 字节变为 23 个、103,459 字节（少约 11.68 MiB）。这是未打包的源文件，不是安装包大小、启动或内存性能。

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
