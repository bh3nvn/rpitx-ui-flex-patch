# rpitx-ui FLEX 功能补丁

给 rpitx-ui 增加 FLEX 协议支持（`piflex` 命令 + 包装脚本）。已对齐最新 rpitx-ui 源码（per-module CMakeLists + `rpitx::` 命名空间）。

## 对齐的上游版本

- 上游仓库：<https://github.com/IgrikXD/rpitx-ui>
- 对齐 tag：`rpitx-ui-stable-1.64`（commit `eca4ee1`）
- 同时兼容其后的 master commit `3e6fd4e`（`-Wall -Wextra` 等）
- 已适配的上游变化：`rpitx::runtime` 命名空间与 `rpitx_runtime_utils` target（原 `realtime`）、
  `ScopedCarrierPllLoopGains`（1.64 PLL 环路增益）、`TransmitterLock`、`installStopSignalHandlers`、
  `rpitx::cli::secondsText`、`-Wall -Wextra -Wimplicit-fallthrough -Wtype-limits` 编译选项。
- `flex.patch` 基于上述上游源码生成，请先 `git checkout rpitx-ui-stable-1.64`（或匹配的 commit）再应用。

> 附：`src/piflex/tinyflex.h` 的 FLEX 编码器源自 [tinyflex](https://github.com/Theldus/tinyflex)（Unlicense）；
> 补丁其余部分与上游 rpitx-ui 一致，采用 GPL-3.0。

## 文件

| 文件 | 说明 |
|---|---|
| `flex.patch` | rpitx-ui 的 git 补丁（新增 `src/piflex/` 4 个文件 + `src/CMakeLists.txt` 加一行 `add_subdirectory(piflex)`） |
| `flex-ui.sh` | 发送消息的包装脚本（漫游/非漫游/SSID） |
| `flex-cn.sh` | 中文寻呼脚本（GB2312 CG-ROM 编码，同样支持漫游/SSID） |
| `flex_scan_frame.sh` | 按帧号扫码（每帧批量 21 个 capcode） |
| `flex_scan_range.sh` | 按 capcode 范围扫码（自动按帧分组） |

## 重新安装步骤

```bash
# 1. 拿一份干净的 rpitx-ui（已 clone 则跳到第 2 步），并切到对齐的版本
git clone https://github.com/IgrikXD/rpitx-ui
cd rpitx-ui && git checkout rpitx-ui-stable-1.64   # 或 3e6fd4e

# 2. 打补丁
cd rpitx-ui
git apply /path/to/flex.patch

# 3. 配置 + 编译 + 安装
cmake -B build -S .
cmake --build build -j
sudo cmake --install build

# 4. 把脚本放到方便的地方并加执行权限
install -m755 /path/to/flex-ui.sh ~/bin/flex-ui
install -m755 /path/to/flex-cn.sh ~/bin/
install -m755 /path/to/flex_scan_frame.sh ~/bin/
install -m755 /path/to/flex_scan_range.sh ~/bin/
```

## 快速使用

```bash
# 非漫游机（30B）：单帧，加 -e 保证收到
flex-ui -f 278.0 -a <capcode> -i -e '消息内容'

# 漫游机（24B，NID）：10 帧 NID 预热 + 数据帧
flex-ui -f 278.0 -a 143 -r -i -e -nid 2025479-7-7 '消息内容'

# 同频同播（SSID）：5 帧 SSID 预热 + 数据帧（NID 与 SSID 互斥，二选一）
# 注意：-ssid 填发射机界面显示的值，脚本会自动做 LID/Zone 位序反转
flex-ui -f 278.0 -a 22045 -r -i -e -ssid 460-197-00 '消息内容'

# 中文（flex-cn.sh，同样支持 -ssid / -nid / -r / -e）
flex-cn.sh -f 278.0 -a <capcode> -r -i -e -ssid 460-197-00 '你好'

# 扫码找 capcode
flex_scan_frame.sh 109                # 按帧号 109 扫
flex_scan_range.sh 100 500            # 按 capcode 范围扫
```

## 关键参数

- `-f` 频率（MHz 或 Hz）
- `-a` capcode：短地址 1~1933312，信息服务中心 2009088~2029599，长地址 2101249~4297068542
- `-r` 漫游（24B 漫游机加；30B 非漫游机不加）
- `-i` 反极性（换两个音调）
- `-e` 发送 ERS（紧急重同步；短突发建议加）
- `-nid nid-mult-svc` 网络地址 / 乘数 / 服务区（漫游机用），如 `-nid 2028888-1-1`；mult/svc 可省略（默认 0）
- `-T` NID Traffic Management Flag，默认 0xF（所有流量组）
- `-ssid country-lid-zone` 同频同播系统 ID（Simulcast System ID）。**填发射机界面显示的值**（如 `460-197-00`），脚本自动做 LID/Zone 位序反转成 FLEX 编码值

> 说明：
> - **非漫游机**：发 1 帧，加 `-e` 保证同步收到。
> - **漫游机（NID）**：发 10 帧 NID 预热（数据帧前，跨 cycle 回绕）+ 1 帧数据，对齐市售发射器；capcode 与 NID 别落在同一帧。
> - **同频同播（SSID）**：发 5 帧 SSID 预热 + 1 帧数据。结构：预热帧 = SSID1(LID+Zone) + SEC:ALN 填充；数据帧 = SSID1 + SSID2(Country+TMF) + 消息。SSID1 每帧都带，SSID2 只在数据帧带，TMF 固定 0xF。**NID 与 SSID 互斥，二选一**（市售发射器也是单独开）。
> - **SSID 位序反转**：发射机界面把 LID/Zone 按「LID 高 9 位 + Zone 低 5 位」显示（如 197/0），而 FLEX 协议按「LID 低 9 位 + Zone 高 5 位」编码（160/12）。脚本自动转换，用户直接填界面值即可。
