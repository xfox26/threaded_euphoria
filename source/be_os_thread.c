/*****************************************************************************/
/*                                                                           */
/*          Cross-Platform OS Threading & Synchronization Layer              */
/*          POSIX pthreads (Linux/Unix) + Native Win32 (Windows)             */
/*                                                                           */
/*****************************************************************************/

#include "be_os_thread.h"

#include <stdlib.h>
#include <math.h>

#ifdef _WIN32
#  include <process.h>
#else
#  include <unistd.h>
#  include <sched.h>
#  include <errno.h>
#endif

typedef struct eu_os_trampoline {
	eu_os_thread_fn fn;
	void *arg;
} eu_os_trampoline_t;

#ifdef _WIN32

void eu_os_mutex_init(eu_os_mutex_t *m) {
	InitializeSRWLock(m);
}

void eu_os_mutex_destroy(eu_os_mutex_t *m) {
	(void)m; /* SRWLOCK does not require destruction */
}

void eu_os_mutex_lock(eu_os_mutex_t *m) {
	AcquireSRWLockExclusive(m);
}

int eu_os_mutex_trylock(eu_os_mutex_t *m) {
	return TryAcquireSRWLockExclusive(m) ? 1 : 0;
}

void eu_os_mutex_unlock(eu_os_mutex_t *m) {
	ReleaseSRWLockExclusive(m);
}

void eu_os_cond_init(eu_os_cond_t *c) {
	InitializeConditionVariable(c);
}

void eu_os_cond_destroy(eu_os_cond_t *c) {
	(void)c; /* CONDITION_VARIABLE does not require destruction */
}

void eu_os_cond_wait(eu_os_cond_t *c, eu_os_mutex_t *m) {
	SleepConditionVariableSRW(c, m, INFINITE, 0);
}

void eu_os_cond_signal(eu_os_cond_t *c) {
	WakeConditionVariable(c);
}

void eu_os_cond_broadcast(eu_os_cond_t *c) {
	WakeAllConditionVariable(c);
}

static unsigned __stdcall eu_win_thread_entry(void *raw) {
	eu_os_trampoline_t *t = (eu_os_trampoline_t *)raw;
	eu_os_thread_fn fn = t->fn;
	void *arg = t->arg;
	free(t);
	fn(arg);
	return 0;
}

int eu_os_thread_create(eu_os_thread_t *out, eu_os_thread_fn fn, void *arg) {
	eu_os_trampoline_t *t = (eu_os_trampoline_t *)malloc(sizeof(eu_os_trampoline_t));
	if (!t) return -1;
	t->fn = fn;
	t->arg = arg;
	uintptr_t h = _beginthreadex(NULL, 0, eu_win_thread_entry, t, 0, NULL);
	if (h == 0) {
		free(t);
		return -1;
	}
	*out = (HANDLE)h;
	return 0;
}

int eu_os_thread_join(eu_os_thread_t th) {
	if (!th) return -1;
	DWORD rc = WaitForSingleObject(th, INFINITE);
	CloseHandle(th);
	return (rc == WAIT_OBJECT_0) ? 0 : -1;
}

void eu_os_yield(void) {
	SwitchToThread();
}

void eu_os_sleep(double seconds) {
	if (seconds <= 0.0) {
		SwitchToThread();
		return;
	}
	double ms = floor(seconds * 1000.0);
	if (ms < 1.0) ms = 1.0;
	if (ms > (double)0xFFFFFFFEu) ms = (double)0xFFFFFFFEu;
	Sleep((DWORD)ms);
}

int eu_os_cpu_count(void) {
	SYSTEM_INFO si;
	GetSystemInfo(&si);
	return (si.dwNumberOfProcessors > 0) ? (int)si.dwNumberOfProcessors : 1;
}

struct tm *eu_os_localtime(const time_t *timer, struct tm *result) {
#if defined(_MSC_VER) || (defined(__MINGW32__) && defined(_SECIMP))
	if (localtime_s(result, timer) == 0)
		return result;
	return NULL;
#else
	/* MinGW MSVCRT localtime() uses per-thread TLS buffer on Windows */
	struct tm *tmp = localtime(timer);
	if (!tmp) return NULL;
	*result = *tmp;
	return result;
#endif
}

#else /* POSIX */

void eu_os_mutex_init(eu_os_mutex_t *m) {
	pthread_mutex_init(m, NULL);
}

void eu_os_mutex_destroy(eu_os_mutex_t *m) {
	pthread_mutex_destroy(m);
}

void eu_os_mutex_lock(eu_os_mutex_t *m) {
	pthread_mutex_lock(m);
}

int eu_os_mutex_trylock(eu_os_mutex_t *m) {
	return (pthread_mutex_trylock(m) == 0) ? 1 : 0;
}

void eu_os_mutex_unlock(eu_os_mutex_t *m) {
	pthread_mutex_unlock(m);
}

void eu_os_cond_init(eu_os_cond_t *c) {
	pthread_cond_init(c, NULL);
}

void eu_os_cond_destroy(eu_os_cond_t *c) {
	pthread_cond_destroy(c);
}

void eu_os_cond_wait(eu_os_cond_t *c, eu_os_mutex_t *m) {
	pthread_cond_wait(c, m);
}

void eu_os_cond_signal(eu_os_cond_t *c) {
	pthread_cond_signal(c);
}

void eu_os_cond_broadcast(eu_os_cond_t *c) {
	pthread_cond_broadcast(c);
}

static void *eu_posix_thread_entry(void *raw) {
	eu_os_trampoline_t *t = (eu_os_trampoline_t *)raw;
	eu_os_thread_fn fn = t->fn;
	void *arg = t->arg;
	free(t);
	fn(arg);
	return NULL;
}

int eu_os_thread_create(eu_os_thread_t *out, eu_os_thread_fn fn, void *arg) {
	eu_os_trampoline_t *t = (eu_os_trampoline_t *)malloc(sizeof(eu_os_trampoline_t));
	if (!t) return -1;
	t->fn = fn;
	t->arg = arg;
	int rc = pthread_create(out, NULL, eu_posix_thread_entry, t);
	if (rc != 0) {
		free(t);
		return rc;
	}
	return 0;
}

int eu_os_thread_join(eu_os_thread_t th) {
	return pthread_join(th, NULL);
}

void eu_os_yield(void) {
	sched_yield();
}

void eu_os_sleep(double seconds) {
	if (seconds <= 0.0) {
		sched_yield();
		return;
	}
	double sec_part = floor(seconds);
	double frac = seconds - sec_part;
	struct timespec req, rem;
	req.tv_sec = (time_t)sec_part;
	req.tv_nsec = (long)floor(frac * 1000000000.0);
	if (req.tv_nsec < 0) req.tv_nsec = 0;
	if (req.tv_nsec >= 1000000000L) {
		req.tv_sec += 1;
		req.tv_nsec -= 1000000000L;
	}
	while (nanosleep(&req, &rem) == -1 && errno == EINTR) {
		req = rem;
	}
}

int eu_os_cpu_count(void) {
	long n = sysconf(_SC_NPROCESSORS_ONLN);
	return (n > 0) ? (int)n : 1;
}

struct tm *eu_os_localtime(const time_t *timer, struct tm *result) {
	return localtime_r(timer, result);
}

#endif /* _WIN32 */
