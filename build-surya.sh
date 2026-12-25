#!/bin/bash
# Build the POCO X3 NFC (surya) boot chain from this tree.
#
#   ./build-surya.sh diag    shim-only diagnostic image (NO kernel needed)
#                            -> out/surya-shim-diag.img
#   ./build-surya.sh probe   XNU kernel boot test: kernel + surya ADT + READ-ONLY
#                            boot-args (no ufsrw/rootrw, console on framebuffer)
#                            -> out/surya-probe-boot.img
#   ./build-surya.sh full    XNU + iOS root boot: kernel + ADT + rw root args
#                            (only after ios16-root.simg is flashed to userdata)
#                            -> out/surya-ios-boot.img
#
# Inputs expected in the tree (ignored by git, per .gitignore):
#   dtb/boot_unpacked/dtb            surya DTB (from the phone's stock boot/recovery image)
#   xnu/out/kernel.development.sweet XNU Mach-O built by the GitHub Actions workflow
#                                    (kernel.development.surya or xnu/out/artifact/* accepted too)
#   research/ipsw-x/d22ap.adt        optional: /product node from the iPhone X DeviceTree
#
# Nothing here flashes the phone. Test with: fastboot boot out/<image>
set -euo pipefail
cd "$(dirname "$0")"

DTB=dtb/boot_unpacked/dtb
KERNEL=""
ADT=shim/out/surya.adt

# sweettouch=0 is mandatory on surya: the sweet Goodix driver at GENI I2C 0xa84000
# must not probe, surya's touch is a Novatek NVT-ts-spi on QUP SE0 (0x88000).
# probe: read-only, single core (safe fallback), kernel console stays visible.
CMDLINE_PROBE='debug=0xc serial=3 cpus=1 keepsyms=1 -enable_kprintf_spam -noprogress rd=ufsroot0 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin launchd_unsecure_cache=1 wdt=-1 sweettouch=0'
# full: upstream sweet boot-args for the iOS GUI (writable root in userdata).
CMDLINE_IOS='debug=0xc serial=3 cpus=6 keepsyms=1 -enable_kprintf_spam -noprogress rd=ufsroot0 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin ufsrw=1 rootrw=1 launchd_unsecure_cache=1 wdt=-1 sweetfb_noconsole=1 sweetfb_hz=30 sweettouch=0'

mode=${1:-diag}
if [ ! -f "$DTB" ]; then
	echo "error: $DTB missing (unpack the phone's stock boot/recovery image into dtb/boot_unpacked/)" >&2
	exit 1
fi
mkdir -p shim/out out

build_kernel_image() { # $1=cmdline $2=output name
	local cmdline=$1 outname=$2
	for k in xnu/out/kernel.development.sweet xnu/out/kernel.development.surya; do
		[ -f "$k" ] && KERNEL=$k && break
	done
	if [ -z "$KERNEL" ]; then
		KERNEL=$(find xnu/out/artifact -maxdepth 2 -name 'kernel.development.*' -type f 2>/dev/null | head -1 || true)
	fi
	if [ -z "$KERNEL" ]; then
		cat >&2 <<'EOF'
error: XNU kernel not found in xnu/out/.
The kernel is built only on macOS GitHub runners (.github/workflows/xnu.yml);
it cannot be compiled on Linux. Put the built Mach-O kernel at
xnu/out/kernel.development.sweet (or unpack the "xnu-kernel" artifact into
xnu/out/artifact/), then re-run.
EOF
		exit 1
	fi
	# The /product node (d22ap.adt) is optional for a kernel boot test, required
	# for a usable iOS userland (MobileGestalt). mkadt.py picks it up if present.
	python3 tools/mkadt.py "$ADT" --highmem
	python3 tools/mkpayload.py "$KERNEL" "$ADT" shim/out/payload.bin --cmdline "$cmdline"
	bash shim/build.sh "$PWD/shim/out/payload.bin"
	cp shim/out/shim-boot.img "out/$outname"
	sha256sum "out/$outname"
}

case "$mode" in
diag)
	bash shim/build.sh
	cp shim/out/shim-boot.img out/surya-shim-diag.img
	sha256sum out/surya-shim-diag.img
	;;
probe)
	build_kernel_image "$CMDLINE_PROBE" surya-probe-boot.img
	;;
full)
	build_kernel_image "$CMDLINE_IOS" surya-ios-boot.img
	;;
*)
	echo "usage: $0 [diag|probe|full]" >&2
	exit 2
	;;
esac
