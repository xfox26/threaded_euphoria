/*****************************************************************************/
/*                                                                           */
/*            Consolidated Per-Thread Runtime TLS (eu_rt_tls_t)              */
/*  Linux/POSIX: native _Thread_local struct (zero indirection, %fs:offset)  */
/*  Windows x64/x86: single TlsAlloc() slot + inline TEB TlsSlots read       */
/*                   (%gs:0x1480 / %fs:0xE10, fallback TlsGetValue >= 64)    */
/*                   Zero __emutls_get_address calls in runtime hot paths!   */
/*                                                                           */
/*****************************************************************************/
#ifndef BE_TLS_H_
#define BE_TLS_H_

#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <setjmp.h>
#include "execute.h"
#include "symtab.h"
#include "be_os_thread.h"

#ifndef EU_ALLOC_TYPES_DEFINED
#define EU_ALLOC_TYPES_DEFINED 1
struct free_block {
	struct free_block *next;
};
typedef struct free_block *free_block_ptr;

struct block_list {
	int size;
	free_block_ptr first;
};
typedef struct block_list *block_list_ptr;
#endif

#ifndef EU_TLS_NUM_FBL
#define EU_TLS_NUM_FBL 14
#endif
#ifndef EU_TLS_POOL_MAP_LEN
#define EU_TLS_POOL_MAP_LEN 129 /* (1024 / 8) + 1 */
#endif

/* Thread identity flags in eu_rt_tls_t.f_thread_flags */
#define EU_TF_ATTACHED 0x01u
#define EU_TF_WORKER   0x02u
#define EU_TF_FOREIGN  0x04u

struct tcb;
struct eu_task_sched;

/*
 * Public TLS prefix — MUST stay ABI-identical to struct eu_rt_tls_public
 * in include/euphoria.h (offset 0 of eu_rt_tls_t on Windows).
 */
#ifndef EU_RT_TLS_PUBLIC_DEFINED
#define EU_RT_TLS_PUBLIC_DEFINED 1
typedef struct eu_rt_tls_public {
	object *f_rhs_slice_target;
	s1_ptr *f_assign_slice_seq;
	object f_last_w_file_no;
	IFILE f_last_w_file_ptr;
	object f_last_r_file_no;
	IFILE f_last_r_file_ptr;
	int f_insert_pos;
	unsigned char *f_string_ptr;
	void *f_user_globals; /* reserved for Step 4 struct eu_globals_t */
} eu_rt_tls_public_t;
#endif

typedef struct eu_rt_tls {
	/* Offset 0: public ABI prefix (matches eu_rt_tls_public_t on _WIN32) */
	eu_rt_tls_public_t pub;

	/* Hot allocator cache (first cache line after pub!) */
	d_ptr f_d_list;
	unsigned f_cache_size;
	int f_low_on_space;
	int f_tls_alloc_inited;
	free_block_ptr *f_double_blocks;
	int f_double_blocks_allocated;

	/* Hot VM (eui) execution state */
	intptr_t *f_tpc;
	object_ptr f_expr_top;
	object_ptr f_expr_limit;
	object_ptr f_expr_stack;
	object_ptr f_expr_max;
	int f_stack_size;
	int f_SymTabLen;
	int f_Executing;
	struct IL f_fe;
	intptr_t *f_eu_worker_call_code;
	struct symtab_entry *f_eu_worker_arg_syms;
	void *f_pb_free[17]; /* small private_block free-lists (stack_space 0..16) */

	/* Cooperative task scheduler state */
	struct eu_task_sched *f_eu_sched;
	struct tcb *f_tcb;
	int f_tcb_size;
	int f_current_task;
	intptr_t **f_task_code[3];

	/* Threading identity & error capture */
	uint32_t f_thread_flags;
	intptr_t f_tid;
	void *f_thread_entry;
	jmp_buf *f_err_jmp;

	/* Symtab per-thread state */
	symtab_ptr f_TopLevelSub;
	symtab_ptr *f_e_routine;
	cleanup_ptr *f_e_cleanup;
	intptr_t f_e_routine_next;
	intptr_t f_e_routine_size;
	symtab_ptr f_last_s;
	intptr_t *f_last_start;
	intptr_t *f_last_end;

	/* Runtime I/O, PRNG, hashing, sprint/print */
	uint64_t f_tls_file_epoch;
	int32_t f_seed1;
	int32_t f_seed2;
	int f_rand_was_set;
	int32_t f_rand_src;
	char *f_hsieh_tempstr;
	int f_hsieh_tempsize;
	int f_print_chars;
	int f_print_lines;
	int f_print_width;
	int f_print_start;
	int f_print_pretty;
	int f_print_level;
	IFILE f_print_file;
	int f_show_ascii;
	char *f_collect;
	int f_must_flush;
	int f_collect_next;
	int f_collect_free;

	/* Larger per-thread buffers / managed-mem pools placed at tail */
#ifndef UNIX
	struct block_list *f_pool_map[EU_TLS_POOL_MAP_LEN];
	struct block_list f_freeblk_list[EU_TLS_NUM_FBL];
#endif
	char f_err_buf[512];
	char f_TempBuff[TEMP_SIZE];
} eu_rt_tls_t;

#ifdef _WIN32
extern DWORD eu_rt_tls_slot;
extern eu_rt_tls_t eu_main_rt_tls;
extern void *eu_rt_tls_get_slow(void);

#ifndef EU_ALWAYS_INLINE
#  if defined(__GNUC__) || defined(__clang__)
#    define EU_ALWAYS_INLINE static __inline__ __attribute__((always_inline))
#  else
#    define EU_ALWAYS_INLINE static inline
#  endif
#endif

/* Fast non-volatile TEB read (always inlined even under -Os; CSE-friendly) */
EU_ALWAYS_INLINE eu_rt_tls_t *eu_rt_tls_get(void) {
#if !defined(EU_WIN_NO_TEB_TLS) && defined(__x86_64__)
	DWORD slot = eu_rt_tls_slot;
	if (__builtin_expect(slot < 64, 1)) {
		eu_rt_tls_t *val;
		__asm__("movq %%gs:0x1480(,%1,8), %0"
		        : "=r"(val) : "r"((unsigned long long)slot));
		return val;
	}
#elif !defined(EU_WIN_NO_TEB_TLS) && defined(__i386__)
	DWORD slot = eu_rt_tls_slot;
	if (__builtin_expect(slot < 64, 1)) {
		eu_rt_tls_t *val;
		__asm__("movl %%fs:0xE10(,%1,4), %0"
		        : "=r"(val) : "r"((unsigned long)slot));
		return val;
	}
#endif
	return (eu_rt_tls_t *)eu_rt_tls_get_slow();
}

/* Volatile read for foreign-thread attach/detach checks (may return NULL) */
EU_ALWAYS_INLINE eu_rt_tls_t *eu_rt_tls_get_raw(void) {
#if !defined(EU_WIN_NO_TEB_TLS) && defined(__x86_64__)
	DWORD slot = eu_rt_tls_slot;
	if (__builtin_expect(slot < 64, 1)) {
		eu_rt_tls_t *val;
		__asm__ __volatile__("movq %%gs:0x1480(,%1,8), %0"
		                     : "=r"(val) : "r"((unsigned long long)slot));
		return val;
	}
#elif !defined(EU_WIN_NO_TEB_TLS) && defined(__i386__)
	DWORD slot = eu_rt_tls_slot;
	if (__builtin_expect(slot < 64, 1)) {
		eu_rt_tls_t *val;
		__asm__ __volatile__("movl %%fs:0xE10(,%1,4), %0"
		                     : "=r"(val) : "r"((unsigned long)slot));
		return val;
	}
#endif
	return (eu_rt_tls_t *)eu_rt_tls_get_slow();
}

#define EU_RT_PUB (&(eu_rt_tls_get()->pub))
#else /* POSIX / Linux */
extern EU_TLS eu_rt_tls_t eu_rt_tls_storage;
extern EU_TLS eu_rt_tls_public_t eu_rt_pub_tls;

static inline eu_rt_tls_t *eu_rt_tls_get(void) {
	return &eu_rt_tls_storage;
}
static inline eu_rt_tls_t *eu_rt_tls_get_raw(void) {
	return &eu_rt_tls_storage;
}

#define EU_RT_PUB (&eu_rt_pub_tls)
#endif /* _WIN32 */

/* Lifecycle helpers (implemented in be_tls.c) */
void eu_rt_tls_init_main(void);
void eu_rt_tls_init_defaults(eu_rt_tls_t *t);
eu_rt_tls_t *eu_rt_tls_alloc_and_attach(void);
void eu_rt_tls_detach_and_free(void);

/*
 * Collision-free convenience macros for runtime internal .c files.
 * The 8 names that collide with struct tags/members (tcb, tcb_size,
 * current_task, expr_stack, expr_max, expr_limit, stack_size, expr_top)
 * use explicit EU_* macros or tls->f_* accessors.
 */
#define EU_TCB          (eu_rt_tls_get()->f_tcb)
#define EU_TCB_SIZE     (eu_rt_tls_get()->f_tcb_size)
#define EU_CURRENT_TASK (eu_rt_tls_get()->f_current_task)
#define EU_EXPR_STACK   (eu_rt_tls_get()->f_expr_stack)
#define EU_EXPR_MAX     (eu_rt_tls_get()->f_expr_max)
#define EU_EXPR_LIMIT   (eu_rt_tls_get()->f_expr_limit)
#define EU_STACK_SIZE   (eu_rt_tls_get()->f_stack_size)
#define EU_EXPR_TOP     (eu_rt_tls_get()->f_expr_top)

/* Public prefix fields (also mirrored in include/euphoria.h) */
#ifndef rhs_slice_target
#define rhs_slice_target (EU_RT_PUB->f_rhs_slice_target)
#define assign_slice_seq (EU_RT_PUB->f_assign_slice_seq)
#define last_w_file_no   (EU_RT_PUB->f_last_w_file_no)
#define last_w_file_ptr  (EU_RT_PUB->f_last_w_file_ptr)
#define last_r_file_no   (EU_RT_PUB->f_last_r_file_no)
#define last_r_file_ptr  (EU_RT_PUB->f_last_r_file_ptr)
#define insert_pos       (EU_RT_PUB->f_insert_pos)
#endif

/* Non-colliding internal fields */
#define d_list                  (eu_rt_tls_get()->f_d_list)
#define cache_size              (eu_rt_tls_get()->f_cache_size)
#define low_on_space            (eu_rt_tls_get()->f_low_on_space)
#define double_blocks           (eu_rt_tls_get()->f_double_blocks)
#define double_blocks_allocated (eu_rt_tls_get()->f_double_blocks_allocated)
#define tpc                     (eu_rt_tls_get()->f_tpc)
#define SymTabLen               (eu_rt_tls_get()->f_SymTabLen)
#define Executing               (eu_rt_tls_get()->f_Executing)
#define fe                      (eu_rt_tls_get()->f_fe)
#define TopLevelSub             (eu_rt_tls_get()->f_TopLevelSub)
#define e_routine               (eu_rt_tls_get()->f_e_routine)
#define e_cleanup               (eu_rt_tls_get()->f_e_cleanup)
#define e_routine_next          (eu_rt_tls_get()->f_e_routine_next)
#define last_s                  (eu_rt_tls_get()->f_last_s)
#define last_start              (eu_rt_tls_get()->f_last_start)
#define last_end                (eu_rt_tls_get()->f_last_end)
#define eu_sched                (eu_rt_tls_get()->f_eu_sched)
#define seed1                   (eu_rt_tls_get()->f_seed1)
#define seed2                   (eu_rt_tls_get()->f_seed2)
#define rand_was_set            (eu_rt_tls_get()->f_rand_was_set)
#define hsieh_tempstr           (eu_rt_tls_get()->f_hsieh_tempstr)
#define hsieh_tempsize          (eu_rt_tls_get()->f_hsieh_tempsize)
#define print_chars             (eu_rt_tls_get()->f_print_chars)
#define collect                 (eu_rt_tls_get()->f_collect)
#define TempBuff                (eu_rt_tls_get()->f_TempBuff)

#endif /* BE_TLS_H_ */
