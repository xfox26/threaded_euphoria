#!/usr/bin/env bash
# =============================================================================
# Threaded Euphoria Multi-Version Cross-Platform Benchmark Runner (Linux + WSL2)
# =============================================================================
# Automatically discovers and compares ALL versions under ./bins/ (or a custom
# --bins-root / --versions list), e.g.:
#   bins/v4.1.0/<os>-<arch>/{bin,include}
#   bins/v4.2.0-threaded.3/<os>-<arch>/{bin,include}
#   bins/v4.2.0-threaded.5/<os>-<arch>/{bin,include}
#
# Persistent result caching:
#   results/store/<version>/<os>-<arch>.csv
# Results accumulate cleanly per (version, platform) so future runs can reuse
# cached baselines with --skip-cached or rebuild reports with --compare-only.
#
# Outputs under ./results/:
#   results_<ts>.csv       Unified multi-version comparative CSV
#   report_<ts>.md         Full comparative Markdown report
#   bottlenecks_<ts>.md    Ranked regressions & diagnostic summary
#   report_<ts>.html       Offline interactive HTML5 charts & heatmap dashboard
#   failures_<ts>.log      Logged benchmark failures/timeouts (if any)
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

BINS_ROOT="${BINS_ROOT:-$SCRIPT_DIR/bins}"
OLD_ROOT=""
NEW_ROOT=""
VERSIONS_ARG=""
BASELINE_VER=""
SKIP_CACHED=0
COMPARE_ONLY=0
COOLDOWN_SEC=0
ABBA_MODE=0

TARGET_OS="auto"   # linux | windows | all | auto
TARGET_ARCH="all"  # x86 | x64 | all
MODE="both"        # eui | euc | both
SUITE="all"        # single | parallel | runtime | all
PRESET="--default"
EXTRA_ARGS=()
ALLOW_QEMU=0
KEEP_BIN=0
CASE_TIMEOUT=120

usage() {
	cat <<'EOF'
Usage: ./run_bench.sh [OPTIONS]

Multi-version & caching options:
  --bins-root <dir>   Root containing version subdirs (default: ./bins)
  --versions <list>   Comma-separated versions to run/compare (default: all under --bins-root, sorted)
  --baseline <ver>    Baseline version for comparisons (default: first version in list)
  --skip-cached       Skip (version, plat, mode, script) if already stored in results/store/
  --compare-only      Skip running benchmarks; rebuild reports from results/store/
  --cooldown <sec>    Thermal pause in seconds between scripts (default: 0)
  --abba              Interleave versions A..Z, Z..A to reduce thermal drift

Legacy 2-version override (optional):
  --old-root <dir>    Compare explicit old dir (e.g. ./bins/v4.1.0)
  --new-root <dir>    Compare explicit new dir (e.g. ./bins/v4.2.0-threaded.5)

Target matrix options:
  --os <os>           Target OS: linux | windows | all (default: all on WSL2, linux on native Linux)
  --arch <arch>       Target architecture: x86 | x64 | all (default: all)
  --mode <m>          Execution mode: eui | euc | both (default: both)
  --suite <s>         Benchmark suite: single | parallel | runtime | all (default: all)
  --allow-qemu        Allow qemu-i386 fallback for linux-x86 if host lacks native 32-bit loader
                      (marks exec_env=qemu_i386; disabled by default to avoid skewing x86 vs x64)
  --timeout <sec>     Per-benchmark execution timeout in seconds (default: 120, 0 = disabled)

Workload options:
  --quick             Fast preset (scale=0.25, runs=1, warmup=0)
  --default           Balanced preset (scale=1.0, runs=3, warmup=1)
  --heavy             Heavy preset suited for euc (scale=4.0, runs=3, warmup=1)
  --scale <num>       Explicit workload scale multiplier
  --runs <int>        Explicit timed run count
  --warmup <int>      Explicit warmup run count
  --workers <int>     Explicit worker count (or max workers in PAR-02)
  --sweep             Enable multi-point worker sweep in parallel benchmarks
  --keep-bin          Keep temporary translated executables in build_tmp_*
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--bins-root)    BINS_ROOT="$2"; shift 2 ;;
		--versions)     VERSIONS_ARG="$2"; shift 2 ;;
		--baseline)     BASELINE_VER="$2"; shift 2 ;;
		--skip-cached)  SKIP_CACHED=1; shift ;;
		--compare-only) COMPARE_ONLY=1; shift ;;
		--cooldown)     COOLDOWN_SEC="$2"; shift 2 ;;
		--abba)         ABBA_MODE=1; shift ;;
		--old-root)     OLD_ROOT="$2"; shift 2 ;;
		--new-root)     NEW_ROOT="$2"; shift 2 ;;
		--os)           TARGET_OS="$2"; shift 2 ;;
		--arch)         TARGET_ARCH="$2"; shift 2 ;;
		--mode)         MODE="$2"; shift 2 ;;
		--suite)        SUITE="$2"; shift 2 ;;
		--allow-qemu)   ALLOW_QEMU=1; shift ;;
		--timeout)      CASE_TIMEOUT="$2"; shift 2 ;;
		--quick|--default|--heavy)
			PRESET="$1"; shift ;;
		--scale|--runs|--warmup|--workers)
			EXTRA_ARGS+=("$1" "$2"); shift 2 ;;
		--sweep)        EXTRA_ARGS+=("--sweep"); shift ;;
		--keep-bin)     KEEP_BIN=1; shift ;;
		-h|--help)      usage; exit 0 ;;
		*)
			echo "Unknown option: $1" >&2
			usage >&2
			exit 1 ;;
	esac
done

case "$MODE" in eui|euc|both) ;; *) echo "Invalid --mode '$MODE'" >&2; exit 1 ;; esac
case "$SUITE" in single|parallel|runtime|all) ;; *) echo "Invalid --suite '$SUITE'" >&2; exit 1 ;; esac
case "$TARGET_ARCH" in x86|x64|all) ;; *) echo "Invalid --arch '$TARGET_ARCH'" >&2; exit 1 ;; esac

# Detect WSL2 interop
HAS_WSL_INTEROP=0
if [[ -e /proc/sys/fs/binfmt_misc/WSLInterop ]] || grep -qi microsoft /proc/version 2>/dev/null; then
	HAS_WSL_INTEROP=1
fi

if [[ "$TARGET_OS" == "auto" ]]; then
	if [[ "$HAS_WSL_INTEROP" -eq 1 ]]; then
		TARGET_OS="all"
	else
		TARGET_OS="linux"
	fi
fi
case "$TARGET_OS" in linux|windows|all) ;; *) echo "Invalid --os '$TARGET_OS'" >&2; exit 1 ;; esac

# Build version list and root map
VERSION_NAMES=()
declare -A VERSION_ROOTS=()

if [[ -n "$OLD_ROOT" || -n "$NEW_ROOT" ]]; then
	if [[ -n "$OLD_ROOT" ]]; then
		local_old="${OLD_ROOT%/}"
		vname="$(basename "$local_old")"
		VERSION_NAMES+=("$vname")
		VERSION_ROOTS["$vname"]="$local_old"
	fi
	if [[ -n "$NEW_ROOT" ]]; then
		local_new="${NEW_ROOT%/}"
		vname="$(basename "$local_new")"
		if [[ -z "${VERSION_ROOTS[$vname]+x}" ]]; then
			VERSION_NAMES+=("$vname")
		fi
		VERSION_ROOTS["$vname"]="$local_new"
	fi
elif [[ "$COMPARE_ONLY" -eq 1 ]]; then
	if [[ -n "$VERSIONS_ARG" ]]; then
		IFS=',' read -ra VERSION_NAMES <<< "$VERSIONS_ARG"
	elif [[ -d "$SCRIPT_DIR/results/store" ]]; then
		while IFS= read -r d; do
			VERSION_NAMES+=("$(basename "$d")")
		done < <(find "$SCRIPT_DIR/results/store" -mindepth 1 -maxdepth 1 -type d | sort -V)
	fi
	for vname in "${VERSION_NAMES[@]}"; do
		VERSION_ROOTS["$vname"]="$BINS_ROOT/$vname"
	done
else
	if [[ ! -d "$BINS_ROOT" ]]; then
		echo "ERROR: bins root not found: $BINS_ROOT" >&2
		exit 1
	fi
	if [[ -n "$VERSIONS_ARG" ]]; then
		IFS=',' read -ra VERSION_NAMES <<< "$VERSIONS_ARG"
	else
		while IFS= read -r d; do
			VERSION_NAMES+=("$(basename "$d")")
		done < <(find "$BINS_ROOT" -mindepth 1 -maxdepth 1 -type d | sort -V)
	fi
	for vname in "${VERSION_NAMES[@]}"; do
		vdir="$BINS_ROOT/$vname"
		if [[ ! -d "$vdir" ]]; then
			echo "ERROR: Version directory not found: $vdir" >&2
			exit 1
		fi
		VERSION_ROOTS["$vname"]="$vdir"
	done
fi

if [[ ${#VERSION_NAMES[@]} -eq 0 ]]; then
	echo "ERROR: No versions discovered to benchmark/compare." >&2
	exit 1
fi

if [[ -z "$BASELINE_VER" ]]; then
	BASELINE_VER="${VERSION_NAMES[0]}"
fi

# Helper: does a version support std/thread.e?
version_is_threaded() {
	local root="$1"
	if [[ -f "$root/linux-x64/include/std/thread.e" ]] || \
	   [[ -f "$root/windows-x64/include/std/thread.e" ]] || \
	   [[ -f "$root/linux-x86/include/std/thread.e" ]] || \
	   [[ -f "$root/windows-x86/include/std/thread.e" ]]; then
		return 0
	fi
	return 1
}

# Helper: map benchmark script path -> exact CSV suite tag emitted by that script
script_to_suite() {
	case "$(basename "$1")" in
		01_st_cpu_compute.ex)                echo "st_01_cpu" ;;
		02_st_memory_sequences.ex)           echo "st_02_mem" ;;
		03_st_globals_tls.ex)                echo "st_03_tls" ;;
		04_st_stdlib_realworld.ex)           echo "st_04_stdlib" ;;
		05_st_cooperative_tasks.ex)          echo "st_05_tasks" ;;
		06_st_ffi_callbacks.ex)              echo "st_06_ffi" ;;
		07_st_bottleneck_probes.ex)          echo "st_07_probes" ;;
		08_st_codegen_and_tls_probes.ex)     echo "st_08_codegen" ;;
		09_st_sieve_cow_find.ex)             echo "st_09_sieve" ;;
		01_par_cpu_logical_cores.ex)         echo "par_01_cores" ;;
		02_par_scheduler_oversubscription.ex) echo "par_02_sched" ;;
		03_par_memory_alloc_scaling.ex)      echo "par_03_mem" ;;
		04_par_io_latency_hiding.ex)         echo "par_04_io" ;;
		01_rt_spawn_snapshot_vs_pool.ex)     echo "rt_01_spawn" ;;
		02_rt_ipc_throughput_latency.ex)     echo "rt_02_ipc" ;;
		03_rt_sync_contention_and_frozen.ex) echo "rt_03_sync" ;;
		04_rt_hybrid_mn_tasks_vs_threads.ex) echo "rt_04_hybrid" ;;
		05_rt_try_isolation_cost.ex)         echo "rt_05_try" ;;
		*)                                   echo "" ;;
	esac
}

# Ensure execute bits on Linux binaries and Windows .exe files
if [[ "$COMPARE_ONLY" -eq 0 ]]; then
	for vname in "${VERSION_NAMES[@]}"; do
		root="${VERSION_ROOTS[$vname]}"
		if [[ -d "$root" ]]; then
			for p in linux-x86 linux-x64; do
				if [[ -d "$root/$p/bin" ]]; then
					chmod +x "$root/$p/bin/"* 2>/dev/null || true
					chmod -x "$root/$p/bin/"*.a "$root/$p/bin/"*.cfg 2>/dev/null || true
				fi
			done
			for p in windows-x86 windows-x64; do
				if [[ -d "$root/$p/bin" ]]; then
					chmod +x "$root/$p/bin/"*.exe 2>/dev/null || true
				fi
			done
		fi
	done
fi

# Detect native vs QEMU execution capability for linux-x86
LINUX_X86_RUNNER=""
LINUX_X86_ENV=""
if [[ "$COMPARE_ONLY" -eq 0 ]]; then
	probe_bin=""
	for vname in "${VERSION_NAMES[@]}"; do
		cand="${VERSION_ROOTS[$vname]}/linux-x86/bin/eui"
		if [[ -x "$cand" ]]; then
			probe_bin="$cand"
			break
		fi
	done
	if [[ -n "$probe_bin" ]]; then
		if "$probe_bin" -batch -v >/dev/null 2>&1; then
			LINUX_X86_RUNNER="native"
			LINUX_X86_ENV="native"
		elif [[ "$ALLOW_QEMU" -eq 1 ]] && command -v qemu-i386 >/dev/null 2>&1 && [[ -d /usr/i686-linux-gnu ]]; then
			LINUX_X86_RUNNER="qemu-i386 -L /usr/i686-linux-gnu"
			LINUX_X86_ENV="qemu_i386"
		else
			LINUX_X86_RUNNER="skip"
		fi
	fi
fi

# Build platform list to run
OS_LIST=()
if [[ "$TARGET_OS" == "linux" || "$TARGET_OS" == "all" ]]; then OS_LIST+=("linux"); fi
if [[ "$TARGET_OS" == "windows" || "$TARGET_OS" == "all" ]]; then
	if [[ "$HAS_WSL_INTEROP" -eq 1 ]]; then
		OS_LIST+=("windows")
	else
		echo "WARNING: Windows target requested, but WSL2 interop is not available on this host. Skipping Windows." >&2
	fi
fi

ARCH_LIST=()
if [[ "$TARGET_ARCH" == "x86" || "$TARGET_ARCH" == "all" ]]; then ARCH_LIST+=("x86"); fi
if [[ "$TARGET_ARCH" == "x64" || "$TARGET_ARCH" == "all" ]]; then ARCH_LIST+=("x64"); fi

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
RESULTS_DIR="$SCRIPT_DIR/results"
STORE_DIR="$RESULTS_DIR/store"
BUILD_TMP="$SCRIPT_DIR/build_tmp_$TIMESTAMP"
RAW_CSV="$RESULTS_DIR/results_${TIMESTAMP}.csv"
REPORT_MD="$RESULTS_DIR/report_${TIMESTAMP}.md"
BOTTLENECK_MD="$RESULTS_DIR/bottlenecks_${TIMESTAMP}.md"
REPORT_HTML="$RESULTS_DIR/report_${TIMESTAMP}.html"
FAIL_LOG="$RESULTS_DIR/failures_${TIMESTAMP}.log"
FAIL_COUNT=0
mkdir -p "$RESULTS_DIR" "$STORE_DIR" "$BUILD_TMP"

CSV_HEADER="target,os,arch,exec_env,mode,suite,case,variant,workers,median_s,min_s,mean_s,metric_val,metric_unit,checksum,max_s,stddev_s"

cleanup() {
	rm -f "$SCRIPT_DIR/ex.err"
	if [[ "$KEEP_BIN" -eq 0 ]]; then
		rm -rf "$BUILD_TMP"
	fi
}
trap cleanup EXIT

log_failure() {
	FAIL_COUNT=$((FAIL_COUNT + 1))
	echo "$*" | tee -a "$FAIL_LOG" >&2
}

# Precompile glibc math compatibility shims for legacy upstream Linux archives (64-bit & 32-bit)
OLD_SHIM_64=""
OLD_SHIM_32=""
if [[ "$COMPARE_ONLY" -eq 0 && ( "$MODE" == "euc" || "$MODE" == "both" ) && -f "$SCRIPT_DIR/lib/old_glibc_math_shim.c" ]]; then
	if command -v gcc >/dev/null 2>&1; then
		OLD_SHIM_64="$BUILD_TMP/old_math_shim64.o"
		gcc -O2 -c "$SCRIPT_DIR/lib/old_glibc_math_shim.c" -o "$OLD_SHIM_64"
	fi
	if command -v i686-linux-gnu-gcc >/dev/null 2>&1; then
		OLD_SHIM_32="$BUILD_TMP/old_math_shim32.o"
		i686-linux-gnu-gcc -O2 -c "$SCRIPT_DIR/lib/old_glibc_math_shim.c" -o "$OLD_SHIM_32"
	fi
fi

BENCH_FLAGS=("$PRESET" "--csv")
if [[ ${#EXTRA_ARGS[@]} -gt 0 ]]; then
	BENCH_FLAGS+=("${EXTRA_ARGS[@]}")
fi

store_file_for() {
	local ver="$1" os="$2" arch="$3"
	echo "$STORE_DIR/${ver}/${os}-${arch}.csv"
}

is_cached() {
	local ver="$1" os="$2" arch="$3" mode="$4" script="$5"
	local sf suite
	sf="$(store_file_for "$ver" "$os" "$arch")"
	suite="$(script_to_suite "$script")"
	if [[ ! -f "$sf" || -z "$suite" ]]; then
		return 1
	fi
	awk -F',' -v t="$ver" -v m="$mode" -v s="$suite" 'NR>1 && $1==t && $5==m && $6==s {found=1; exit} END {exit !found}' "$sf"
}

# Replace rows in store file matching (target, mode, suite) from this script's output
record_csv_output() {
	local target="$1" os="$2" arch="$3" exec_env="$4" mode="$5" suite_tag="$6" out="$7"
	echo "$out" | grep -v '^BENCH_CSV|' || true

	local new_rows_file="$BUILD_TMP/new_rows.csv"
	: > "$new_rows_file"
	echo "$out" | grep '^BENCH_CSV|' | while IFS='|' read -r _ suite name variant workers med min mean mval munit chk max_s stddev_s; do
		echo "${target},${os},${arch},${exec_env},${mode},${suite},${name},${variant},${workers},${med},${min},${mean},${mval},${munit},${chk},${max_s:-},${stddev_s:-}" >> "$new_rows_file"
	done

	if [[ ! -s "$new_rows_file" ]]; then
		return
	fi

	local sf
	sf="$(store_file_for "$target" "$os" "$arch")"
	mkdir -p "$(dirname "$sf")"
	if [[ ! -f "$sf" ]]; then
		echo "$CSV_HEADER" > "$sf"
	fi

	local tmp_sf="${sf}.tmp.$$"
	if [[ -n "$suite_tag" ]]; then
		awk -F',' -v t="$target" -v m="$mode" -v s="$suite_tag" \
			'NR==1 || !($1==t && $5==m && $6==s)' "$sf" > "$tmp_sf"
	else
		awk -F',' -v t="$target" -v m="$mode" \
			'NR==1 || !($1==t && $5==m)' "$sf" > "$tmp_sf"
	fi
	cat "$new_rows_file" >> "$tmp_sf"
	mv "$tmp_sf" "$sf"
}

run_with_timeout() {
	if [[ "$CASE_TIMEOUT" -gt 0 ]] && command -v timeout >/dev/null 2>&1; then
		timeout --kill-after=5s "${CASE_TIMEOUT}s" "$@"
	else
		"$@"
	fi
}

run_one_eui() {
	local target="$1" root="$2" os="$3" arch="$4" script="$5"
	local plat="${os}-${arch}"
	local plat_dir="$root/$plat"
	local exec_env="native"
	local cmd_prefix=()
	local suite_tag
	suite_tag="$(script_to_suite "$script")"

	if [[ "$SKIP_CACHED" -eq 1 ]] && is_cached "$target" "$os" "$arch" "eui" "$script"; then
		echo ">>> [$target | $plat | eui] CACHED skip $script"
		return
	fi

	if [[ "$os" == "windows" ]]; then
		exec_env="wsl2_interop"
		local rel_root="${root#$SCRIPT_DIR/}"
		local rel_plat="$rel_root/$plat"
		[[ "$rel_root" == /* ]] && rel_plat="${plat_dir}"
		local eui_exe="$rel_plat/bin/eui.exe"
		if [[ ! -x "$plat_dir/bin/eui.exe" ]]; then
			echo "WARNING: Missing $plat_dir/bin/eui.exe, skipping." >&2
			return
		fi
		echo ">>> [$target | $plat | eui] $script ${BENCH_FLAGS[*]}"
		local out rc=0
		set +e
		out="$(run_with_timeout "$eui_exe" -batch -eudir "$rel_plat" -i lib -i "$rel_plat/include" "$script" "${BENCH_FLAGS[@]}" </dev/null 2>&1)"
		rc=$?
		set -e
		if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
			log_failure "TIMEOUT (${CASE_TIMEOUT}s) [$target | $plat | eui] $script"
			return
		elif [[ "$rc" -ne 0 ]]; then
			echo "$out"
			log_failure "FAIL (rc=$rc) [$target | $plat | eui] $script"
			return
		fi
		record_csv_output "$target" "$os" "$arch" "$exec_env" "eui" "$suite_tag" "$out"
		return
	fi

	# Linux eui
	local eui_bin="$plat_dir/bin/eui"
	if [[ ! -x "$eui_bin" ]]; then
		echo "WARNING: Missing $eui_bin, skipping." >&2
		return
	fi
	if [[ "$arch" == "x86" ]]; then
		if [[ "$LINUX_X86_RUNNER" == "skip" ]]; then
			return
		elif [[ "$LINUX_X86_RUNNER" != "native" ]]; then
			exec_env="$LINUX_X86_ENV"
			read -ra cmd_prefix <<< "$LINUX_X86_RUNNER"
		fi
	fi

	echo ">>> [$target | $plat | eui ($exec_env)] $script ${BENCH_FLAGS[*]}"
	local out rc=0
	set +e
	out="$(run_with_timeout "${cmd_prefix[@]}" "$eui_bin" -batch -eudir "$plat_dir" -i "$SCRIPT_DIR/lib" -i "$plat_dir/include" "$script" "${BENCH_FLAGS[@]}" </dev/null 2>&1)"
	rc=$?
	set -e
	if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
		log_failure "TIMEOUT (${CASE_TIMEOUT}s) [$target | $plat | eui] $script"
		return
	elif [[ "$rc" -ne 0 ]]; then
		echo "$out"
		log_failure "FAIL (rc=$rc) [$target | $plat | eui] $script"
		return
	fi
	record_csv_output "$target" "$os" "$arch" "$exec_env" "eui" "$suite_tag" "$out"
}

run_one_euc() {
	local target="$1" root="$2" os="$3" arch="$4" script="$5"
	local plat="${os}-${arch}"
	local plat_dir="$root/$plat"
	local base suite_tag
	base="$(basename "$script" .ex)"
	suite_tag="$(script_to_suite "$script")"

	if [[ "$SKIP_CACHED" -eq 1 ]] && is_cached "$target" "$os" "$arch" "euc" "$script"; then
		echo ">>> [$target | $plat | euc] CACHED skip $script"
		return
	fi

	local safe_target="${target//[^A-Za-z0-9_.-]/_}"
	local obj_dir="$BUILD_TMP/${safe_target}_${os}_${arch}_${base}_obj"
	mkdir -p "$obj_dir"

	local euc_bin=""
	local euc_prefix=()
	local exec_env="native"
	local run_prefix=()
	local arch_flag="ix86_64"
	local plat_flag="LINUX"
	local cc_prefix=""
	local extra_cflags=""
	local extra_lflags=""
	local out_exe="$BUILD_TMP/${safe_target}_${os}_${arch}_${base}"

	if [[ "$arch" == "x86" ]]; then
		arch_flag="ix86"
	fi

	if [[ "$os" == "windows" ]]; then
		plat_flag="WINDOWS"
		exec_env="wsl2_interop"
		out_exe="${out_exe}.exe"
		if [[ "$arch" == "x86" ]]; then
			cc_prefix="i686-w64-mingw32-"
		else
			cc_prefix="x86_64-w64-mingw32-"
		fi
		if ! command -v "${cc_prefix}gcc" >/dev/null 2>&1; then
			echo "WARNING: ${cc_prefix}gcc not installed, skipping $target $plat euc." >&2
			return
		fi
		euc_bin="$root/linux-x64/bin/euc"
		if [[ ! -x "$euc_bin" ]]; then
			echo "WARNING: Missing host translator $euc_bin for cross-compiling $plat, skipping." >&2
			return
		fi
	else
		plat_flag="LINUX"
		euc_bin="$plat_dir/bin/euc"
		if [[ ! -x "$euc_bin" ]]; then
			echo "WARNING: Missing $euc_bin, skipping." >&2
			return
		fi
		if [[ "$arch" == "x86" ]]; then
			if [[ "$LINUX_X86_RUNNER" == "skip" ]]; then
				return
			elif [[ "$LINUX_X86_RUNNER" != "native" ]]; then
				exec_env="$LINUX_X86_ENV"
				read -ra run_prefix <<< "$LINUX_X86_RUNNER"
				read -ra euc_prefix <<< "$LINUX_X86_RUNNER"
			fi
			if command -v i686-linux-gnu-gcc >/dev/null 2>&1; then
				cc_prefix="i686-linux-gnu-"
			fi
		fi
	fi

	if ! version_is_threaded "$root"; then
		extra_cflags="-Wno-implicit-function-declaration -Wno-incompatible-pointer-types -Wno-int-conversion"
		if [[ "$os" == "linux" ]]; then
			if [[ "$arch" == "x64" && -n "$OLD_SHIM_64" ]]; then
				extra_lflags="-no-pie $OLD_SHIM_64"
			elif [[ "$arch" == "x86" && -n "$OLD_SHIM_32" ]]; then
				extra_lflags="-no-pie $OLD_SHIM_32"
			else
				extra_lflags="-no-pie"
			fi
		fi
	fi

	local euc_args=(
		-batch -silent
		-eudir "$plat_dir" -com "$plat_dir"
		-i "$SCRIPT_DIR/lib" -i "$plat_dir/include"
		-lib "$plat_dir/bin/eu.a"
		-arch "$arch_flag" -plat "$plat_flag" -gcc -con
		-build-dir "$obj_dir" -o "$out_exe"
	)
	if [[ -n "$cc_prefix" ]]; then
		euc_args+=(-cc-prefix "$cc_prefix")
	fi
	if [[ -n "$extra_cflags" ]]; then
		euc_args+=(-extra-cflags "$extra_cflags")
	fi
	if [[ -n "$extra_lflags" ]]; then
		euc_args+=(-extra-lflags "$extra_lflags")
	fi

	echo ">>> [$target | $plat | euc] Translating $script..."
	local tr_out tr_rc=0
	set +e
	tr_out="$("${euc_prefix[@]}" "$euc_bin" "${euc_args[@]}" "$script" </dev/null 2>&1)"
	tr_rc=$?
	set -e
	if [[ "$tr_rc" -ne 0 || ! -x "$out_exe" ]]; then
		echo "$tr_out"
		log_failure "TRANSLATE_FAIL (rc=$tr_rc) [$target | $plat | euc] $script"
		return
	fi

	local run_target="$out_exe"
	if [[ "$os" == "windows" ]]; then
		run_target="${out_exe#$SCRIPT_DIR/}"
	fi

	echo ">>> [$target | $plat | euc ($exec_env)] Running $run_target ${BENCH_FLAGS[*]}"
	local out rc=0
	set +e
	out="$(run_with_timeout "${run_prefix[@]}" "$run_target" "${BENCH_FLAGS[@]}" </dev/null 2>&1)"
	rc=$?
	set -e
	if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
		log_failure "TIMEOUT (${CASE_TIMEOUT}s) [$target | $plat | euc] $script"
		return
	elif [[ "$rc" -ne 0 ]]; then
		echo "$out"
		log_failure "FAIL (rc=$rc) [$target | $plat | euc] $script"
		return
	fi
	record_csv_output "$target" "$os" "$arch" "$exec_env" "euc" "$suite_tag" "$out"
}

run_case_for_target() {
	local target="$1" root="$2" os="$3" arch="$4" script="$5"
	if [[ "$MODE" == "eui" || "$MODE" == "both" ]]; then
		run_one_eui "$target" "$root" "$os" "$arch" "$script"
	fi
	if [[ "$MODE" == "euc" || "$MODE" == "both" ]]; then
		run_one_euc "$target" "$root" "$os" "$arch" "$script"
	fi
	if [[ "$COOLDOWN_SEC" -gt 0 ]]; then
		sleep "$COOLDOWN_SEC"
	fi
}

ABBA_COUNTER=0
run_versions_for_script() {
	local os="$1" arch="$2" script="$3" need_threaded="$4"
	local n="${#VERSION_NAMES[@]}"
	local idx
	local rev=0
	if [[ "$ABBA_MODE" -eq 1 && $((ABBA_COUNTER % 2)) -eq 1 ]]; then
		rev=1
	fi
	ABBA_COUNTER=$((ABBA_COUNTER + 1))
	if [[ "$rev" -eq 0 ]]; then
		for (( idx=0; idx<n; idx++ )); do
			local vname="${VERSION_NAMES[$idx]}"
			local root="${VERSION_ROOTS[$vname]}"
			if [[ -d "$root/${os}-${arch}/bin" ]]; then
				if [[ "$need_threaded" -eq 0 ]] || version_is_threaded "$root"; then
					run_case_for_target "$vname" "$root" "$os" "$arch" "$script"
				fi
			fi
		done
	else
		for (( idx=n-1; idx>=0; idx-- )); do
			local vname="${VERSION_NAMES[$idx]}"
			local root="${VERSION_ROOTS[$vname]}"
			if [[ -d "$root/${os}-${arch}/bin" ]]; then
				if [[ "$need_threaded" -eq 0 ]] || version_is_threaded "$root"; then
					run_case_for_target "$vname" "$root" "$os" "$arch" "$script"
				fi
			fi
		done
	fi
}

HOST_CPU_DESC="$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | xargs || uname -m) ($(nproc) logical CPUs)"
VERSIONS_CSV="$(IFS=','; echo "${VERSION_NAMES[*]}")"

echo "========================================================================"
echo "  Threaded Euphoria Multi-Version Benchmark Matrix Runner"
echo "========================================================================"
echo "Host CPU : $HOST_CPU_DESC"
echo "Load avg : $(cat /proc/loadavg 2>/dev/null || echo n/a)"
echo "Versions : ${VERSION_NAMES[*]} (baseline: $BASELINE_VER)"
echo "Matrix   : OS=${OS_LIST[*]} | Arch=${ARCH_LIST[*]} | Mode=$MODE | Suite=$SUITE"
echo "Flags    : ${BENCH_FLAGS[*]}"
echo "Store    : $STORE_DIR"
if [[ "$SKIP_CACHED" -eq 1 ]]; then echo "Cache    : --skip-cached enabled"; fi
if [[ "$COMPARE_ONLY" -eq 1 ]]; then echo "Action   : --compare-only (no benchmarks executed)"; fi
if [[ "$LINUX_X86_RUNNER" == "skip" ]]; then
	echo "Note     : linux-x86 skipped (no native /lib/ld-linux.so.2; pass --allow-qemu to emulate via qemu-i386)"
elif [[ -n "$LINUX_X86_RUNNER" && "$LINUX_X86_RUNNER" != "native" ]]; then
	echo "Note     : linux-x86 running via '$LINUX_X86_RUNNER' (marked exec_env=$LINUX_X86_ENV)"
fi
echo "========================================================================"
echo ""

# Build ordered list of platforms: e.g. linux-x64, windows-x86, windows-x64
PLATFORMS=()
for os in "${OS_LIST[@]}"; do
	for arch in "${ARCH_LIST[@]}"; do
		if [[ "$os" == "linux" && "$arch" == "x86" && "$LINUX_X86_RUNNER" == "skip" ]]; then
			continue
		fi
		PLATFORMS+=("${os}:${arch}")
	done
done

if [[ "$COMPARE_ONLY" -eq 0 ]]; then
	if [[ ${#PLATFORMS[@]} -eq 0 ]]; then
		echo "ERROR: No runnable (os, arch) targets selected." >&2
		exit 1
	fi

	# 1. Pure Single-Threaded Suite (ALL versions across every selected OS & Arch)
	if [[ "$SUITE" == "single" || "$SUITE" == "all" ]]; then
		for script in single/*.ex; do
			for pa in "${PLATFORMS[@]}"; do
				run_versions_for_script "${pa%%:*}" "${pa##*:}" "$script" 0
			done
		done
	fi

	# 2. Parallel Scaling Suite (only threaded versions with std/thread.e)
	if [[ "$SUITE" == "parallel" || "$SUITE" == "all" ]]; then
		for script in parallel/*.ex; do
			for pa in "${PLATFORMS[@]}"; do
				run_versions_for_script "${pa%%:*}" "${pa##*:}" "$script" 1
			done
		done
	fi

	# 3. Runtime Primitives Suite (only threaded versions with std/thread.e)
	if [[ "$SUITE" == "runtime" || "$SUITE" == "all" ]]; then
		for script in runtime/*.ex; do
			for pa in "${PLATFORMS[@]}"; do
				run_versions_for_script "${pa%%:*}" "${pa##*:}" "$script" 1
			done
		done
	fi
fi

# Merge stored CSVs for selected (versions x selected os/arch) into unified RAW_CSV
echo "$CSV_HEADER" > "$RAW_CSV"
for vname in "${VERSION_NAMES[@]}"; do
	for os in "${OS_LIST[@]}"; do
		for arch in "${ARCH_LIST[@]}"; do
			sf="$(store_file_for "$vname" "$os" "$arch")"
			if [[ -f "$sf" ]]; then
				if [[ "$MODE" == "both" ]]; then
					tail -n +2 "$sf" >> "$RAW_CSV"
				else
					awk -F',' -v m="$MODE" 'NR>1 && $5==m' "$sf" >> "$RAW_CSV"
				fi
			fi
		done
	done
done

# Pick latest threaded linux-x64 eui to generate reports
GEN_EUI=""
GEN_INC=""
for (( i=${#VERSION_NAMES[@]}-1; i>=0; i-- )); do
	vname="${VERSION_NAMES[$i]}"
	root="${VERSION_ROOTS[$vname]}"
	if [[ -x "$root/linux-x64/bin/eui" ]]; then
		GEN_EUI="$root/linux-x64/bin/eui"
		GEN_INC="$root/linux-x64/include"
		break
	fi
done
if [[ -z "$GEN_EUI" ]]; then
	GEN_EUI="$(command -v eui || true)"
fi

if [[ -n "$GEN_EUI" && -x "$GEN_EUI" ]]; then
	"$GEN_EUI" -batch -i "$GEN_INC" "$SCRIPT_DIR/lib/gen_md_report.ex" \
		"$RAW_CSV" "$REPORT_MD" "$BOTTLENECK_MD" \
		"$HOST_CPU_DESC" "Linux+WSL2 ($(uname -m))" \
		"$BASELINE_VER" "$VERSIONS_CSV" \
		"$MODE" "$SUITE" "${BENCH_FLAGS[*]}" </dev/null

	"$GEN_EUI" -batch -i "$GEN_INC" "$SCRIPT_DIR/lib/gen_html_report.ex" \
		"$RAW_CSV" "$REPORT_HTML" \
		"$HOST_CPU_DESC" "Linux+WSL2 ($(uname -m))" \
		"$BASELINE_VER" "$VERSIONS_CSV" \
		"$MODE" "$SUITE" "${BENCH_FLAGS[*]}" </dev/null
fi

echo ""
echo "========================================================================"
echo "  Done! Reports generated:"
echo "    Store dir   : $STORE_DIR"
echo "    CSV         : $RAW_CSV"
echo "    Report MD   : $REPORT_MD"
echo "    Bottlenecks : $BOTTLENECK_MD"
echo "    HTML Charts : $REPORT_HTML"
if [[ "$FAIL_COUNT" -gt 0 ]]; then
	echo "    Failures    : $FAIL_COUNT logged in $FAIL_LOG"
else
	echo "    Failures    : 0"
fi
echo "========================================================================"
