--****
-- Demo 04: Error Isolation & Pure-Euphoria `std/try.e`
-- Level: 4 (Intermediate)
--
-- Concepts covered:
--   * Default worker crash policy (`THREAD_CRASH_ISOLATE`): a fatal runtime error in a
--     worker does NOT kill the main process; it transitions the worker to `THREAD_ERROR`
--   * Inspecting errors via `thread_status`, `thread_error`, and `thread_join` (`JOIN_ERROR`)
--   * Using `std/try.e` (`try_call`, `try_proc`, `try_or`) for ergonomic try/catch semantics
--   * Natural global state rollback: globals mutated before a crash are discarded cleanly
--
-- Run:
--   eui demo/threads/04_error_isolation_and_try.ex
--

include std/error.e
include std/thread.e
include std/try.e

integer g_account_balance = 1000

function risky_transfer(integer amount, integer simulate_failure)
	-- Mutate global state inside the isolated worker first...
	g_account_balance -= amount
	if simulate_failure then
		crash(sprintf("transfer of $%d rejected by compliance check", {amount}))
	end if
	return g_account_balance
end function

function divide_checked(atom a, atom b)
	if b = 0 then
		integer zero = 0
		return a / zero
	end if
	return a / b
end function

procedure main()
	printf(1, "=== Demo 04: Error Isolation & std/try.e ===\n\n")
	printf(1, "Crash policy: %d (THREAD_CRASH_ISOLATE=%d)\n\n",
		{thread_get_crash_policy(), THREAD_CRASH_ISOLATE})

	-- Part A: Direct worker error isolation with thread_create / thread_join
	printf(1, "Part A: Direct worker error isolation\n")
	atom bad_tid  = thread_create(routine_id("divide_checked"), {100, 0}, 1)
	atom good_tid = thread_create(routine_id("divide_checked"), {100, 4}, 1)

	sequence r_bad  = thread_join(bad_tid)
	sequence r_good = thread_join(good_tid)

	printf(1, "  bad_tid  -> tag=%d (JOIN_ERROR=%d), error=\"%s\"\n",
		{r_bad[1], JOIN_ERROR, r_bad[2]})
	printf(1, "  good_tid -> tag=%d (JOIN_OK=%d), value=%g\n\n",
		{r_good[1], JOIN_OK, r_good[2]})

	-- Part B: Ergonomic try/catch using std/try.e + natural rollback of globals
	printf(1, "Part B: std/try.e (try_call & try_or) with natural global rollback\n")
	printf(1, "  Initial g_account_balance = %d\n", {g_account_balance})

	sequence res_fail = try_call(routine_id("risky_transfer"), {400, 1})
	if res_fail[1] = TRY_ERROR then
		printf(1, "  Caught error cleanly      : %s\n", {res_fail[2]})
	end if
	printf(1, "  g_account_balance after crash = %d (automatically rolled back!)\n",
		{g_account_balance})

	-- Part C: try_or provides a concise fallback expression on failure
	atom val_ok  = try_or(routine_id("divide_checked"), {84, 2}, -1)
	atom val_err = try_or(routine_id("divide_checked"), {84, 0}, -1)
	printf(1, "\nPart C: try_or convenience helper\n")
	printf(1, "  try_or(84 / 2, fallback=-1) -> %g\n", {val_ok})
	printf(1, "  try_or(84 / 0, fallback=-1) -> %g\n", {val_err})

	printf(1, "\nDemo 04 completed successfully (main process stayed healthy!).\n")
end procedure

main()
