#ifndef BE_THREAD_H_
#define BE_THREAD_H_

#include <stddef.h>
#include <stdint.h>
#include <setjmp.h>
#include "execute.h"
#include "be_os_thread.h"

/* Public status constants (mirrored in include/std/thread.e) */
#define EU_THREAD_NOT_FOUND     (-1)
#define EU_THREAD_SUSPENDED     0
#define EU_THREAD_RUNNING       1
#define EU_THREAD_FINISHED      2
#define EU_THREAD_ERROR         3

#define EU_THREAD_CRASH_ISOLATE 0
#define EU_THREAD_CRASH_ABORT   1

#define EU_CHAN_CLOSED          (-1)
#define EU_CHAN_EMPTY           0
#define EU_CHAN_FULL            0
#define EU_CHAN_OK              1

#define EU_SELECT_CLOSED        (-1)
#define EU_SELECT_TIMEOUT       0
#define EU_SELECT_RECV          1
#define EU_SELECT_SEND          2

#define EU_JOIN_ERROR           0
#define EU_JOIN_OK              1

/* Routine kind values for struct routine_list.kind (ERUNTIME) */
#define EU_RTN_KIND_UNKNOWN     0
#define EU_RTN_KIND_PROC        1
#define EU_RTN_KIND_FUNC        2
#define EU_RTN_KIND_TYPE        3

/* Neutral cross-thread wire transport (ADR-008: raw system malloc/free) */
enum eu_wire_tag {
	EU_WIRE_NOVALUE = 0,
	EU_WIRE_INT     = 1,
	EU_WIRE_DBL     = 2,
	EU_WIRE_SEQ     = 3
};

typedef struct eu_wire_node {
	uint8_t tag;
	union {
		intptr_t i;
		eudouble d;
		struct {
			size_t len;
			size_t first_child;
		} seq;
	} v;
} eu_wire_node_t;

typedef struct eu_msg {
	eu_wire_node_t *nodes;
	size_t count;
	size_t cap;
} eu_msg_t;

eu_msg_t *eu_msg_pack(object obj);
object    eu_msg_unpack(const eu_msg_t *msg);
void      eu_msg_free(eu_msg_t *msg);
eu_msg_t **eu_msg_array_alloc(size_t count);
void      eu_tls_pack_slots(object **slots, size_t n, eu_msg_t ***out_msgs, size_t *out_count);
void      eu_tls_unpack_slots(object **slots, size_t n, eu_msg_t **msgs, size_t count);
void      eu_tls_cleanup_slots(object **slots, size_t n);
void      eu_tls_pack_array(const object *slots, size_t n, eu_msg_t ***out_msgs, size_t *out_count);
void      eu_tls_unpack_array(object *slots, size_t n, eu_msg_t **msgs, size_t count);
void      eu_tls_cleanup_array(object *slots, size_t n);
void      eu_thread_register_user_globals(const void *init_template, size_t size_bytes);

/* Translator (ERUNTIME) TLS global snapshot hooks */
typedef void (*eu_tls_init_lit_fn)(void);
typedef void (*eu_tls_pack_fn)(eu_msg_t ***out_msgs, size_t *out_count);
typedef void (*eu_tls_unpack_fn)(eu_msg_t **msgs, size_t count);
typedef void (*eu_tls_cleanup_fn)(void);

void eu_thread_register_tls_hooks(
	eu_tls_init_lit_fn init_lit,
	eu_tls_pack_fn     pack_fn,
	eu_tls_unpack_fn   unpack_fn,
	eu_tls_cleanup_fn  cleanup_fn
);

/* Interpreter (!ERUNTIME) worker snapshot/run/cleanup hooks (implemented in be_execute.c) */
#ifndef ERUNTIME
typedef struct eu_interp_snapshot eu_interp_snapshot_t;
eu_interp_snapshot_t *eu_interp_capture_snapshot(int rid, int *out_is_func, int *out_num_args, const char **out_name);
eu_interp_snapshot_t *eu_interp_capture_foreign_snapshot(void);
void                  eu_interp_free_snapshot(eu_interp_snapshot_t *snap);
void                  eu_interp_attach_foreign(const eu_interp_snapshot_t *snap);
object                eu_interp_run_worker(eu_interp_snapshot_t *snap, object args_seq, int is_func);
void                  eu_interp_cleanup_worker(void);
#endif

/* Startup / attachment / foreign auto-attach / error capture / exit guard */
void eu_thread_runtime_init(void);
int  eu_thread_is_attached(void);
int  eu_thread_is_worker_thread(void);
int  eu_thread_is_foreign_thread(void);
intptr_t eu_thread_self_id(void);
void eu_thread_snapshot_for_foreign(void);
int  eu_thread_attach_foreign(void);
jmp_buf *eu_thread_enter_foreign_cb(jmp_buf *jb);
void eu_thread_leave_foreign_cb(jmp_buf *prev_jb);
const char *eu_thread_last_err_buf(void);
int  eu_thread_try_catch_error(const char *msg, const char *location);
void eu_thread_check_pending_on_exit(int status);
void eu_thread_crash_lock(void);
void eu_thread_crash_unlock(void);

/* Machine opcode handlers (M_* 300..347) */
object eu_m_thread_create(object x);
object eu_m_thread_start(object x);
object eu_m_thread_join(object x);
void   eu_m_thread_join_all(void);
object eu_m_thread_self(void);
object eu_m_thread_status(object x);
object eu_m_thread_error(object x);
object eu_m_thread_list(void);
void   eu_m_thread_yield(void);
void   eu_m_thread_sleep(object x);
object eu_m_thread_cpu_count(void);
object eu_m_thread_crash_policy(object x);
object eu_m_thread_send(object x);
object eu_m_thread_recv(void);
object eu_m_thread_try_recv(void);

object eu_m_chan_create(object x);
object eu_m_chan_send(object x);
object eu_m_chan_try_send(object x);
object eu_m_chan_recv(object x);
object eu_m_chan_try_recv(object x);
void   eu_m_chan_close(object x);
object eu_m_chan_is_closed(object x);
object eu_m_chan_len(object x);
object eu_m_chan_cap(object x);
void   eu_m_chan_destroy(object x);
object eu_m_chan_select(object x);

object eu_m_mutex_create(void);
void   eu_m_mutex_lock(object x);
object eu_m_mutex_trylock(object x);
void   eu_m_mutex_unlock(object x);
void   eu_m_mutex_destroy(object x);

object eu_m_cond_create(void);
void   eu_m_cond_wait(object x);
object eu_m_cond_timedwait(object x);
void   eu_m_cond_signal(object x);
void   eu_m_cond_broadcast(object x);
void   eu_m_cond_destroy(object x);

object eu_m_shared_create(object x);
object eu_m_shared_get(object x);
void   eu_m_shared_set(object x);
object eu_m_shared_add(object x);
void   eu_m_shared_destroy(object x);

object eu_m_shared_freeze(object x);
object eu_m_frozen_len(object x);
object eu_m_frozen_at(object x);
object eu_m_frozen_slice(object x);
object eu_m_frozen_get(object x);
void   eu_m_frozen_destroy(object x);

#endif /* BE_THREAD_H_ */
