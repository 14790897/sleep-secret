<div align="center">

# 睡眠录音分析

整夜录音，在手机本地把声音分成鼾声、呼吸、咳嗽、梦话等类别，早上给出时间线和统计。

**默认音频不出设备。** 没有账号、没有服务器——装完就能用，分析全在手机上。

唯一的例外是**你自己**去「导出数据」页配上坚果云 / WebDAV：那之后每晚录完会传到**你自己名下**的网盘。这个项目没有自己的服务器，也不会有。

<sub>[中文](README.md) · [English](README.en.md)</sub>

<a href="https://github.com/14790897/sleep-secret/actions/workflows/ci.yml"><img src="https://github.com/14790897/sleep-secret/actions/workflows/ci.yml/badge.svg" alt="CI 状态"></a> <a href="https://github.com/14790897/sleep-secret/releases"><img src="https://img.shields.io/github/v/release/14790897/sleep-secret" alt="最新版本"></a> <a href="https://f-droid.org/packages/com.sleepsecret.sleep_secret/"><img src="https://img.shields.io/f-droid/v/com.sleepsecret.sleep_secret" alt="F-Droid 版本"></a> <a href="https://play.google.com/store/apps/details?id=com.sleepsecret.sleep_secret"><img src="https://img.shields.io/badge/Google%20Play-%E5%B7%B2%E4%B8%8A%E6%9E%B6-3DDC84?logo=googleplay&logoColor=white" alt="Google Play"></a> <a href="LICENSE"><img src="https://img.shields.io/github/license/14790897/sleep-secret" alt="许可"></a>

**文档站**：<https://mygithub.sixiangjia.de/sleep-secret/>（[使用指南](https://mygithub.sixiangjia.de/sleep-secret/guide/) · [看懂报告](https://mygithub.sixiangjia.de/sleep-secret/report/) · [数据与隐私](https://mygithub.sixiangjia.de/sleep-secret/privacy/)）

<img src="docs/screenshots/1-recording-idle.png" width="170" alt="录音页待机：月亮睁着眼"> <img src="docs/screenshots/2-recording-active.png" width="170" alt="录音中：月亮睡着了，飘着 Z"> <img src="docs/screenshots/3-reports.png" width="170" alt="报告列表与评分趋势"> <img src="docs/screenshots/4-report-detail.png" width="170" alt="单晚报告：评分与顶部的鼾声展示门槛"> <img src="docs/screenshots/6-snore-filter.png" width="170" alt="鼾声展示门槛拉到 80%：整份报告跟着变，并写着「还有 69 段更低把握的鼾声没有显示」"> <img src="docs/screenshots/5-detailed-view.png" width="170" alt="详细视图（单独一页）：模型给出的原始 AudioSet 标签与中文对照">

<br>

<img src="docs/screenshots/player-loop.gif" width="240" alt="点开一条鼾声：波形 + 整段时长（183 秒的那一段，音频是 3:05）">

<sub>鼾声<strong>整段</strong>留档，不是截一段——点开能看波形、拖进度、跳着听</sub>

</div>

## 视频介绍

- [基于本地小模型的打鼾睡眠记录开源软件](https://www.bilibili.com/video/BV1etxk65Ea7/)（2:45）——项目总览：动机、端侧推理与报告
- [Sleep Secret｜把夜晚听清楚：整夜录音，手机本地分析](https://www.bilibili.com/video/BV1gWWY6uEjQ/)（3:24）——功能演示与使用流程

比赛项目介绍见 [COMPETITION.md](COMPETITION.md)。

## 装到手机上

<a href="https://f-droid.org/packages/com.sleepsecret.sleep_secret/"><img src="https://f-droid.org/badge/get-it-on.png" alt="Get it on F-Droid" height="60"></a> <a href="https://play.google.com/store/apps/details?id=com.sleepsecret.sleep_secret"><img src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" alt="Get it on Google Play" height="60"></a>

- **F-Droid（推荐）**：<https://f-droid.org/packages/com.sleepsecret.sleep_secret/>。F-Droid 版与 GitHub 版**使用同一签名**，可以互相覆盖升级、不会丢数据；但 F-Droid 的索引更新有延迟，版本可能比 Releases 慢几天。
- **Google Play**：<https://play.google.com/store/apps/details?id=com.sleepsecret.sleep_secret>。Play 版与 F-Droid / GitHub 版**使用同一签名**，但版本号口径不同：Play 版是基号（23501），GitHub / F-Droid 的分架构包是 `基号 ×10 + ABI 位`（arm64 为 235012）。所以**从分架构包换成 Play 版会被系统当作降级拒绝安装**——先在「关于 → 数据导出」导出记录，卸载旧版再装 Play 版并导入；反向从 Play 版换到分架构包（版本号更大）可直接覆盖升级。上架审核需要时间，Play 上的版本可能比 Releases 慢几天。
- **GitHub Releases**：到 [Releases](https://github.com/14790897/sleep-secret/releases) 下载最新一版的
`app-arm64-v8a-release.apk`（绝大多数手机是这个架构），直接安装。除 F-Droid 和 Google Play 外没有上架其他应用商店，
从 GitHub 安装需要允许「安装未知来源应用」。

第一次打开要授予**录音**和**通知**权限；小米、华为这类系统还要把省电策略改成
「无限制」、允许自启动、在最近任务里锁定应用——不设的话整夜录音可能被系统清掉，
早上只会得到一份空报告。

## iOS 版本

**目前没有上架的 iOS 版本。** 代码本身是 Flutter 写的，端侧推理用的
`flutter_onnxruntime` 也声明支持 iOS；真正缺的是 iOS 平台层（后台音频与
权限配置）、一台 iPhone 做整夜真机验证，以及每年 688 元的 Apple 开发者
账号（App Store 上架必需）。

仓库已经带了 `app/ios/` 工程骨架和 CI 的**不签名** iOS 构建检查
（`flutter build ios --no-codesign`，公共仓库的 macOS runner 不占配额），
所以移植者不需要先买 Mac。**欢迎有 Apple 开发者账号的维护者接手**——
在 issue 里开个帖说一声，我们一起把平台层补上。

## 它做什么

睡前点一下开始，第二天早上再点一下结束，当晚的报告会**自动打开**：

（误点开始又立刻结束、分析时长不足 10 秒时，会先问「保留还是删除」，
不会悄悄留下一条空记录；故意的十几秒麦克风测试选「保留」即可。）

- **整夜声音时间线** —— 什么时候有声音、是什么声音、持续多久
- **评分** —— 0–100 的睡眠声音评分（衡量这一夜有多吵），用来跨夜比较；鼾声时长占比是评分构成里的第一项
- **类别分布与每小时分布** —— 哪几个小时动静最大
- **事件明细** —— 每个事件的时间、类别、置信度，鼾声还能点开试听

识别得到的九大类：**鼾声 / 呼吸声 / 咳嗽清嗓 / 喷嚏 / 人声梦话 / 体动床响 / 环境噪音 / 设备噪音 / 静音**。

刻意做的事：

- **录音时看得见电平**。电平条上画了识别阈值线，麦克风有没有在工作、音量够不够，一眼就能看出来——这是排查"整夜录到静音"最直接的手段。
- **不做后处理门控**。录到的每一段都送进模型，取给分最高的那一类。直觉上该加一道"分数不够就别报"的闸门，
  但实测**它什么也不做**——雨声、公鸡叫、真实鼾声、白噪声四份素材上拦截数都是 0，连真实房间底噪都被稳定认成
  「环境噪音」，而那个归类本来就是对的。模型是端到端的打标器，在它后面加阈值需要有真实音频作为依据。
  把握程度改为**在事件列表里直接标出来**：0.93 的鼾声和 0.21 的鼾声不再长得一样。
- **能量门控默认关闭**。它唯一的作用是跳过安静段省算力，实测并没在挡误报（挡误报的是模型自己）。
  一道阈值 + 自适应估计 + 上下界换来的只是"整夜 8 小时里约 11 分钟 CPU"，而那个账是按 PC 速度估的——
  真机没量过，所以先关掉。「关于」页有开关（「安静段跳过」），**门槛能在 30–60 分贝之间调**。
  ⚠️ 调的时候别只看数字：手机放得远、隔着被子时，真实鼾声可能比默认门槛还轻——
  先看录音页那条红线够不够得到，再决定整夜用不用它。
- **鼾声展示门槛**。报告页顶部有个滑块：模型没把握的鼾声可以不显示出来（0–90%，
  0 就是全部显示）。**只影响显示**——录音和分析一个字节都没动，被筛掉的鼾声还在库里、
  片段也还在，拖回 0 就全回来了。
  ⚠️ 筛掉多少会写在滑块下面（「还有 N 段更低把握的鼾声没有显示」）：报告变干净的原因
  必须看得见，不然分不清「今晚真安静」和「被筛掉了」。**报告列表里的评分和趋势
  也按同一个门槛算**（列表顶部会注明），否则同一晚在两处显示两个数。
  （这跟早先删掉的那道固定置信度门控不是一回事：那道是**分析时**替所有人丢窗口，
  实测在真实素材上拦截数为 0、依据还是一批合成白噪声；这个在**展示层**、默认不筛、
  随时可撤销。两者共享的只有「置信度」这个词。）
- **只留事件时间点，不留原始音频**。整夜 16kHz 单声道约 920MB，全存不现实。鼾声片段可以选留——默认开，**整段保留**（不是截一段），约每分钟 1.9MB，存在应用私有目录，卸载即清。梦话片段默认也保留（说话内容的隐私含义不同，可在关于页单独关掉）。某一晚听完之后，可以在报告页**只删这一晚的片段、保留报告**。


## 它不做什么

- **不是医疗器械**，不能用于诊断睡眠呼吸暂停或其他疾病
- **不做睡眠分期**（深睡/浅睡/REM）——那需要体动或心率，纯音频做不到。这里的"睡眠声音评分"只反映**声音吵不吵**，不是睡眠质量
- **没针对你本人校准过**。用的是通用音频事件模型，个体差异会让检出率不一样

## 未来展望：从「听」扩展到「测」

现在的 App 只有麦克风。下一步可以把非接触硬件接进来，把「听声音」扩展成「测生理信号」：

- **60GHz 毫米波雷达**（非接触）：呼吸波形、呼吸暂停候选段、体动与翻身、在床/离床；部分模组还能给心率和体位。
- **BLE 血氧仪**（指夹或戒指）：整夜 SpO₂ 与脉率，用来确认一次呼吸停顿是否伴随 ≥3% 的血氧下降。
- **姿态检测**：胸带 IMU 或雷达多天线，给出仰卧/侧卧时间线，评估体位性风险（仰卧时是否更严重）。

> **进度（2026-11-26）**：三条路线都还没有接入 App。其中「姿态检测」的胸带 IMU 已经做出首板——ESP32-C3 + BMI220，50 Hz 采样、25 Hz BLE 推流，四姿态 + 翻身/未知，Web Bluetooth 3D 演示已上线，Gerber / BOM / CPL 可下单；但**仍未接入 App**，充电、外壳和整夜稳定性未验证。雷达和血氧尚未开始。这一段是计划，不是已有功能。详情见[姿态腰带](https://mygithub.sixiangjia.de/sleep-secret/posture-belt/)。

<a href="https://mygithub.sixiangjia.de/sleep-secret/posture-belt/"><img src="docs/assets/images/posture-belt/web-app.png" width="420" alt="SleepPosture 3D 姿态可视化"></a>

三路数据和音频对齐在同一条时间轴上之后，报告可以新增「体位时间线」「呼吸事件候选」——但措辞始终是**疑似**：**OSA 的 AHI 需要气流 + 血氧 + 觉醒判据，任何单独一路都不够。**

落地顺序（按信息量和成本）：

1. **BLE 血氧**——最小可行的第一步，能确认血氧下降事件。
2. **60GHz 雷达**——非接触呼吸与在床检测；买模组前要确认它能输出**呼吸波形**，而不只是呼吸率。
3. **多天线雷达或腰带**——体位与呼吸努力，用来区分阻塞性与中枢性事件。

前提：

- 每一路都要和 PSG / 家庭睡眠监测（HSAT）做对照，先算事件级灵敏度和特异度；
- 任何「检测呼吸暂停」的宣称，在 NMPA / FDA / MDR 下都属于医疗器械，需要认证；
- 依然不做临床推断：只报测到的信号和「疑似事件」，不报诊断。

## 工作原理

```
麦克风 ──> 16kHz PCM ──> CED-tiny 推理 ──> 事件合并 ──> 报告
                          (端侧)          (取 argmax)
```

模型是 [CED-tiny](https://huggingface.co/mispeech/ced-tiny)（5.5M 参数，AudioSet 预训练），
转成 ONNX 后用 ONNX Runtime 在设备上推理。AudioSet 有 527 个类别，其中 **47 个**
按语义归并成上面那九大类——没归进大类的那些标签不会消失，报告里的
「详细视图」会把它们原样列出来（那正是发现映射错误的地方）。

选 CED-tiny 而不是原始论文里的 AST：AST 是 86M 参数，在手机上跑整夜不现实；
CED-tiny 小一个数量级，整夜跑得动。

## 技术栈

| | |
|---|---|
| 应用 | Flutter 3.47.6 / Dart |
| 推理 | ONNX Runtime（`flutter_onnxruntime`） |
| 录音 | `record` 插件，16kHz 单声道 PCM |
| 保活 | `flutter_foreground_task`，麦克风型前台服务 |
| 存储 | `sqflite`（只存分析结果） |
| 播放 | `just_audio`（事件片段试听） |

架构分三层：UI（MVVM + ChangeNotifier）/ Data（Services + Repositories）/ Domain。
领域层不依赖 Flutter，分析引擎可以脱离界面单独测。

## 开发

### 环境

- Flutter 3.47.6（stable）
- JDK 17
- Android SDK（compileSdk 跟随 Flutter）

### 跑起来

```bash
cd app
flutter pub get
flutter run -d <设备>
```

### 测试

```bash
cd app
flutter analyze
flutter test                                    # 541 个单元测试
flutter test integration_test/all_tests.dart -d <设备>   # 28 个集成测试
```

**集成测试为什么走聚合入口**：`flutter test integration_test`（目录形式）会为每个
测试文件单独构建并安装一次 APK。5 个文件就是 5 轮「构建 → 安装 → 启动 → 卸载」，
实测在 GitHub 托管的模拟器上第 2 轮就把模拟器搞挂了，job 拖到 13 分钟以上。
`all_tests.dart` 是个只做转发的聚合入口，一次构建、一次安装、一次启动，
本地跑完 28 个测试只要 63 秒（实测：Android 模拟器；Windows 桌面 40 秒）。

**需要真实麦克风的测试不在 CI 里**，它们放在 `app/integration_test_hardware/`：

```bash
flutter test integration_test_hardware/real_recorder_flow_test.dart -d <设备>
flutter test integration_test_hardware/microphone_diagnostic_test.dart -d <设备>
flutter test integration_test_hardware/audio_focus_test.dart -d <设备>   # 别的应用抢焦点时录音不能停
```

CI 上的音频全部来自 assets 里的**真实录音回放**（`WavReplayAudioCapture` 注入到
`AudioCapture` 接口上）——不依赖硬件、不联网、时序确定。被换掉的只有
`RecordAudioCapture` 那一层调用 `record` 插件的胶水，它之上的一切都是真代码。

### 端侧模型

模型文件在 `app/assets/models/ced-tiny.onnx`。`ml/` 下是 PC 端的参考实现和
类别映射表，用来核对端侧结果——**两端跑同一个模型，结果应当一致**。

```bash
cd ml
python infer.py     # 跑一段合成的整夜音频，验证整条链路
```

### 文档站

`docs/` 一个目录担两件事：README 用的截图（`docs/screenshots/`）和文档站的源。
配置在 `mkdocs.yml`，用 mkdocs-material + mkdocs-static-i18n 做中英双语，
推到 main 后由 `.github/workflows/docs.yml` 发布。

```bash
pip install mkdocs-material mkdocs-static-i18n
mkdocs build --strict     # 本地验证（CI 跑的就是这条）
mkdocs serve              # 本地预览
```

> ⚠️ 英文页面**必须和中文页面逐一成对**：`docs/en/` 缺了对应文件时，
> 英文站点会在同样的路径下**静默渲染中文内容**——构建不报错，`--strict` 也不失败。
> 写完用下面这条对一下，输出为空才算齐：

```bash
diff <(cd docs && find . -name '*.md' -not -path './en/*' | sort) \
     <(cd docs/en && find . -name '*.md' | sort)
```

## 发版

用 [semantic-release](https://semantic-release.gitbook.io/) 自动化：推到 `main`
之后按提交信息定版本、生成 release notes、构建产物，挂到 GitHub Release 上。

### Release 里有什么

| 产物 | 大小 | 说明 |
|---|---|---|
| `app-arm64-v8a-release.apk` | ~27MB | **现代手机装这个** |
| `app-armeabi-v7a-release.apk` | ~25MB | 较老的 32 位设备 |
| `app-x86_64-release.apk` | ~29MB | 模拟器 |
| `sleep-secret-windows-<版本>.zip` | ~30MB | **测试用途**，见下 |

APK **按 ABI 分包**而不是打一个通用包：通用包约 68MB，分包后每个 25–29MB。
代价是要选对架构——不确定的话，`arm64-v8a` 覆盖绝大多数现代手机。

⚠️ **Windows 包是开发/测试用途。** 整夜录音**可以**用，条件只有一个：**插着电**。

Windows 上不需要 Android 那种前台服务——它防的是系统杀后台，而 Windows 不杀
正在运行的应用。唯一的风险是**系统休眠**：插电时大多数机器默认就不休眠
（实测开发机是「交流 0 秒 = 永不」），但不保证，必要时把电源计划设成「从不休眠」。
**关掉屏幕不影响录音。**

（早先这里写着「不适合整夜录音」——那是把 Android 的机制套到了 Windows 上，
推断错了。）

Windows 产物由单独一个 job 构建（Flutter 的桌面版没法在 Linux 上交叉编译），
排在发版之后并认准刚创建的 tag——这样包里的版本号才对得上。

```
fix:              → patch（1.0.1 → 1.0.2）
feat:             → minor（1.0.1 → 1.1.0）
BREAKING CHANGE:  → major
chore:/docs:/ci:  → 不发版
```

> ⚠️ 提交信息不遵守这个约定时，流水线**不会报错，只是静默地什么都不做**。

CI 有四个 job：静态分析 + 单元测试、Android 模拟器上的集成测试、Windows 桌面版的
集成测试（桌面这条路径和 Android 有几处实质不同，只构建不跑就验证不到），
以及 release 构建。跑在 `ubuntu-latest` 上，只有 Windows 那个是 `windows-latest`。

### ⚠️ 签名密钥

`app/android/sleep-secret-release.jks` 和同目录的 `key.properties` 是**这个应用的身份**。

**弄丢它们就再也无法给已经装过的人推送更新**——只能让所有人卸载重装，
而那会清掉全部睡眠历史。两个文件都已 gitignore，本地留一份，GitHub Secrets 里存一份备份。

换密钥等于换应用身份，代价同上。真要换，记得同步更新
`.github/workflows/release.yml` 里的 `EXPECTED_CERT_SHA256`——
发版流程会拿它校验证书指纹，**签名不符就让发版失败**，
免得发出一个用户装不上的包。

## 实测

真实使用中量到的数字。**每条都带设备和条件**——没有条件的数字没法比较：

| 项目 | 数字 | 条件 |
|---|---|---|
| **整夜耗电** | **6.5 小时 9%** | 2026-10-07 夜，Redmi K80，息屏整夜录音，默认设置（能量门控关着） |

按这个比例，十小时约 14%——**一晚的电量代价可以接受，不用插电**。
它同时验证了前台服务能撑过整夜不被杀（下面「还没验证的事」里原来排第一条的那件事）。

⚠️ 它**答不了**「推理占了多少」：9% 里混着麦克风、CPU 和息屏待机。
所以「能量门控该不该开、该不该删」这个问题，这个数**回答不了**——
它只证明**不改也活得下来**。

⚠️ 一台机器、一个晚上。换 ROM、换机型、开不开片段保留，都可能不一样。

## 还没验证的事

写在这里，免得把它们当成"已经验证过"：

- **整夜保活（多机型）**。已经量到一晚：6.5 小时耗电 9%，前台服务没被杀（见「实测」）。
  但那只是一台小米、一个晚上——换台机器、换个 ROM 结论就可能不一样。
  小米/华为这类 ROM 仍然需要用户手动设置：把省电策略改成「无限制」、允许自启动、
  在最近任务里锁定应用。
- **真实鼾声的检出率**。模型对测试素材里那些**干净的近场录音**很确定
  （核心鼾声得分 0.82~0.97，对照组雨声/鸡叫是 0.000）。但那些是近场——
  手机放在枕边、隔着被子录到的鼾声是什么样，还没有数据。
  （`bandlimited_snore.wav` 是往这个方向造的：削掉 320Hz 以下、压上噪声，
  模拟"手机没放枕边"，它还能拿到 0.87。但那只是**模拟**，不是真机数据。）

## 许可

**GPL-3.0-or-later**，全文见 [LICENSE](LICENSE)。

采用 GPL 而不是更宽松的许可，是因为这个 App 的主张就是「音频不出设备」——
而那句话只有**代码可查**的时候才可信。GPL 保证任何人拿到的版本都能被
审阅、也能被继续改进；换成闭源分支就没法验证了。

## 第三方素材

见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。测试音频已全部换成
**CC0（公共领域）**的真实录音，模型是 **Apache-2.0**，都没有商用限制。
