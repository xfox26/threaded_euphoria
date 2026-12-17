/*****************************************************************************/
/*                                                                           */
/*            Consolidated Per-Thread Runtime TLS Implementation             */
/*                                                                           */
/*****************************************************************************/
#include <stdlib.h>
#include <string.h>
#include "alldefs.h"

/* Ensure pure CRT heap (not global.h HeapAlloc) for thread TLS blocks (INS-023) */
#ifdef _WIN32
#undef malloc
#undef free
#undef realloc
#undef calloc
#endif

#include "be_tls.h"

/* Matches prim1 ^ prim2 from be_runtime.c (2147483563 ^ 2147483399 = 412) */
#define EU_TLS_DEFAULT_RAND_SRC ((int32_t)(2147483563 ^ 2147483399))

void eu_rt_tls_init_defaults(eu_rt_tls_t *t)
{
	if (t == NULL) {
		return;
	}
	memset(t, 0, sizeof(*t));
	t->pub.f_last_w_file_no = NOVALUE;
	t->pub.f_last_r_file_no = NOVALUE;
	t->f_must_flush = TRUE;
	t->f_rand_src = EU_TLS_DEFAULT_RAND_SRC;
}

#ifdef _WIN32

DWORD eu_rt_tls_slot = TLS_OUT_OF_INDEXES;
eu_rt_tls_t eu_main_rt_tls;

#if defined(__GNUC__) || defined(__clang__)
__attribute__((noinline, cold))
#endif
void *eu_rt_tls_get_slow(void)
{
	return TlsGetValue(eu_rt_tls_slot);
}

void eu_rt_tls_init_main(void)
{
	if (eu_rt_tls_slot == TLS_OUT_OF_INDEXES) {
		DWORD slot = TlsAlloc();
		if (slot != TLS_OUT_OF_INDEXES) {
			eu_rt_tls_init_defaults(&eu_main_rt_tls);
			eu_rt_tls_slot = slot;
			TlsSetValue(slot, &eu_main_rt_tls);
			__asm__ __volatile__("" ::: "memory");
		}
	}
}

/* Guarantee main-thread TLS slot is ready before main()/WinMain()/DllMain() */
__attribute__((constructor))
static void eu_rt_tls_win32_ctor(void)
{
	eu_rt_tls_init_main();
}

eu_rt_tls_t *eu_rt_tls_alloc_and_attach(void)
{
	eu_rt_tls_t *t;
	if (eu_rt_tls_slot == TLS_OUT_OF_INDEXES) {
		eu_rt_tls_init_main();
	}
	t = eu_rt_tls_get_raw();
	if (t != NULL) {
		return t;
	}
	t = (eu_rt_tls_t *)calloc(1, sizeof(eu_rt_tls_t));
	if (t == NULL) {
		return NULL;
	}
	eu_rt_tls_init_defaults(t);
	TlsSetValue(eu_rt_tls_slot, t);
	__asm__ __volatile__("" ::: "memory");
	return t;
}

void eu_rt_tls_detach_and_free(void)
{
	eu_rt_tls_t *t;
	if (eu_rt_tls_slot == TLS_OUT_OF_INDEXES) {
		return;
	}
	t = eu_rt_tls_get_raw();
	if (t != NULL && t != &eu_main_rt_tls) {
		TlsSetValue(eu_rt_tls_slot, NULL);
		__asm__ __volatile__("" ::: "memory");
		free(t);
	}
}

#else /* POSIX / Linux */

EU_TLS eu_rt_tls_public_t eu_rt_pub_tls = {
	.f_rhs_slice_target = NULL,
	.f_assign_slice_seq = NULL,
	.f_last_w_file_no = NOVALUE,
	.f_last_w_file_ptr = NULL,
	.f_last_r_file_no = NOVALUE,
	.f_last_r_file_ptr = NULL,
	.f_insert_pos = 0,
	.f_string_ptr = NULL,
	.f_user_globals = NULL
};

EU_TLS eu_rt_tls_t eu_rt_tls_storage = {
	.pub = { .f_last_w_file_no = NOVALUE, .f_last_r_file_no = NOVALUE },
	.f_must_flush = TRUE,
	.f_rand_src = EU_TLS_DEFAULT_RAND_SRC
};

void eu_rt_tls_init_main(void)
{
	/* Static _Thread_local initialization handles all defaults on POSIX. */
}

eu_rt_tls_t *eu_rt_tls_alloc_and_attach(void)
{
	return &eu_rt_tls_storage;
}

void eu_rt_tls_detach_and_free(void)
{
	eu_rt_tls_storage.f_thread_flags = 0;
	eu_rt_tls_storage.f_tid = 0;
	eu_rt_tls_storage.f_thread_entry = NULL;
	eu_rt_tls_storage.f_err_jmp = NULL;
}

#endif /* _WIN32 */
