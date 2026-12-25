#!/bin/bash
# Build the POCO X3 NFC (surya) boot chain from this tree.
#
#   ./build-surya.sh diag   shim-only diagnostic image (NO kernel needed)
#                           -> out/surya-shim-diag.img
#   ./build-surya.sh full   kernel payload (kernel + surya ADT + boot-args) + shim
#                           -> out/surya-ios-boot.img
#
# Inputs expected in the tree (ignored by git, per .gitignore):
#   dtb/boot_unpacked/dtb            surya DTB (from the phone's stock boot/recovery image)
#   xnu/out/kernel.development.sweet XNU Mach-O built by the GitHub Actions workflow
#                                    (kernel.development.surya is accepted too)
#   research/ipsw-x/d22ap.adt        optional: /product node from the iPhone X DeviceTree
#
# Nothing here flashes the phone. Test with: fastboot boot out/<image>
set -euo pipefail
cd "$(dirname "$0")"

DTB=dtb/boot_unpacked/dtb
KERNEL=""
ADT=shim/out/surya.adt

# Boot-args for the first iOS boot attempt on surya.
# sweettouch=0 is mandatory: the sweet Goodix driver at GENI I2C 0xa84000 must not
# probe surya, whose touch controller is a Novatek NVT-ts-spi on QUP SE0 (0x88000).
CMDLINE='debug=0xc serial=3 cpus=6 keepsyms=1 -enable_kprintf_spam -noprogress rd=ufsroot0 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin ufsrw=1 rootrw=1 launchd_unsecure_cache=1 wdt=-1 sweetfb_noconsole=1 sweetfb_hz=30 sweettouch=0'

mode=${1:-diag}
if [ ! -f "$DTB" ]; then
	echo "error: $DTB missing (unpack the phone's stock boot/recovery image into dtb/boot_unpacked/)" >&2
	exit 1
fi
mkdir -p shim/out out

case "$mode" in
diag)
	bash shim/build.sh
	cp shim/out/shim-boot.img out/surya-shim-diag.img
	sha256sum out/surya-shim-diag.img
	;;
full)
	for k in xnu/out/kernel.development.sweet xnu/out/kernel.development.surya; do
		[ -f "$k" ] && KERNEL=$k && break
	done
	if [ -z "$KERNEL" ]; then
		cat >&2 <<'EOF'
error: XNU kernel not found in xnu/out/.
The kernel is built only on macOS GitHub runners (.github/workflows/xnu.yml);
it cannot be compiled on Linux. Put the built Mach-O kernel at
xnu/out/kernel.development.sweet (artifact "xnu-kernel" from the workflow), then re-run.
EOF
		exit 1
	fi
	python3 tools/mkadt.py "$ADT" --highmem
	python3 tools/mkpayload.py "$KERNEL" "$ADT" shim/out/payload.bin --cmdline "$CMDLINE"
	bash shim/build.sh "$PWD/shim/out/payload.bin"
	cp shim/out/shim-boot.img out/surya-ios-boot.img
	sha256sum out/surya-ios-boot.img
	;;
*)
	echo "usage: $0 [diag|full]" >&2
	exit 2
	;;
esac
