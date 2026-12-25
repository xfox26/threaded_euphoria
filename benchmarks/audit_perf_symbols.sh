#!/usr/bin/env bash
# =============================================================================
# Threaded Euphoria — Static Binary Performance Regression Audit
# =============================================================================
# Audits compiled binaries (Linux x64, Windows x64, Windows x86) for the 5
# structural performance invariants established during optimization Steps 1-5:
#   1. Zero __emutls_get_address calls/refs in Windows eu.a, eui.exe, euc.exe, eub.exe
#   2. Computed-goto unlocked in VM do_exec (>= 50 indirect 'jmp *' instructions)
#   3. Zero _assert / __assert_fail calls in release NewDouble()
#   4. Inline Win32 TEB TLS cached in do_exec (<= 2 %gs:/%fs: reads) and NewDouble (<= 1)
#   5. Zero setjmp / cross-TU attach checks on general_call_back() fast path, and
#      zero cross-TU call to eu_c_routine_count() inside call_c()
#
# Usage:
#   ./audit_perf_symbols.sh                     # audits ./NewBin
#   ./audit_perf_symbols.sh --build-root /path  # audits threadEU/source/build-*
#   ./audit_perf_symbols.sh --new-root /path    # audits custom NewBin layout
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="newbin"
ROOT="$SCRIPT_DIR/NewBin"

while [[ $# -gt 0 ]]; do
	case "$1" in
		--new-root)   MODE="newbin"; ROOT="$2"; shift 2 ;;
		--build-root) MODE="build";  ROOT="$2"; shift 2 ;;
		-h|--help)
			sed -n '2,18p' "$0"
			exit 0 ;;
		*)
			echo "Unknown option: $1" >&2
			exit 2 ;;
	esac
done

PASS=0
FAIL=0
SKIP=0

ok()   { echo "  [PASS] $*"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $*"; FAIL=$((FAIL + 1)); }
skip() { echo "  [SKIP] $*"; SKIP=$((SKIP + 1)); }

resolve_dir() {
	local plat="$1"
	if [[ "$MODE" == "newbin" ]]; then
		echo "$ROOT/$plat/bin"
	else
		echo "$ROOT/build-$plat"
	fi
}

check_eq() {
	local label="$1" actual="$2" expected="$3"
	if [[ "$actual" -eq "$expected" ]]; then
		ok "$label = $actual (expected $expected)"
	else
		fail "$label = $actual (expected $expected)"
	fi
}

check_le() {
	local label="$1" actual="$2" maxv="$3"
	if [[ "$actual" -le "$maxv" ]]; then
		ok "$label = $actual (<= $maxv)"
	else
		fail "$label = $actual (expected <= $maxv)"
	fi
}

check_ge() {
	local label="$1" actual="$2" minv="$3"
	if [[ "$actual" -ge "$minv" ]]; then
		ok "$label = $actual (>= $minv)"
	else
		fail "$label = $actual (expected >= $minv)"
	fi
}

audit_linux_x64() {
	local dir
	dir="$(resolve_dir linux-x64)"
	echo "=== Auditing linux-x64 ($dir) ==="
	if [[ ! -f "$dir/eui" ]]; then
		skip "linux-x64/eui not found"
		return
	fi
	if ! command -v objdump >/dev/null 2>&1; then
		skip "objdump not installed"
		return
	fi

	local jmps asserts cb_cold cc_cnt ff_x87
	jmps=$(objdump -d --disassemble=do_exec "$dir/eui" 2>/dev/null | grep -cE "jmp[q]?\s+\*" || true)
	asserts=$(objdump -d --disassemble=NewDouble "$dir/eui" 2>/dev/null | grep -c "__assert" || true)
	cb_cold=$(objdump -d --disassemble=general_call_back "$dir/eui" 2>/dev/null | grep -cE "setjmp|eu_thread_is_attached|eu_thread_is_foreign" || true)
	cc_cnt=$(objdump -d --disassemble=call_c "$dir/eui" 2>/dev/null | grep -c "call.*eu_c_routine_count" || true)
	ff_x87=$(objdump -d --disassemble=find_from "$dir/eui" 2>/dev/null | grep -c "fldz" || true)

	check_ge "eui do_exec indirect jmp *" "$jmps" 50
	check_eq "eui NewDouble __assert calls" "$asserts" 0
	check_eq "eui general_call_back fast-path cold calls" "$cb_cold" 0
	check_eq "eui call_c cross-TU eu_c_routine_count calls" "$cc_cnt" 0
	check_eq "eui find_from speculative fldz" "$ff_x87" 0
	if [[ -f "$SCRIPT_DIR/../source/buildsys.e" ]]; then
		local unsw
		unsw=$(grep -c -- "-funswitch-loops" "$SCRIPT_DIR/../source/buildsys.e" || true)
		check_ge "source/buildsys.e -funswitch-loops flag" "$unsw" 1
	fi
}

audit_windows() {
	local plat="$1" od="$2" nm="$3" seg="$4" pfx="$5"
	local dir
	dir="$(resolve_dir "$plat")"
	echo "=== Auditing $plat ($dir) ==="
	if [[ ! -d "$dir" ]]; then
		skip "$plat directory not found"
		return
	fi
	if ! command -v "$od" >/dev/null 2>&1 || ! command -v "$nm" >/dev/null 2>&1; then
		skip "$od / $nm not installed"
		return
	fi

	if [[ -f "$dir/eu.a" ]]; then
		local eua_em
		eua_em=$($nm -u "$dir/eu.a" 2>/dev/null | grep -ci "emutls" || true)
		check_eq "eu.a emutls undefined refs" "$eua_em" 0
	else
		skip "$plat/eu.a not found"
	fi

	for bin in eui.exe euc.exe eub.exe; do
		if [[ -f "$dir/$bin" ]]; then
			local em
			em=$($od -d "$dir/$bin" 2>/dev/null | grep -cE "call.*__emutls_get_address" || true)
			check_eq "$bin call __emutls_get_address" "$em" 0
		fi
	done

	if [[ -f "$dir/eui.exe" ]]; then
		local jmps teb_exec teb_dbl asserts cb_cold cc_cnt teb_yield teb_sched teb_run
		jmps=$($od -d --disassemble="${pfx}do_exec" "$dir/eui.exe" 2>/dev/null | grep -cE "jmp[ql]?\s+\*" || true)
		teb_exec=$($od -d --disassemble="${pfx}do_exec" "$dir/eui.exe" 2>/dev/null | grep -c "$seg" || true)
		teb_dbl=$($od -d --disassemble="${pfx}NewDouble" "$dir/eui.exe" 2>/dev/null | grep -c "$seg" || true)
		asserts=$($od -d --disassemble="${pfx}NewDouble" "$dir/eui.exe" 2>/dev/null | grep -c "_assert" || true)
		cb_cold=$($od -d --disassemble="${pfx}general_call_back" "$dir/eui.exe" 2>/dev/null | grep -cE "setjmp|eu_thread_is_attached|eu_thread_is_foreign" || true)
		cc_cnt=$($od -d --disassemble="${pfx}call_c" "$dir/eui.exe" 2>/dev/null | grep -c "call.*eu_c_routine_count" || true)
		teb_yield=$($od -d --disassemble="${pfx}task_yield" "$dir/eui.exe" 2>/dev/null | grep -c "$seg" || true)
		teb_sched=$($od -d --disassemble="${pfx}scheduler" "$dir/eui.exe" 2>/dev/null | grep -c "$seg" || true)
		teb_run=$($od -d --disassemble="${pfx}run_task" "$dir/eui.exe" 2>/dev/null | grep -c "$seg" || true)

		check_ge "eui.exe do_exec indirect jmp *" "$jmps" 50
		check_le "eui.exe do_exec TEB ($seg) loads" "$teb_exec" 2
		check_le "eui.exe NewDouble TEB ($seg) loads" "$teb_dbl" 1
		check_eq "eui.exe NewDouble _assert calls" "$asserts" 0
		check_eq "eui.exe general_call_back fast-path cold calls" "$cb_cold" 0
		check_eq "eui.exe call_c cross-TU eu_c_routine_count calls" "$cc_cnt" 0
		check_le "eui.exe task_yield TEB ($seg) loads" "$teb_yield" 2
		check_le "eui.exe scheduler TEB ($seg) loads" "$teb_sched" 2
		check_le "eui.exe run_task TEB ($seg) loads" "$teb_run" 2
	else
		skip "$plat/eui.exe not found"
	fi
}

audit_linux_x64
audit_windows "windows-x64" "x86_64-w64-mingw32-objdump" "x86_64-w64-mingw32-nm" "%gs:" ""
audit_windows "windows-x86" "i686-w64-mingw32-objdump"   "i686-w64-mingw32-nm"   "%fs:" "_"

echo "========================================================================"
echo "Static Perf Audit Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
echo "========================================================================"
if [[ "$FAIL" -gt 0 ]]; then
	exit 1
fi
exit 0
