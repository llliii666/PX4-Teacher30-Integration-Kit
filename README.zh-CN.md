# PX4 Teacher30/F2 轻量集成工具包

[English](README.md) · [AI 安装协议](AI_INSTALL.md) ·
[发布 manifest](manifest/release.json) · [实际验证证据](evidence/SMOKE_EVIDENCE.md)

本仓库只发布**经过验证的 Teacher30/F2 PX4 修改部分**，不重复发布完整 PX4，
也不包含模型权重。它把一个经过内容校验的标准 Git 补丁应用到精确的官方
PX4 `v1.18.0-beta1` 源码。

> [!WARNING]
> 当前版本仅用于 PX4 SITL 和 Gazebo stock `gz_x500`，没有验证 HITL、
> 真实飞行器或 Sim2Real。

## 文件应该放在哪里

建议把集成工具包、PX4 和模型分开放置：

```text
<工作目录>/
├── teacher30-kit/                 # 本轻量 GitHub 仓库
├── PX4-Teacher30/                 # 官方 PX4，补丁应用到这里
└── checkpoints/
    └── teacher30-f2.zip           # 用户明确选择的外部模型 ZIP
```

应用补丁后，所有集成源码都会出现在 `PX4-Teacher30/` 内正确的 PX4 路径。
模型 ZIP 继续放在 PX4 外部；也可以显式放进 PX4 已忽略的 `local_models/`
目录，但绝不能复制进本工具包。

## 五步完成安装

### 1. 下载精确的官方 PX4 版本

```sh
cd <工作目录>

git clone \
  --branch v1.18.0-beta1 \
  --single-branch \
  --depth 1 \
  https://github.com/PX4/PX4-Autopilot.git \
  PX4-Teacher30
```

必须对应以下官方 commit：

```text
fd132028513748238be1762e57893bbca9fcf179
```

不要使用其他 tag、分支或更新的 `main`。即使 Git 在错误版本上也可能勉强
应用文本补丁，安装脚本仍会主动拒绝任何不同 commit。

### 2. 在 PX4 旁边下载本工具包

```sh
git clone \
  https://github.com/llliii666/PX4-Teacher30-Integration-Kit.git \
  teacher30-kit
```

此时 `<工作目录>` 下应有并列的 `PX4-Teacher30/` 和 `teacher30-kit/`。

### 3. 创建 PX4 开发分支并应用补丁

```sh
cd <工作目录>/PX4-Teacher30
git switch -c teacher30-f2

../teacher30-kit/scripts/apply.sh --px4 "$PWD"
../teacher30-kit/scripts/verify.sh --px4 "$PWD"
```

`apply.sh` 在修改真实 PX4 工作树之前会检查：

- 参数指向 PX4 仓库根目录；
- `HEAD` 精确等于上面的官方 commit；
- tracked、staged 和 untracked 状态完全干净；
- 没有未结束的 merge/rebase/cherry-pick；
- 补丁 SHA-256 正确；
- 补丁可在无 whitespace 错误的情况下应用；
- 使用临时 index 预演后得到经过验证的目标 Git tree。

之后脚本才使用 `git apply --index` 应用补丁。修改会留在暂存区供用户审阅，
但不会自动创建 commit，因此不要求先配置 Git 姓名和邮箱。正确结果是：

```text
target tree: 7b8ff06e2c8d590eb4baf49061ee57ceb36ce891
```

如需审阅：

```sh
git diff --cached --stat
git diff --cached
```

### 4. 初始化官方 PX4 子模块

```sh
git submodule update --init --recursive
```

Teacher30 补丁没有修改 `.gitmodules` 或任何 submodule gitlink。Gazebo
models 仍使用官方版本，本工具包不会重复发布这些内容。

如果这是新的构建环境，现在安装标准 PX4 Ubuntu SITL 依赖：

```sh
bash Tools/setup/ubuntu.sh --no-nuttx
```

### 5. 明确选择并导出模型

工具包和补丁不包含 ZIP、`policy.pth`、critic、optimizer 或生成的 Actor
权重。任何脚本都不会扫描文件系统或自动选择“最新模型”。

PX4 环境安装脚本不会安装 PyTorch。应明确选择一个可导入 PyTorch 和 NumPy
的专用 Python；归档记录的环境为 Python `3.10.12`、Stable-Baselines3
`2.7.0`、PyTorch `2.5.1+cu121`、NumPy `2.2.6`。新建环境时请按
[PyTorch 官方环境说明](https://pytorch.org/get-started/locally/)选择适合本机的
安装方式。本工具包不会自动安装 Python 包。

操作者必须同时明确填写 Python 和 checkpoint 路径：

```sh
cd <工作目录>/PX4-Teacher30
PYTHON_WITH_TORCH='/可用Python的绝对路径'
MODEL_ZIP='/绝对路径/你明确选择的模型.zip'

sha256sum "$MODEL_ZIP"
"$PYTHON_WITH_TORCH" -c \
  'import torch, numpy; print(torch.__version__, numpy.__version__)'

"$PYTHON_WITH_TORCH" Tools/teacher30/export_f2_actor.py "$MODEL_ZIP"
"$PYTHON_WITH_TORCH" Tools/teacher30/export_f2_actor.py "$MODEL_ZIP" --check
"$PYTHON_WITH_TORCH" Tools/teacher30/test_f2_actor_parity.py "$MODEL_ZIP"
```

ZIP 名称和目录可以不同，但内容必须匹配当前支持的 F2 归档：

```text
ZIP SHA-256:
239ebd00a31ea67865ec47167cb6d208efa431351b0fdcd8026adb168be5c19f

ZIP 根目录 policy.pth SHA-256:
56efd92de1473af9fbc6c8b390a5c4837c8ea396aa04368a1481d3d47f8f1f53

规范化 Actor SHA-256:
5632880d34a0dbf19f648a7e094f53b9c1c422773be478f5f2b457b8e0117533
```

### 模型需要解压吗？

不需要。导出器直接把 ZIP 根目录中唯一的 `policy.pth` 读取到内存，使用 CPU
`torch.load(..., weights_only=True)`，不会在磁盘上解压归档。

唯一生成的构建输入是：

```text
<工作目录>/PX4-Teacher30/src/modules/mc_nn_control/teacher30_actor_weights.hpp
```

该文件已被补丁后的 PX4 `.gitignore` 排除，绝不能提交。当前没有受支持的
“手工解压 `policy.pth` 后放置到某目录”流程；复制到 `src/` 也不会生效。
解压后重新打包会改变 ZIP 哈希，因此会被拒绝。

如果希望把模型放在 PX4 目录内，可明确使用已忽略的目录：

```sh
mkdir -p local_models/teacher30/f2
cp "$MODEL_ZIP" local_models/teacher30/f2/model.zip
MODEL_ZIP="$PWD/local_models/teacher30/f2/model.zip"
```

## 构建和启动 Gazebo

只构建：

```sh
make px4_sitl_neural
```

需要正常 Gazebo 图形界面时，可以先打开 QGroundControl，再执行：

```sh
make px4_sitl_neural gz_x500
```

是的：没有添加 `HEADLESS=1` 时，Gazebo 默认会显示 GUI。无界面运行使用：

```sh
HEADLESS=1 make px4_sitl_neural gz_x500
```

在 WSL 中，如果编译命令出现 `/mnt/.../Anaconda/Library/include` 等 Windows
路径，应显式使用 Linux 构建工具：

```sh
env -u CMAKE_PREFIX_PATH -u CONDA_PREFIX \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  make px4_sitl_neural gz_x500
```

模型导出应显式调用带 PyTorch 的 Python，不要为了找 Python 而把 Windows
Anaconda 重新加入 CMake 环境。

## 使用 Teacher30 完成小范围演示

先由标准 PX4 控制器起飞：

```sh
commander takeoff
mc_nn_control status
```

等待约 1 m 的稳定悬停。状态会打印动态分配的 Teacher30 命令，例如：

```text
Teacher30 mode: commander mode ext1 (...)
```

必须使用本次实际打印的 `extN`，不能固定写死 `ext1`：

```sh
commander mode extN
```

如果使用有效且居中的 QGroundControl 摇杆，先保持至少 10 秒居中，再只使用
小 pitch。首版要求居中式 throttle 轴。

没有摇杆时，在起飞前于第二终端启动确定性输入脚本：

```sh
cd <工作目录>/PX4-Teacher30
python3 Tools/teacher30/send_pitch_pulse.py --lead-in 60
```

脚本会发送居中 manual input、一次小 `+0.2` pitch 脉冲，之后持续居中直到
按 `Ctrl-C`。它不会解锁、起飞、切模式、降落或上锁。本项目没有键盘飞行
映射。如果准备过程超过 60 秒，应停止并重新启动脚本，不要在脉冲已经结束
后才切入 Teacher30。

正常退出和降落：

```sh
commander mode posctl
commander land
```

## 补丁究竟修改了什么

单一补丁表示 26 个 PX4 tracked 文件，共新增 4,480 行、删除 694 行。
补丁 SHA-256：

```text
920f2973f478f897c298fbc2d440d529bfd901b1c86acbec7c019131f56accef
```

应用后在 PX4 中的重要位置：

| PX4 路径 | 用途 |
| --- | --- |
| `src/modules/mc_nn_control/` | 原生 Actor、30D 参考、x500 adapter、PX4 模式壳 |
| `Tools/teacher30/` | 导出器、parity、演示脚本和详细文档 |
| `msg/NeuralControl.msg` | 30D 观测和 4D Actor debug telemetry |
| `README.md`、`README.zh-CN.md` | 集成后 PX4 仓库的用户入口 |
| `.gitignore` | 排除本地模型和生成 Actor header |

补丁复用 PX4 external mode、`Sticks`、WorkQueue、`DirectActuators`、
`ActuatorMotors`、Gazebo bridge 和 stock x500。它不修改 `mc_raptor`，也
不新增自定义 SDF 或 Gazebo plugin。

完整文件清单和来源见 [`manifest/release.json`](manifest/release.json)。
应用前也可以查看：

```sh
git apply --stat ../teacher30-kit/patches/teacher30-f2-v0.1.0.patch
```

## 当前模型限制

当前不是通用 checkpoint loader。导出器只接受
[`models/f2-safe.json`](models/f2-safe.json) 中锁定的 F2 safe Actor。其他
训练阶段必须有独立 manifest、观测/动作合同审计、10,000 向量 parity、构建
和 Gazebo 证据。AI 不得通过修改预期哈希或选择相似文件名让另一个 ZIP
“通过”。

## 已验证结果

最终补丁 target tree 已从官方 PX4 基线完成重放和构建。其飞控实现于
2026-08-20 使用 runtime commit
`e334fd9a73ed1e384bf0dc78738a68cdb822a018` 完成 Gazebo 飞行；之后的发布
commit `c082128344a949db31d2127dbdd2ac23af3e7906` 只改变文档、归属说明、
模型外置包装和缺少权重时的构建诊断，不改变已测试的控制链：

- PyTorch/C++ 10,000 向量 parity：PASS，最大误差
  `8.40425491e-06`；
- clean `px4_sitl_neural` 构建：PASS；
- 独立 `px4_sitl_raptor` 回归构建：PASS；
- 标准控制器起飞到约 1 m：PASS；
- Teacher30 Active `58.572 s`：PASS；
- 初始居中 `37.800 s`：PASS；
- 前 10 秒最大水平半径 `0.034686 m`；
- Active 高度 `0.970814..1.017476 m`；
- 正 pitch 方向和 BRAKE→HOLD 回中：PASS；
- 进入 PX4 failsafe 的样本数：`0`；
- 正常切回 Position、降落并自动上锁：PASS。

ULog 身份和证据边界见
[`evidence/SMOKE_EVIDENCE.md`](evidence/SMOKE_EVIDENCE.md)。

## 交给 AI 配置

必须给 AI 四个明确绝对路径：

```text
KIT_ROOT=<本仓库绝对路径>
PX4_ROOT=<干净官方 PX4 仓库绝对路径>
PYTHON_WITH_TORCH=<可导入PyTorch的Python绝对路径>
MODEL_ZIP=<明确选定 F2 ZIP 的绝对路径>
```

然后把 [`AI_INSTALL.md`](AI_INSTALL.md) 交给它。协议禁止扫描 checkpoint、
自动选择模型、放宽哈希、手工解压 `policy.pth`、未经授权执行飞行动作，以及
把未执行测试写成 PASS。

## 安全和 `NOT RUN` 边界

首版尚未建立：

- roll、collective/throttle 或 yaw 飞行验收；
- 真实 Gazebo post-dynamics rotor joint feedback；
- 匹配训练机体的自定义 SDF；
- 完整 fault-injection 测试；
- HITL、实机、真实飞行安全或 Sim2Real 有效性。

stock x500 adapter 是近悬停加速度等效原型，不是训练机体的精确物理复刻。

## 许可证和来源

本工具包和补丁采用 [BSD 3-Clause License](LICENSE)。补丁应用于使用者另外
取得的官方 PX4 源码；固定的 upstream 来源见 [`UPSTREAM.md`](UPSTREAM.md)。
Teacher30 模型 ZIP 和生成 Actor 权重均不在本仓库中分发。
