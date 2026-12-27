#!/bin/bash
set -euo pipefail

echo "=== 1. Assert padavanonly mt_wifi 7.6.6.1 SAEnguine patches (023~042) are present ==="
PATCH_DIR="package/mtk/drivers/mt_wifi/patches"
for p in \
  025-security-fix-cryptographic-random.patch \
  029-security-reject-unset-personal-pmk.patch \
  030-security-bind-sae-key-to-peer.patch \
  031-security-limit-wps-enrollment.patch \
  032-security-check-ap-controlled-port.patch \
  033-security-normalize-pmf-action-category.patch \
  041-security-sae-transient-state.patch \
  042-security-discard-failed-rsn-negotiation.patch; do
  test -f "$PATCH_DIR/$p" || { echo "ERROR: missing $PATCH_DIR/$p"; exit 1; }
done
echo "All required SAEnguine patches verified in $PATCH_DIR"

echo "=== 2. Pin MT7981 Wi-Fi firmware to exact mt7981-fw-20240823 (matches old 360 T7) ==="
FW_SRC="https://raw.githubusercontent.com/hanwckf/immortalwrt-mt798x/openwrt-21.02/package/mtk/drivers/mt_wifi/files/mt7981-fw-20240823"
FW_DIR="package/mtk/drivers/mt_wifi/files/mt7981-fw-20240823"
mkdir -p "$FW_DIR"
for f in 7981_WACPU_RAM_CODE_release.bin WIFI_RAM_CODE_MT7981.bin mt7981_patch_e1_hdr.bin; do
  curl -fsSL "$FW_SRC/$f" -o "$FW_DIR/$f"
done

cat <<'EOF' | sha256sum -c -
96b35d4bf944f7e21cc85ac97a8471da77a71c2afa8c8bd0631d20c8e832af8a  package/mtk/drivers/mt_wifi/files/mt7981-fw-20240823/7981_WACPU_RAM_CODE_release.bin
98dd939dfeedd1249e68186e42e5e05531a3b96f3f26aa5f40598929a1f4a496  package/mtk/drivers/mt_wifi/files/mt7981-fw-20240823/WIFI_RAM_CODE_MT7981.bin
f6338f757dfd1f6c9693bd7df1949195a282e919a23c509468f4ee37c0ac48ee  package/mtk/drivers/mt_wifi/files/mt7981-fw-20240823/mt7981_patch_e1_hdr.bin
EOF

sed -i 's/^MT7981_FW_DIR :=.*/MT7981_FW_DIR := mt7981-fw-20240823/' package/mtk/drivers/mt_wifi/Makefile
grep -q '^MT7981_FW_DIR := mt7981-fw-20240823$' package/mtk/drivers/mt_wifi/Makefile

echo "=== 3. Upgrade uhttpd to 2026-11-05~93b05e0b (fixes GHSA-788h-w5m4-j5xv & CVE-2026-102338) ==="
UH_MK="package/network/services/uhttpd/Makefile"
sed -i 's/^PKG_SOURCE_DATE:=.*/PKG_SOURCE_DATE:=2026-11-05/' "$UH_MK"
sed -i 's/^PKG_SOURCE_VERSION:=.*/PKG_SOURCE_VERSION:=93b05e0b65d91c23c5aa8fdde378df1f174ec71d/' "$UH_MK"
sed -i 's/^PKG_MIRROR_HASH:=.*/PKG_MIRROR_HASH:=8305c6d4c63aa3c8f6471c55256a378dd9ee3b2898e0b3c096540ba4ec23f2db/' "$UH_MK"
grep -q '^PKG_SOURCE_VERSION:=93b05e0b65d91c23c5aa8fdde378df1f174ec71d$' "$UH_MK"
grep -q '^PKG_MIRROR_HASH:=8305c6d4c63aa3c8f6471c55256a378dd9ee3b2898e0b3c096540ba4ec23f2db$' "$UH_MK"

echo "=== 4. Revert c377f2a dual-cpu-port on 360T7 so lan1-3 + wan bridge cleanly via single eth0 ==="
rm -f target/linux/mediatek/patches-6.6/99999-6168-mt7531-dual-cpu-port.patch
test ! -f target/linux/mediatek/patches-6.6/99999-6168-mt7531-dual-cpu-port.patch

python3 - <<'PY'
import re
from pathlib import Path

p = Path("target/linux/mediatek/dts/mt7981b-qihoo-360t7.dts")
dts = p.read_text(encoding="utf-8")

gmac1_block = """\n\tgmac1: mac@1 {
\t\tcompatible = "mediatek,eth-mac";
\t\treg = <1>;
\t\tphy-mode = "2500base-x";

\t\tfixed-link {
\t\t\tspeed = <2500>;
\t\t\tfull-duplex;
\t\t\tpause;
\t\t};
\t};\n"""

port5_block = """\n\t\tport@5 {
\t\t\treg = <5>;
\t\t\tethernet = <&gmac1>;
\t\t\tphy-mode = "2500base-x";

\t\t\tfixed-link {
\t\t\t\tspeed = <2500>;
\t\t\t\tfull-duplex;
\t\t\t\tpause;
\t\t\t};
\t\t};\n"""

assert gmac1_block in dts, "ERROR: gmac1 block not found in mt7981b-qihoo-360t7.dts"
assert port5_block in dts, "ERROR: port@5 block not found in mt7981b-qihoo-360t7.dts"
dts = dts.replace(gmac1_block, "", 1).replace(port5_block, "", 1)
dts, n = re.subn(r"\n\t\t\tcpu-port = <[56]>;", "", dts)
assert n == 4, f"ERROR: expected 4 cpu-port lines removed, got {n}"
assert "gmac1" not in dts and "cpu-port" not in dts and "port@5" not in dts
assert "port@6" in dts and "ethernet = <&gmac0>;" in dts
p.write_text(dts, encoding="utf-8")
print("Reverted mt7981b-qihoo-360t7.dts to single CPU port (gmac0/eth0)")
PY

echo "=== 5. Add minimal pure-AP secure defaults (uci-defaults) ==="
mkdir -p files/etc/uci-defaults
cat <<'EOF' > files/etc/uci-defaults/99-360t7-ap-defaults
#!/bin/sh
uci set system.@system[0].hostname='360-T7'
uci set system.@system[0].timezone='CST-8'
uci set system.@system[0].zonename='Asia/Shanghai'
uci commit system

# Harden uhttpd (GHSA-788h-w5m4-j5xv / CVE-2026-102338 / script-slot cap)
if uci -q get uhttpd.main >/dev/null; then
  uci set uhttpd.main.redirect_https='1'
  uci set uhttpd.main.max_requests='3'
  uci set uhttpd.main.max_requests_per_source='2'
  uci commit uhttpd
fi

exit 0
EOF
chmod +x files/etc/uci-defaults/99-360t7-ap-defaults

echo "diy-part2 complete"
