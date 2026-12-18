#!/usr/bin/env bash
# =============================================================================
# Threaded Euphoria Benchmark Suite Runner (Linux / Unix)
# =============================================================================
# Runs the included single-thread, parallel scaling, and runtime primitive
# benchmarks directly against the current Threaded Euphoria installation or
# unpacked release package (`eui`, `euc`, or both).
#
# Auto-discovers `eui` / `euc` in order:
#   1) --bin-dir <dir> (or EU_BIN_DIR env var)
#   2) ../../bin/eui               (unpacked release archive layout)
#   3) ../../source/build-linux-x64/eui (repository dev build)
#   4) System PATH (`command -v eui`)
#
# Outputs under ./results/:
#   results_<ts>.csv       Measurements CSV
#   report_<ts>.md         Markdown summary report
#   bottlenecks_<ts>.md    Detailed breakdown report
#   report_<ts>.html       Offline interactive HTML5 charts dashboard
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

BIN_DIR="${EU_BIN_DIR:-}"
INC_DIR="${EU_INC_DIR:-}"
LIB_FILE="${EU_LIB_FILE:-}"

MODE="auto"        # eui | euc | both | auto
SUITE="all"        # single | parallel | runtime | all
PRESET="--default"
EXTRA_ARGS=()
CASE_TIMEOUT=120
KEEP_BIN=0

usage() {
	cat <<'EOF'
Usage: ./run_bench.sh [OPTIONS]

Binary configuration (optional — auto-detected from package/repo/PATH):
  --bin-dir <dir>     Directory containing eui and euc (env: EU_BIN_DIR)
  --inc-dir <dir>     Euphoria include directory (env: EU_INC_DIR; auto-detected)
  --lib <file>        Path to eu.a runtime library for euc (env: EU_LIB_FILE; auto-detected)

Execution options:
  --mode <m>          Execution mode: eui | euc | both (default: both if euc+gcc found, else eui)
  --suite <s>         Benchmark suite: single | parallel | runtime | all (default: all)
  --quick             Fast preset (scale=0.25, runs=1, warmup=0)
  --default           Balanced preset (scale=1.0, runs=3, warmup=1)
  --heavy             Heavy preset suited for euc (scale=4.0, runs=3, warmup=1)
  --scale <num>       Explicit workload scale multiplier
  --runs <int>        Explicit timed run count
  --warmup <int>      Explicit warmup run count
  --workers <int>     Explicit worker count (or max workers in PAR-02)
  --sweep             Enable multi-point worker sweep in parallel benchmarks
  --timeout <sec>     Per-benchmark execution timeout in seconds (default: 120, 0 = disabled)
  --keep-bin          Keep temporary translated executables in build_tmp_*
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--bin-dir)  BIN_DIR="$2"; shift 2 ;;
		--inc-dir)  INC_DIR="$2"; shift 2 ;;
		--lib)      LIB_FILE="$2"; shift 2 ;;
		--mode)     MODE="$2"; shift 2 ;;
		--suite)    SUITE="$2"; shift 2 ;;
		--timeout)  CASE_TIMEOUT="$2"; shift 2 ;;
		--quick|--default|--heavy)
			PRESET="$1"; shift ;;
		--scale|--runs|--warmup|--workers)
			EXTRA_ARGS+=("$1" "$2"); shift 2 ;;
		--sweep)    EXTRA_ARGS+=("--sweep"); shift ;;
		--keep-bin) KEEP_BIN=1; shift ;;
		-h|--help)  usage; exit 0 ;;
		*)
			echo "Unknown option: $1" >&2
			usage >&2
			exit 1 ;;
	esac
done

case "$MODE" in eui|euc|both|auto) ;; *) echo "Invalid --mode '$MODE'" >&2; exit 1 ;; esac
case "$SUITE" in single|parallel|runtime|all) ;; *) echo "Invalid --suite '$SUITE'" >&2; exit 1 ;; esac

# Auto-detect bin directory
if [[ -z "$BIN_DIR" ]]; then
	for cand in "$SCRIPT_DIR/../../bin" "$SCRIPT_DIR/../../source/build-linux-x64" "$SCRIPT_DIR/../../source/build-linux-arm64"; do
		if [[ -x "$cand/eui" ]]; then
			BIN_DIR="$(cd "$cand" && pwd)"
			break
		fi
	done
fi
if [[ -z "$BIN_DIR" ]] && command -v eui >/dev/null 2>&1; then
	BIN_DIR="$(cd "$(dirname "$(command -v eui)")" && pwd)"
fi

if [[ -z "$BIN_DIR" || ! -x "$BIN_DIR/eui" ]]; then
	echo "ERROR: Could not locate 'eui'. Pass --bin-dir <dir> or add Euphoria bin/ to PATH." >&2
	exit 1
fi

# Auto-detect include directory
if [[ -z "$INC_DIR" ]]; then
	for cand in "$SCRIPT_DIR/../../include" "$BIN_DIR/../include" "$BIN_DIR/../../include"; do
		if [[ -f "$cand/std/thread.e" ]]; then
			INC_DIR="$(cd "$cand" && pwd)"
			break
		fi
	done
fi

# Auto-detect eu.a runtime library
if [[ -z "$LIB_FILE" ]]; then
	for cand in "$BIN_DIR/eu.a" "$BIN_DIR/../lib/eu.a"; do
		if [[ -f "$cand" ]]; then
			LIB_FILE="$(cd "$(dirname "$cand")" && pwd)/$(basename "$cand")"
			break
		fi
	done
fi

# Determine host arch label for CSV/reports
UNAME_M="$(uname -m)"
HOST_ARCH="$UNAME_M"
case "$UNAME_M" in
	x86_64|amd64)   HOST_ARCH="x64" ;;
	i386|i686)      HOST_ARCH="x86" ;;
	aarch64|arm64)  HOST_ARCH="arm64" ;;
	armv7*|arm*)    HOST_ARCH="arm" ;;
esac

CAN_EUC=0
if [[ -x "$BIN_DIR/euc" ]] && command -v gcc >/dev/null 2>&1; then
	CAN_EUC=1
fi

if [[ "$MODE" == "auto" ]]; then
	if [[ "$CAN_EUC" -eq 1 ]]; then
		MODE="both"
	else
		MODE="eui"
	fi
elif [[ ( "$MODE" == "euc" || "$MODE" == "both" ) && "$CAN_EUC" -eq 0 ]]; then
	echo "WARNING: euc or gcc not available (euc=$BIN_DIR/euc); falling back to eui." >&2
	MODE="eui"
fi

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
RESULTS_DIR="$SCRIPT_DIR/results"
BUILD_TMP="$SCRIPT_DIR/build_tmp_$TIMESTAMP"
RAW_CSV="$RESULTS_DIR/results_${TIMESTAMP}.csv"
REPORT_MD="$RESULTS_DIR/report_${TIMESTAMP}.md"
BOTTLENECK_MD="$RESULTS_DIR/bottlenecks_${TIMESTAMP}.md"
REPORT_HTML="$RESULTS_DIR/report_${TIMESTAMP}.html"
mkdir -p "$RESULTS_DIR" "$BUILD_TMP"

cleanup() {
	rm -f "$SCRIPT_DIR/ex.err"
	if [[ "$KEEP_BIN" -eq 0 ]]; then
		rm -rf "$BUILD_TMP"
	fi
}
trap cleanup EXIT

echo "target,os,arch,exec_env,mode,suite,case,variant,workers,median_s,min_s,mean_s,metric_val,metric_unit,checksum" > "$RAW_CSV"

BENCH_FLAGS=("$PRESET" "--csv")
if [[ ${#EXTRA_ARGS[@]} -gt 0 ]]; then
	BENCH_FLAGS+=("${EXTRA_ARGS[@]}")
fi

run_with_timeout() {
	if [[ "$CASE_TIMEOUT" -gt 0 ]] && command -v timeout >/dev/null 2>&1; then
		timeout --kill-after=5s "${CASE_TIMEOUT}s" "$@"
	else
		"$@"
	fi
}

record_csv_output() {
	local mode="$1" out="$2"
	echo "$out" | grep -v '^BENCH_CSV|' || true
	echo "$out" | grep '^BENCH_CSV|' | while IFS='|' read -r _ suite name variant workers med min mean mval munit chk; do
		echo "threaded_eu,linux,${HOST_ARCH},native,${mode},${suite},${name},${variant},${workers},${med},${min},${mean},${mval},${munit},${chk}" >> "$RAW_CSV"
	done
}

run_one_eui() {
	local script="$1"
	local inc_args=(-i "$SCRIPT_DIR/lib")
	if [[ -n "$INC_DIR" ]]; then
		inc_args+=(-i "$INC_DIR")
	fi

	echo ">>> [eui] $script ${BENCH_FLAGS[*]}"
	local out rc=0
	set +e
	out="$(run_with_timeout "$BIN_DIR/eui" -batch "${inc_args[@]}" "$script" "${BENCH_FLAGS[@]}" </dev/null)"
	rc=$?
	set -e
	if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
		echo "WARNING: TIMEOUT (${CASE_TIMEOUT}s) in [eui] $script -- skipping." >&2
		return
	elif [[ "$rc" -ne 0 ]]; then
		echo "$out"
		echo "ERROR: [eui] $script failed with exit code $rc" >&2
		exit "$rc"
	fi
	record_csv_output "eui" "$out"
}

run_one_euc() {
	local script="$1"
	local base
	base="$(basename "$script" .ex)"
	local obj_dir="$BUILD_TMP/${base}_obj"
	local out_exe="$BUILD_TMP/${base}"
	mkdir -p "$obj_dir"

	local euc_args=(-batch -silent -i "$SCRIPT_DIR/lib" -build-dir "$obj_dir" -o "$out_exe")
	if [[ -n "$INC_DIR" ]]; then
		euc_args+=(-i "$INC_DIR")
	fi
	if [[ -n "$LIB_FILE" ]]; then
		euc_args+=(-lib "$LIB_FILE")
	fi

	echo ">>> [euc] Translating $script..."
	"$BIN_DIR/euc" "${euc_args[@]}" "$script" </dev/null
	if [[ ! -x "$out_exe" ]]; then
		echo "ERROR: euc did not produce executable $out_exe" >&2
		exit 1
	fi

	echo ">>> [euc] Running $out_exe ${BENCH_FLAGS[*]}"
	local out rc=0
	set +e
	out="$(run_with_timeout "$out_exe" "${BENCH_FLAGS[@]}" </dev/null)"
	rc=$?
	set -e
	if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
		echo "WARNING: TIMEOUT (${CASE_TIMEOUT}s) in [euc] $script -- skipping." >&2
		return
	elif [[ "$rc" -ne 0 ]]; then
		echo "$out"
		echo "ERROR: [euc] $script failed with exit code $rc" >&2
		exit "$rc"
	fi
	record_csv_output "euc" "$out"
}

run_script() {
	local script="$1"
	if [[ "$MODE" == "eui" || "$MODE" == "both" ]]; then
		run_one_eui "$script"
	fi
	if [[ "$MODE" == "euc" || "$MODE" == "both" ]]; then
		run_one_euc "$script"
	fi
}

HOST_CPU_DESC="$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | xargs || uname -m) ($(nproc) logical CPUs)"
echo "========================================================================"
echo "  Threaded Euphoria Benchmark Suite"
echo "========================================================================"
echo "Host CPU : $HOST_CPU_DESC"
echo "Bin Dir  : $BIN_DIR (inc=${INC_DIR:-auto}, lib=${LIB_FILE:-auto})"
echo "Mode     : $MODE | Suite: $SUITE | Flags: ${BENCH_FLAGS[*]}"
echo "========================================================================"
echo ""

if [[ "$SUITE" == "single" || "$SUITE" == "all" ]]; then
	for script in single/*.ex; do
		run_script "$script"
	done
fi

if [[ "$SUITE" == "parallel" || "$SUITE" == "all" ]]; then
	for script in parallel/*.ex; do
		run_script "$script"
	done
fi

if [[ "$SUITE" == "runtime" || "$SUITE" == "all" ]]; then
	for script in runtime/*.ex; do
		run_script "$script"
	done
fi

GEN_INC_ARGS=()
if [[ -n "$INC_DIR" ]]; then
	GEN_INC_ARGS=(-i "$INC_DIR")
fi

"$BIN_DIR/eui" -batch "${GEN_INC_ARGS[@]}" "$SCRIPT_DIR/lib/gen_md_report.ex" \
	"$RAW_CSV" "$REPORT_MD" "$BOTTLENECK_MD" \
	"$HOST_CPU_DESC" "Linux ($UNAME_M)" \
	"none (standalone run)" "$BIN_DIR" \
	"$MODE" "$SUITE" "${BENCH_FLAGS[*]}" </dev/null

"$BIN_DIR/eui" -batch "${GEN_INC_ARGS[@]}" "$SCRIPT_DIR/lib/gen_html_report.ex" \
	"$RAW_CSV" "$REPORT_HTML" \
	"$HOST_CPU_DESC" "Linux ($UNAME_M)" \
	"none (standalone run)" "$BIN_DIR" \
	"$MODE" "$SUITE" "${BENCH_FLAGS[*]}" </dev/null

echo ""
echo "========================================================================"
echo "  Done! Reports generated:"
echo "    CSV         : $RAW_CSV"
echo "    Report MD   : $REPORT_MD"
echo "    HTML Charts : $REPORT_HTML"
echo "========================================================================"
