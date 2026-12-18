include std/unittest.e
include std/thread.e
include std/search.e

function dummy_worker(atom ch)
	sequence ignored = chan_recv(ch)
	if length(ignored) then end if
	return 42
end function

atom ch = chan_create(0)
atom t = thread_create(routine_id("dummy_worker"), {ch}, 1)
thread_sleep(0.03)

sequence dump = thread_dump()
test_true("dump has header", match("Threaded Euphoria Dump", dump) > 0)
test_true("dump lists RUNNING worker", match("RUNNING", dump) > 0)

integer rc = chan_send(ch, 1)
if rc then end if
sequence r = thread_join(t)
test_equal("worker returned 42", {JOIN_OK, 42}, r)
chan_destroy(ch)

test_report()
