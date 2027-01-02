# Euphoria MT — Root Convenience Makefile
# Wraps source/build.mak with safe sequential top-level targets.

SHELL := /bin/bash
JOBS ?= 2
USE_CCACHE ?= 1
WITH_EUBIN ?= 1

EUBIN_ARGS := USE_CCACHE=$(USE_CCACHE) WITH_EUBIN=$(WITH_EUBIN)
LINUX_TARGETS := library shared-library debug-library debug-shared-library backend interpreter translator tools
WIN_TARGETS := library debug-library backend interpreter translator tools

.PHONY: help linux windows docs docs-check test-threads test-tsan test-asan bench release clean

help:
	@echo "Euphoria MT build targets:"
	@echo "  make linux         Build native linux-x64 binaries and runtime libraries"
	@echo "  make windows       Cross-compile windows-x64 binaries and runtime library"
	@echo "  make docs          Build HTML, PDF, docs-index.json, llms.txt & print.html docs"
	@echo "  make docs-check    Build docs with --strict --check-links --test-examples"
	@echo "  make test-threads  Run concurrency & safety test suites (eui + euc)"
	@echo "  make test-tsan     Run concurrency test suites under ThreadSanitizer (Linux)"
	@echo "  make test-asan     Run concurrency test suites under AddressSanitizer (Linux)"
	@echo "  make bench         Run quick benchmark suite from benchmarks/"
	@echo "  make release       Package local linux-x64 and windows-x64 archives in dist/"
	@echo "  make clean         Remove generated build directories in source/"

docs:
	python3 tools/build_docs.py --out source/build-linux-x64/html --pdf source/build-linux-x64/html/euphoriamt-1.0.0-manual.pdf

docs-check:
	python3 tools/build_docs.py --out source/build-linux-x64/html --strict --check-links --check-undocumented --test-examples

linux:
	$(MAKE) -C source -f build.mak -j$(JOBS) PLATFORM=linux-x64 $(EUBIN_ARGS) eubin
	$(MAKE) -C source -f build.mak PLATFORM=linux-x64 $(EUBIN_ARGS) config-linux-x64.gnu
	@for t in $(LINUX_TARGETS); do \
		$(MAKE) -C source -f build.mak -j$(JOBS) PLATFORM=linux-x64 $(EUBIN_ARGS) "$$t" || exit 1; \
	done

windows:
	$(MAKE) -C source -f build.mak -j$(JOBS) PLATFORM=linux-x64 $(EUBIN_ARGS) eubin
	$(MAKE) -C source -f build.mak PLATFORM=windows-x64 $(EUBIN_ARGS) config-windows-x64.gnu
	@for t in $(WIN_TARGETS); do \
		$(MAKE) -C source -f build.mak -j$(JOBS) PLATFORM=windows-x64 $(EUBIN_ARGS) "$$t" || exit 1; \
	done

test-threads:
	@cd tests && for t in t_threads.e t_thread_errors.e t_thread_ffi.e t_thread_pool.e t_thread_tasks.e t_foreign_callback.e t_try.e t_cancel_token.e t_parallel.e t_process.e t_sync_map.e t_thread_dump.e t_int_opt_safety.e; do \
		echo "[eui] $$t"; \
		../source/build-linux-x64/eui -batch -i ../include "$$t" || exit 1; \
	done

test-tsan:
	@echo "Building TSan runtime archive in /tmp/eu_tsan_rt..."
	@rm -rf /tmp/eu_tsan_rt && mkdir -p /tmp/eu_tsan_rt
	@RT_SRCS="be_decompress.c be_runtime.c be_task.c be_alloc.c be_callc.c be_machine.c be_pcre.c be_socket.c be_w.c be_thread.c be_os_thread.c be_tls.c be_inline.c be_coverage.c"; \
	for f in $$RT_SRCS; do \
		gcc -fsanitize=thread -g -O1 -fsigned-char -DEX86_64 -DERUNTIME -DELINUX -DSIMPLIFIED_MALLOC -DESIMPLE_MALLOC -DARCH=ix86_64 -pthread -Iinclude -Isource -Isource/build-linux-x64/include -c "source/$$f" -o "/tmp/eu_tsan_rt/$$f.o" || exit 1; \
	done; \
	ar rcs /tmp/eu_tsan_rt/libeu_tsan.a /tmp/eu_tsan_rt/*.o source/build-linux-x64/pcre/*.o
	@cd tests && for t in t_threads.e t_thread_ffi.e t_foreign_callback.e t_thread_tasks.e; do \
		echo "[TSan] $$t"; \
		out="/tmp/eu_tsan_rt/out_$$t"; rm -rf "$$out" && mkdir -p "$$out"; \
		../source/build-linux-x64/euc -i ../include -lib ../source/build-linux-x64/eu.a -con -keep -nobuild -build-dir "$$out" -o "$$out/run" "$$t" || exit 1; \
		gcc -fsanitize=thread -g -O1 -fsigned-char -fno-tree-slp-vectorize -Wno-unused-variable -Wno-unused-but-set-variable -DEX86_64 -pthread -no-pie -I.. -I../source "$$out"/*.c /tmp/eu_tsan_rt/libeu_tsan.a -lm -ldl -lresolv -lrt -o "$$out/run_tsan" || exit 1; \
		setarch x86_64 -R "$$out/run_tsan" || exit 1; \
	done
	@rm -rf /tmp/eu_tsan_rt

test-asan:
	@echo "Building ASan runtime archive in /tmp/eu_asan_rt..."
	@rm -rf /tmp/eu_asan_rt && mkdir -p /tmp/eu_asan_rt
	@RT_SRCS="be_decompress.c be_runtime.c be_task.c be_alloc.c be_callc.c be_machine.c be_pcre.c be_socket.c be_w.c be_thread.c be_os_thread.c be_tls.c be_inline.c be_coverage.c"; \
	for f in $$RT_SRCS; do \
		gcc -fsanitize=address,undefined -g -O1 -fsigned-char -DEX86_64 -DERUNTIME -DELINUX -DSIMPLIFIED_MALLOC -DESIMPLE_MALLOC -DARCH=ix86_64 -pthread -Iinclude -Isource -Isource/build-linux-x64/include -c "source/$$f" -o "/tmp/eu_asan_rt/$$f.o" || exit 1; \
	done; \
	ar rcs /tmp/eu_asan_rt/libeu_asan.a /tmp/eu_asan_rt/*.o source/build-linux-x64/pcre/*.o
	@cd tests && for t in t_threads.e t_thread_ffi.e t_foreign_callback.e t_thread_tasks.e; do \
		echo "[ASan] $$t"; \
		out="/tmp/eu_asan_rt/out_$$t"; rm -rf "$$out" && mkdir -p "$$out"; \
		../source/build-linux-x64/euc -i ../include -lib ../source/build-linux-x64/eu.a -con -keep -nobuild -build-dir "$$out" -o "$$out/run" "$$t" || exit 1; \
		gcc -fsanitize=address,undefined -g -O1 -fsigned-char -fno-tree-slp-vectorize -Wno-unused-variable -Wno-unused-but-set-variable -DEX86_64 -pthread -no-pie -I.. -I../source "$$out"/*.c /tmp/eu_asan_rt/libeu_asan.a -lm -ldl -lresolv -lrt -o "$$out/run_asan" || exit 1; \
		ASAN_OPTIONS=detect_leaks=0 "$$out/run_asan" || exit 1; \
	done
	@rm -rf /tmp/eu_asan_rt

bench:
	@if [ -f benchmarks/run_all.sh ]; then \
		bash benchmarks/run_all.sh --quick; \
	else \
		echo "See benchmarks/README.md for benchmark commands."; \
	fi

release:
	@echo "Tag a release (git tag vX.Y.Z && git push origin vX.Y.Z) to trigger .github/workflows/euphoria.yml (Pure + Bundle)."

clean:
	rm -rf source/build-linux-* source/build-windows-* source/build-eubin source/config-*.gnu source/config.gnu
