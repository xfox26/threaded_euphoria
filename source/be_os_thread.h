/*****************************************************************************/
/*                                                                           */
/*          Cross-Platform OS Threading & Synchronization Layer              */
/*          POSIX pthreads (Linux/Unix) + Native Win32 (Windows)             */
/*                                                                           */
/*****************************************************************************/
#ifndef BE_OS_THREAD_H_
#define BE_OS_THREAD_H_

#include <stdint.h>
#include <stddef.h>
#include <time.h>

#ifndef EU_TLS
#  if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L && !defined(__STDC_NO_THREADS__)
#    define EU_TLS _Thread_local
#  elif defined(__GNUC__) || defined(__clang__)
#    define EU_TLS __thread
#  elif defined(_MSC_VER)
#    define EU_TLS __declspec(thread)
#  else
#    error "Compiler does not support thread-local storage (EU_TLS)"
#  endif
#endif

#ifdef _WIN32
#  ifndef _WIN32_WINNT
#    define _WIN32_WINNT 0x0600
#  elif _WIN32_WINNT < 0x0600
#    undef _WIN32_WINNT
#    define _WIN32_WINNT 0x0600
#  endif
#  include <windows.h>

typedef HANDLE             eu_os_thread_t;
typedef SRWLOCK            eu_os_mutex_t;
typedef CONDITION_VARIABLE eu_os_cond_t;

#  define EU_OS_MUTEX_INIT SRWLOCK_INIT
#  define EU_OS_COND_INIT  CONDITION_VARIABLE_INIT

#else /* POSIX */
#  include <pthread.h>

typedef pthread_t       eu_os_thread_t;
typedef pthread_mutex_t eu_os_mutex_t;
typedef pthread_cond_t  eu_os_cond_t;

#  define EU_OS_MUTEX_INIT PTHREAD_MUTEX_INITIALIZER
#  define EU_OS_COND_INIT  PTHREAD_COND_INITIALIZER

#endif /* _WIN32 */

typedef void (*eu_os_thread_fn)(void *arg);

/* Mutex operations (non-recursive) */
void eu_os_mutex_init(eu_os_mutex_t *m);
void eu_os_mutex_destroy(eu_os_mutex_t *m);
void eu_os_mutex_lock(eu_os_mutex_t *m);
int  eu_os_mutex_trylock(eu_os_mutex_t *m); /* returns 1 if acquired, 0 if busy */
void eu_os_mutex_unlock(eu_os_mutex_t *m);

/* Condition variable operations */
void eu_os_cond_init(eu_os_cond_t *c);
void eu_os_cond_destroy(eu_os_cond_t *c);
void eu_os_cond_wait(eu_os_cond_t *c, eu_os_mutex_t *m);
void eu_os_cond_signal(eu_os_cond_t *c);
void eu_os_cond_broadcast(eu_os_cond_t *c);

/* OS Thread operations */
int  eu_os_thread_create(eu_os_thread_t *out, eu_os_thread_fn fn, void *arg); /* returns 0 on success */
int  eu_os_thread_join(eu_os_thread_t th);                                     /* returns 0 on success */
void eu_os_yield(void);
void eu_os_sleep(double seconds);
int  eu_os_cpu_count(void);

/* Thread-safe localtime wrapper */
struct tm *eu_os_localtime(const time_t *timer, struct tm *result);

#endif /* BE_OS_THREAD_H_ */
