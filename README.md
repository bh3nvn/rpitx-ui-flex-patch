# rpitx-ui FLEX Patch

Adds FLEX protocol support to rpitx-ui (the `piflex` command + wrapper scripts). Aligned with the latest rpitx-ui source (per-module CMakeLists + `rpitx::` namespaces).

## Aligned upstream version

- Upstream repository: <https://github.com/IgrikXD/rpitx-ui>
- Aligned tag: `rpitx-ui-stable-1.64` (commit `eca4ee1`)
- Also compatible with the subsequent master commit `3e6fd4e` (`-Wall -Wextra`, etc.)
- Upstream changes already adapted: `rpitx::runtime` namespace and `rpitx_runtime_utils` target (formerly `realtime`),
  `ScopedCarrierPllLoopGains` (1.64 PLL loop gains), `TransmitterLock`, `installStopSignalHandlers`,
  `rpitx::cli::secondsText`, and the `-Wall -Wextra -Wimplicit-fallthrough -Wtype-limits` compile options.
- `flex.patch` was generated against the upstream source above; please `git checkout rpitx-ui-stable-1.64` (or the matching commit) before applying it.

> Note: the FLEX encoder in `src/piflex/tinyflex.h` is derived from [tinyflex](https://github.com/Theldus/tinyflex) (Unlicense);
> the rest of the patch, like upstream rpitx-ui, is GPL-3.0.

## Files

| File | Description |
|---|---|
| `flex.patch` | git patch for rpitx-ui (adds 4 files under `src/piflex/` + one `add_subdirectory(piflex)` line in `src/CMakeLists.txt`) |
| `flex-ui.sh` | message-sending wrapper (roaming / non-roaming / SSID) |
| `flex-cn.sh` | Chinese paging script (GB2312 CG-ROM encoding, also supports roaming / SSID) |
| `flex_scan_frame.sh` | scan by frame number (batch of 21 capcodes per frame) |
| `flex_scan_range.sh` | scan by capcode range (automatically grouped by frame) |

## Installation

```bash
# 1. Get a clean copy of rpitx-ui (skip if already cloned) and check out the aligned version
git clone https://github.com/IgrikXD/rpitx-ui
cd rpitx-ui && git checkout rpitx-ui-stable-1.64   # or 3e6fd4e

# 2. Apply the patch
git apply /path/to/flex.patch

# 3. Build + install with the upstream install script (run from the rpitx-ui directory)
./install.sh

# 4. Install the scripts where convenient and make them executable
install -m755 /path/to/flex-ui.sh ~/bin/flex-ui
install -m755 /path/to/flex-cn.sh ~/bin/
install -m755 /path/to/flex_scan_frame.sh ~/bin/
install -m755 /path/to/flex_scan_range.sh ~/bin/
```

## Quick start

```bash
# Non-roaming pager (30B): single frame, add -e to ensure reception
flex-ui -f 278.0 -a <capcode> -i -e 'message'

# Roaming pager (24B, NID): 10 NID warm-up frames + data frame
flex-ui -f 278.0 -a 143 -r -i -e -nid 2025479-7-7 'message'

# Simulcast (SSID): 5 SSID warm-up frames + data frame (NID and SSID are mutually exclusive, pick one)
# Note: -ssid takes the value shown in the pager programming software; the script performs the LID/Zone bit-order swap automatically
flex-ui -f 278.0 -a 22045 -r -i -e -ssid 460-197-00 'message'

# Chinese (flex-cn.sh, also supports -ssid / -nid / -r / -e)
flex-cn.sh -f 278.0 -a <capcode> -r -i -e -ssid 460-197-00 '你好'

# Scan for capcode
flex_scan_frame.sh 109                # scan by frame number 109
flex_scan_range.sh 100 500            # scan capcode range 100-500
```

## Key parameters

- `-f` frequency (MHz or Hz)
- `-a` capcode: short address 1-1933312, information service 2009088-2029599, long address 2101249-4297068542
- `-r` roaming (use for 24B roaming pagers; omit for 30B non-roaming pagers)
- `-i` inverted polarity (swap the two tones)
- `-e` send the ERS (Emergency Re-Synchronization) preamble (recommended for short bursts)
- `-nid nid-mult-svc` network address / multiplier / service area (for roaming pagers), e.g. `-nid 2028888-1-1`; mult/svc may be omitted (default 0)
- `-T` NID Traffic Management Flag, default 0xF (all traffic groups)
- `-ssid country-lid-zone` Simulcast System ID, e.g. `-ssid 460-197-00`. **Enter the value shown in the pager programming software**; the script automatically performs the LID/Zone bit-order swap into the FLEX encoded value.

> Notes:
> - **Non-roaming pager**: sends 1 frame; add `-e` to ensure reception.
> - **Roaming pager (NID)**: 10 NID warm-up frames (immediately before the data frame, wrapping around the cycle) + 1 data frame.
> - **Simulcast (SSID)**: 5 SSID warm-up frames + 1 data frame. Layout: warm-up frames = SSID1 (LID+Zone) + SEC:ALN fill; data frame = SSID1 + SSID2 (Country+TMF) + message. SSID1 is carried in every frame, SSID2 only in the data frame; TMF is fixed at 0xF. **NID and SSID are mutually exclusive - choose one.**
> - **SSID bit-order swap**: the pager programming software shows LID/Zone as "LID high 9 bits + Zone low 5 bits" (e.g. 197/0), while FLEX encodes "LID low 9 bits + Zone high 5 bits" (160/12). The script converts automatically; just enter the value from the programming software.
