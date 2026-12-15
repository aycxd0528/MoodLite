# 轻心记 · MoodLite 2.0

HarmonyOS 原生离线心情日记。**源码候选版，不是应用市场正式包。**

- 今日：轻点一个表情，写入成功后就能看到记录、撤销或补一句。无需打开键盘。
- ＋：想慢慢写时选心情，再按需添加笔记和标签。返回会确认未保存的修改。
- 记录：按月和日期浏览，保留同一天的多次记录。
- 统计：日历可读出日期、记录条数和心情；点选查看摘要与标签分布。
- 设置：四套主题和深色模式；桌面 2×2 卡片只读取情绪摘要，不读取笔记、标签或位置。

![轻心记 2.0 界面设计示意，非设备截图](docs/moodlite-v2-preview.svg)

## 开发

使用配套 HarmonyOS SDK 26.0.0 的 DevEco Studio 打开仓库根目录，同步依赖并构建 entry 模块。目标 API 26.0.0；最低兼容 6.0.1(21)。不提交证书、签名密码、SDK 绝对路径或真实日记。旧版覆盖验证必须使用同应用身份与匹配签名，在测试设备上操作，禁止先卸载。

宿主回归使用 Node.js 24、TypeScript 5.9.3 和 Node 内置 SQLite，测试只有虚构样本，不会读取设备日记：

```sh
CHECKS="$(mktemp -d)"
npm install --prefix "$CHECKS" --ignore-scripts --no-audit --no-fund typescript@5.9.3
export MOODLITE_TYPESCRIPT="$CHECKS/node_modules/typescript"
node scripts/verify-offline.mjs
TZ=Asia/Shanghai node --test scripts/*.test.mjs
TZ=America/Los_Angeles node --test scripts/journal-v2.test.mjs
```

## 数据和发布边界

升级时以只读源读取 1.0 记录，逐项校验后在事务中写入新库；旧副本保留在应用沙箱内。2.0 的删除不会擦除旧副本。数据库已有迁移标记时绝不重复导入。应用不需要联网、注册或第三方分析服务。

[发布与兼容性要求](docs/V2-RELEASE.md) · [开发计划](docs/superpowers/plans/2026-12-15-moodlite-2.md)
