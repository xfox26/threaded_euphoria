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

void eu_os_rwlock_init(eu_os_rwlock_t *rw) {
	InitializeSRWLock(rw);
}

void eu_os_rwlock_destroy(eu_os_rwlock_t *rw) {
	(void)rw;
}

void eu_os_rwlock_rdlock(eu_os_rwlock_t *rw) {
	AcquireSRWLockShared(rw);
}

void eu_os_rwlock_rdunlock(eu_os_rwlock_t *rw) {
	ReleaseSRWLockShared(rw);
}

void eu_os_rwlock_wrlock(eu_os_rwlock_t *rw) {
	AcquireSRWLockExclusive(rw);
}

void eu_os_rwlock_wrunlock(eu_os_rwlock_t *rw) {
	ReleaseSRWLockExclusive(rw);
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

int eu_os_cond_timedwait(eu_os_cond_t *c, eu_os_mutex_t *m, double seconds) {
	DWORD ms;
	if (seconds <= 0.0) {
		ms = 0;
	} else {
		double dms = ceil(seconds * 1000.0);
		if (dms < 1.0) dms = 1.0;
		if (dms > (double)0xFFFFFFFEu) dms = (double)0xFFFFFFFEu;
		ms = (DWORD)dms;
	}
	if (SleepConditionVariableSRW(c, m, ms, 0)) {
		return 1;
	}
	return (GetLastError() == ERROR_TIMEOUT) ? 0 : 1;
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

double eu_os_monotonic_now(void) {
	LARGE_INTEGER freq, counter;
	if (QueryPerformanceFrequency(&freq) && freq.QuadPart > 0 &&
	    QueryPerformanceCounter(&counter)) {
		return (double)counter.QuadPart / (double)freq.QuadPart;
	}
	return (double)GetTickCount64() / 1000.0;
}

int eu_os_cpu_count(void) {
	SYSTEM_INFO si;
	GetSystemInfo(&si);
	return (si.dwNumberOfProcessors > 0) ? (int)si.dwNumberOfProcessors : 1;
}

typedef struct eu_win_fls_wrap {
	eu_os_tls_dtor_fn dtor;
	void *val;
} eu_win_fls_wrap_t;

static VOID WINAPI eu_win_fls_trampoline(PVOID raw) {
	eu_win_fls_wrap_t *w = (eu_win_fls_wrap_t *)raw;
	if (w != NULL) {
		eu_os_tls_dtor_fn dtor = w->dtor;
		void *val = w->val;
		free(w);
		if (dtor != NULL && val != NULL) {
			dtor(val);
		}
	}
}

static eu_os_tls_dtor_fn eu_win_fls_dtor_fn = NULL;

int eu_os_tls_key_create(eu_os_tls_key_t *key, eu_os_tls_dtor_fn dtor) {
	DWORD idx;
	eu_win_fls_dtor_fn = dtor;
	idx = FlsAlloc(eu_win_fls_trampoline);
	if (idx == FLS_OUT_OF_INDEXES) {
		return -1;
	}
	*key = idx;
	return 0;
}

void eu_os_tls_set(eu_os_tls_key_t key, void *val) {
	eu_win_fls_wrap_t *old_w = (eu_win_fls_wrap_t *)FlsGetValue(key);
	if (val == NULL) {
		FlsSetValue(key, NULL);
		if (old_w != NULL) {
			free(old_w);
		}
		return;
	}
	if (old_w != NULL) {
		old_w->val = val;
		return;
	}
	{
		eu_win_fls_wrap_t *w = (eu_win_fls_wrap_t *)malloc(sizeof(eu_win_fls_wrap_t));
		if (w != NULL) {
			w->dtor = eu_win_fls_dtor_fn;
			w->val = val;
			FlsSetValue(key, w);
		}
	}
}

void *eu_os_tls_get(eu_os_tls_key_t key) {
	eu_win_fls_wrap_t *w = (eu_win_fls_wrap_t *)FlsGetValue(key);
	return (w != NULL) ? w->val : NULL;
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

void eu_os_rwlock_init(eu_os_rwlock_t *rw) {
	pthread_rwlock_init(rw, NULL);
}

void eu_os_rwlock_destroy(eu_os_rwlock_t *rw) {
	pthread_rwlock_destroy(rw);
}

void eu_os_rwlock_rdlock(eu_os_rwlock_t *rw) {
	pthread_rwlock_rdlock(rw);
}

void eu_os_rwlock_rdunlock(eu_os_rwlock_t *rw) {
	pthread_rwlock_unlock(rw);
}

void eu_os_rwlock_wrlock(eu_os_rwlock_t *rw) {
	pthread_rwlock_wrlock(rw);
}

void eu_os_rwlock_wrunlock(eu_os_rwlock_t *rw) {
	pthread_rwlock_unlock(rw);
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

int eu_os_cond_timedwait(eu_os_cond_t *c, eu_os_mutex_t *m, double seconds) {
	struct timespec ts;
	int rc;
	clock_gettime(CLOCK_REALTIME, &ts);
	if (seconds > 0.0) {
		double sec_part = floor(seconds);
		double frac = seconds - sec_part;
		long add_nsec = (long)floor(frac * 1000000000.0);
		ts.tv_sec += (time_t)sec_part;
		ts.tv_nsec += add_nsec;
		if (ts.tv_nsec >= 1000000000L) {
			ts.tv_sec += 1;
			ts.tv_nsec -= 1000000000L;
		}
	}
	rc = pthread_cond_timedwait(c, m, &ts);
	return (rc == ETIMEDOUT) ? 0 : 1;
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

double eu_os_monotonic_now(void) {
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (double)ts.tv_sec + (double)ts.tv_nsec / 1000000000.0;
}

int eu_os_cpu_count(void) {
	long n = sysconf(_SC_NPROCESSORS_ONLN);
	return (n > 0) ? (int)n : 1;
}

int eu_os_tls_key_create(eu_os_tls_key_t *key, eu_os_tls_dtor_fn dtor) {
	return pthread_key_create(key, dtor);
}

void eu_os_tls_set(eu_os_tls_key_t key, void *val) {
	pthread_setspecific(key, val);
}

void *eu_os_tls_get(eu_os_tls_key_t key) {
	return pthread_getspecific(key);
}

struct tm *eu_os_localtime(const time_t *timer, struct tm *result) {
	return localtime_r(timer, result);
}

#endif /* _WIN32 */
