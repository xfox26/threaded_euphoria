#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <stdint.h>
#include <stdatomic.h>
#include <time.h>
#include <math.h>
#include <setjmp.h>
#ifndef _WIN32
#include <unistd.h>
#endif

#include "alldefs.h"
#include "be_alloc.h"
#include "be_runtime.h"
#include "be_task.h"
#include "be_os_thread.h"
#include "be_thread.h"

/* global.h redefines malloc/free/realloc to HeapAlloc/HeapFree/HeapReAlloc
 * on _WIN32 without redefining calloc, and HeapReAlloc(h,0,NULL,n) returns NULL.
 * Undefine all three so eu_msg_t and thread registries consistently use raw
 * C CRT malloc/calloc/realloc/free (ADR-008). */
#undef malloc
#undef free
#undef realloc

extern char *TempErrName;

/* =========================================================================
 * 1. Neutral Cross-Thread Wire Transport (eu_msg_t — ADR-008)
 *    Uses raw system malloc/realloc/free (zero TLS slab ties).
 * ========================================================================= */

static int eu_msg_ensure(eu_msg_t *msg, size_t needed)
{
	size_t new_cap;
	eu_wire_node_t *new_nodes;

	if (needed <= msg->cap) {
		return 1;
	}
	new_cap = msg->cap ? msg->cap : 16;
	while (new_cap < needed) {
		new_cap *= 2;
	}
	new_nodes = (eu_wire_node_t *)realloc(msg->nodes, new_cap * sizeof(eu_wire_node_t));
	if (new_nodes == NULL) {
		return 0;
	}
	msg->nodes = new_nodes;
	msg->cap = new_cap;
	return 1;
}

static size_t eu_msg_reserve(eu_msg_t *msg, size_t n)
{
	size_t start = msg->count;
	if (!eu_msg_ensure(msg, msg->count + n)) {
		return (size_t)-1;
	}
	msg->count += n;
	return start;
}

static int eu_msg_pack_node(eu_msg_t *msg, size_t slot, object obj)
{
	if (obj == NOVALUE) {
		msg->nodes[slot].tag = EU_WIRE_NOVALUE;
		msg->nodes[slot].v.i = 0;
		return 1;
	}
	if (IS_ATOM_INT(obj)) {
		msg->nodes[slot].tag = EU_WIRE_INT;
		msg->nodes[slot].v.i = (intptr_t)obj;
		return 1;
	}
	if (IS_ATOM_DBL(obj)) {
		msg->nodes[slot].tag = EU_WIRE_DBL;
		msg->nodes[slot].v.d = DBL_PTR(obj)->dbl;
		return 1;
	}
	/* Sequence */
	{
		s1_ptr s = SEQ_PTR(obj);
		size_t len = (size_t)s->length;
		size_t first = 0;
		size_t k;

		if (len > 0) {
			first = eu_msg_reserve(msg, len);
			if (first == (size_t)-1) {
				return 0;
			}
		}
		msg->nodes[slot].tag = EU_WIRE_SEQ;
		msg->nodes[slot].v.seq.len = len;
		msg->nodes[slot].v.seq.first_child = first;

		for (k = 0; k < len; k++) {
			if (!eu_msg_pack_node(msg, first + k, s->base[k + 1])) {
				return 0;
			}
		}
		return 1;
	}
}

eu_msg_t *eu_msg_pack(object obj)
{
	eu_msg_t *msg = (eu_msg_t *)malloc(sizeof(eu_msg_t));
	if (msg == NULL) {
		return NULL;
	}
	msg->nodes = NULL;
	msg->count = 0;
	msg->cap = 0;

	if (eu_msg_reserve(msg, 1) == (size_t)-1) {
		free(msg);
		return NULL;
	}
	if (!eu_msg_pack_node(msg, 0, obj)) {
		eu_msg_free(msg);
		return NULL;
	}
	return msg;
}

static object eu_msg_unpack_node(const eu_msg_t *msg, size_t slot)
{
	const eu_wire_node_t *node = &msg->nodes[slot];
	switch (node->tag) {
		case EU_WIRE_NOVALUE:
			return NOVALUE;
		case EU_WIRE_INT:
			return (object)node->v.i;
		case EU_WIRE_DBL:
			return NewDouble(node->v.d);
		case EU_WIRE_SEQ: {
			size_t len = node->v.seq.len;
			size_t first = node->v.seq.first_child;
			s1_ptr s = NewS1((intptr_t)len);
			size_t k;
			for (k = 0; k < len; k++) {
				s->base[k + 1] = eu_msg_unpack_node(msg, first + k);
			}
			return MAKE_SEQ(s);
		}
		default:
			return NOVALUE;
	}
}

object eu_msg_unpack(const eu_msg_t *msg)
{
	if (msg == NULL || msg->count == 0) {
		return NOVALUE;
	}
	return eu_msg_unpack_node(msg, 0);
}

void eu_msg_free(eu_msg_t *msg)
{
	if (msg != NULL) {
		free(msg->nodes);
		free(msg);
	}
}

eu_msg_t **eu_msg_array_alloc(size_t count)
{
	return (eu_msg_t **)calloc(count ? count : 1, sizeof(eu_msg_t *));
}

void eu_tls_pack_slots(object **slots, size_t n, eu_msg_t ***out_msgs, size_t *out_count)
{
	eu_msg_t **arr;
	size_t i;

	if (n == 0) {
		*out_msgs = NULL;
		*out_count = 0;
		return;
	}
	arr = (eu_msg_t **)calloc(n, sizeof(eu_msg_t *));
	if (arr == NULL) {
		*out_msgs = NULL;
		*out_count = 0;
		return;
	}
	for (i = 0; i < n; i++) {
		object v = *slots[i];
		if (v != NOVALUE) {
			arr[i] = eu_msg_pack(v);
		}
	}
	*out_msgs = arr;
	*out_count = n;
}

void eu_tls_unpack_slots(object **slots, size_t n, eu_msg_t **msgs, size_t count)
{
	size_t i;
	size_t limit = (n < count) ? n : count;
	for (i = 0; i < limit; i++) {
		if (msgs[i] != NULL) {
			object old_val = *slots[i];
			if (old_val != NOVALUE) {
				DeRef(old_val);
			}
			*slots[i] = eu_msg_unpack(msgs[i]);
		}
	}
}

static int eu_obj_has_direct_cleanup(object v)
{
	if (v == NOVALUE || IS_ATOM_INT(v)) {
		return 0;
	}
	if (IS_ATOM_DBL(v)) {
		return DBL_PTR(v)->cleanup != NULL;
	}
	return SEQ_PTR(v)->cleanup != NULL;
}

void eu_tls_cleanup_slots(object **slots, size_t n)
{
	size_t i;
	if (slots == NULL) {
		return;
	}
	/* Pass 1: run top-level delete_routine destructors in reverse order while
	 * literals, handle doubles, and plain globals remain alive. */
	for (i = n; i-- > 0; ) {
		object v = *slots[i];
		if (v != NOVALUE && eu_obj_has_direct_cleanup(v)) {
			*slots[i] = NOVALUE;
			DeRef(v);
		}
	}
	/* Pass 2: release all remaining heap-allocated slots in reverse order. */
	for (i = n; i-- > 0; ) {
		object v = *slots[i];
		if (v != NOVALUE) {
			*slots[i] = NOVALUE;
			DeRef(v);
		}
	}
}

void eu_tls_pack_array(const object *slots, size_t n, eu_msg_t ***out_msgs, size_t *out_count)
{
	eu_msg_t **arr;
	size_t i;

	if (n == 0 || slots == NULL) {
		*out_msgs = NULL;
		*out_count = 0;
		return;
	}
	arr = (eu_msg_t **)calloc(n, sizeof(eu_msg_t *));
	if (arr == NULL) {
		*out_msgs = NULL;
		*out_count = 0;
		return;
	}
	for (i = 0; i < n; i++) {
		object v = slots[i];
		if (v != NOVALUE) {
			arr[i] = eu_msg_pack(v);
		}
	}
	*out_msgs = arr;
	*out_count = n;
}

void eu_tls_unpack_array(object *slots, size_t n, eu_msg_t **msgs, size_t count)
{
	size_t i;
	size_t limit;
	if (slots == NULL || msgs == NULL) {
		return;
	}
	limit = (n < count) ? n : count;
	for (i = 0; i < limit; i++) {
		if (msgs[i] != NULL) {
			object old_val = slots[i];
			if (old_val != NOVALUE) {
				DeRef(old_val);
			}
			slots[i] = eu_msg_unpack(msgs[i]);
		}
	}
}

void eu_tls_cleanup_array(object *slots, size_t n)
{
	size_t i;
	if (slots == NULL) {
		return;
	}
	/* Pass 1: run top-level delete_routine destructors in reverse order while
	 * literals, handle doubles (e.g. shared/chan/mutex IDs), and plain globals
	 * remain alive. */
	for (i = n; i-- > 0; ) {
		object v = slots[i];
		if (v != NOVALUE && eu_obj_has_direct_cleanup(v)) {
			slots[i] = NOVALUE;
			DeRef(v);
		}
	}
	/* Pass 2: release all remaining heap-allocated slots in reverse order. */
	for (i = n; i-- > 0; ) {
		object v = slots[i];
		if (v != NOVALUE) {
			slots[i] = NOVALUE;
			DeRef(v);
		}
	}
}

/* =========================================================================
 * 2. Helpers: Object Conversions & 2-Element Tuple Builders
 * ========================================================================= */

static int eu_obj_to_intptr(object x, intptr_t *out)
{
	if (IS_ATOM_INT(x)) {
		*out = (intptr_t)x;
		return 1;
	}
	if (IS_ATOM_DBL(x)) {
		*out = (intptr_t)DBL_PTR(x)->dbl;
		return 1;
	}
	return 0;
}

static int eu_obj_to_double(object x, eudouble *out)
{
	if (IS_ATOM_INT(x)) {
		*out = (eudouble)(intptr_t)x;
		return 1;
	}
	if (IS_ATOM_DBL(x)) {
		*out = DBL_PTR(x)->dbl;
		return 1;
	}
	return 0;
}

static object eu_intptr_to_obj(intptr_t v)
{
	if (v >= MININT && v <= MAXINT) {
		return (object)v;
	}
	return NewDouble((eudouble)v);
}

static object eu_make_pair(object first, object second)
{
	s1_ptr s = NewS1(2);
	s->base[1] = first;
	s->base[2] = second;
	return MAKE_SEQ(s);
}

static object eu_make_triple(object first, object second, object third)
{
	s1_ptr s = NewS1(3);
	s->base[1] = first;
	s->base[2] = second;
	s->base[3] = third;
	return MAKE_SEQ(s);
}

/* =========================================================================
 * 3. Per-Thread Mailbox (FIFO unbounded queue)
 * ========================================================================= */

typedef struct eu_mb_node {
	eu_msg_t *msg;
	struct eu_mb_node *next;
} eu_mb_node_t;

typedef struct eu_mailbox {
	eu_os_mutex_t lock;
	eu_os_cond_t  cond;
	eu_mb_node_t *head;
	eu_mb_node_t *tail;
	int closed;
} eu_mailbox_t;

static void eu_mailbox_init(eu_mailbox_t *mb)
{
	eu_os_mutex_init(&mb->lock);
	eu_os_cond_init(&mb->cond);
	mb->head = NULL;
	mb->tail = NULL;
	mb->closed = 0;
}

static int eu_mailbox_push(eu_mailbox_t *mb, eu_msg_t *msg)
{
	eu_mb_node_t *node = (eu_mb_node_t *)malloc(sizeof(eu_mb_node_t));
	if (node == NULL) {
		eu_msg_free(msg);
		return 0;
	}
	node->msg = msg;
	node->next = NULL;

	eu_os_mutex_lock(&mb->lock);
	if (mb->closed) {
		eu_os_mutex_unlock(&mb->lock);
		free(node);
		eu_msg_free(msg);
		return 0;
	}
	if (mb->tail != NULL) {
		mb->tail->next = node;
	} else {
		mb->head = node;
	}
	mb->tail = node;
	eu_os_cond_signal(&mb->cond);
	eu_os_mutex_unlock(&mb->lock);
	return 1;
}

static eu_msg_t *eu_mailbox_pop_blocking(eu_mailbox_t *mb)
{
	eu_mb_node_t *node;
	eu_msg_t *msg;

	eu_os_mutex_lock(&mb->lock);
	while (mb->head == NULL && !mb->closed) {
		eu_os_cond_wait(&mb->cond, &mb->lock);
	}
	node = mb->head;
	if (node == NULL) {
		eu_os_mutex_unlock(&mb->lock);
		return NULL;
	}
	mb->head = node->next;
	if (mb->head == NULL) {
		mb->tail = NULL;
	}
	eu_os_mutex_unlock(&mb->lock);

	msg = node->msg;
	free(node);
	return msg;
}

static int eu_mailbox_try_pop(eu_mailbox_t *mb, eu_msg_t **out_msg)
{
	eu_mb_node_t *node;

	eu_os_mutex_lock(&mb->lock);
	node = mb->head;
	if (node == NULL) {
		eu_os_mutex_unlock(&mb->lock);
		*out_msg = NULL;
		return 0;
	}
	mb->head = node->next;
	if (mb->head == NULL) {
		mb->tail = NULL;
	}
	eu_os_mutex_unlock(&mb->lock);

	*out_msg = node->msg;
	free(node);
	return 1;
}

static void eu_mailbox_close_and_drain(eu_mailbox_t *mb)
{
	eu_mb_node_t *cur;
	eu_os_mutex_lock(&mb->lock);
	mb->closed = 1;
	cur = mb->head;
	mb->head = NULL;
	mb->tail = NULL;
	eu_os_cond_broadcast(&mb->cond);
	eu_os_mutex_unlock(&mb->lock);

	while (cur != NULL) {
		eu_mb_node_t *next = cur->next;
		eu_msg_free(cur->msg);
		free(cur);
		cur = next;
	}
}

static void eu_mailbox_destroy(eu_mailbox_t *mb)
{
	eu_mailbox_close_and_drain(mb);
	eu_os_cond_destroy(&mb->cond);
	eu_os_mutex_destroy(&mb->lock);
}

/* =========================================================================
 * 4. Channels (eu_chan_t — Buffered Ring Buffer & Unbuffered Rendezvous)
 * ========================================================================= */

typedef struct eu_select_waiter {
	eu_os_mutex_t lock;
	eu_os_cond_t  cond;
	int notified;
} eu_select_waiter_t;

typedef struct eu_chan_wait_link {
	eu_select_waiter_t *waiter;
	struct eu_chan_wait_link *next;
} eu_chan_wait_link_t;

typedef struct eu_chan {
	intptr_t id;
	eu_os_mutex_t lock;
	eu_os_cond_t  can_send;
	eu_os_cond_t  can_recv;
	eu_os_cond_t  sender_turn;
	eu_os_cond_t  handoff_done;

	size_t cap;
	/* Buffered state (cap > 0) */
	eu_msg_t **buf;
	size_t head;
	size_t tail;
	size_t count;

	/* Unbuffered state (cap == 0) */
	int has_sender;
	eu_msg_t *handoff_msg;
	int handoff_taken;
	int waiting_receivers;

	/* Registered chan_select() waiters (always locked: ch->lock -> waiter->lock) */
	eu_chan_wait_link_t *select_waiters;

	int closed;
	_Atomic int refcount;
	struct eu_chan *next;
} eu_chan_t;

static void eu_chan_notify_select_locked(eu_chan_t *ch)
{
	eu_chan_wait_link_t *w = ch->select_waiters;
	while (w != NULL) {
		eu_os_mutex_lock(&w->waiter->lock);
		w->waiter->notified = 1;
		eu_os_cond_signal(&w->waiter->cond);
		eu_os_mutex_unlock(&w->waiter->lock);
		w = w->next;
	}
}

static eu_os_mutex_t eu_chan_reg_mutex = EU_OS_MUTEX_INIT;
static eu_chan_t *eu_chan_list = NULL;
static intptr_t eu_next_chan_id = 1;
static _Atomic int eu_open_chan_count = 0;

static void eu_chan_release(eu_chan_t *ch)
{
	if (atomic_fetch_sub(&ch->refcount, 1) == 1) {
		if (ch->buf != NULL) {
			while (ch->count > 0) {
				eu_msg_free(ch->buf[ch->head]);
				ch->head = (ch->head + 1) % ch->cap;
				ch->count--;
			}
			free(ch->buf);
		}
		if (ch->handoff_msg != NULL) {
			eu_msg_free(ch->handoff_msg);
		}
		eu_os_cond_destroy(&ch->can_send);
		eu_os_cond_destroy(&ch->can_recv);
		eu_os_cond_destroy(&ch->sender_turn);
		eu_os_cond_destroy(&ch->handoff_done);
		eu_os_mutex_destroy(&ch->lock);
		free(ch);
	}
}

static eu_chan_t *eu_chan_acquire(intptr_t id)
{
	eu_chan_t *cur;
	eu_os_mutex_lock(&eu_chan_reg_mutex);
	cur = eu_chan_list;
	while (cur != NULL) {
		if (cur->id == id) {
			atomic_fetch_add(&cur->refcount, 1);
			eu_os_mutex_unlock(&eu_chan_reg_mutex);
			return cur;
		}
		cur = cur->next;
	}
	eu_os_mutex_unlock(&eu_chan_reg_mutex);
	return NULL;
}

object eu_m_chan_create(object x)
{
	intptr_t cap_in = 0;
	eu_chan_t *ch;

	if (!eu_obj_to_intptr(x, &cap_in) || cap_in < 0) {
		RTFatal("chan_create: capacity must be a non-negative integer");
	}
	ch = (eu_chan_t *)calloc(1, sizeof(eu_chan_t));
	if (ch == NULL) {
		SpaceMessage();
	}
	ch->cap = (size_t)cap_in;
	if (ch->cap > 0) {
		ch->buf = (eu_msg_t **)calloc(ch->cap, sizeof(eu_msg_t *));
		if (ch->buf == NULL) {
			free(ch);
			SpaceMessage();
		}
	}
	eu_os_mutex_init(&ch->lock);
	eu_os_cond_init(&ch->can_send);
	eu_os_cond_init(&ch->can_recv);
	eu_os_cond_init(&ch->sender_turn);
	eu_os_cond_init(&ch->handoff_done);
	atomic_init(&ch->refcount, 1);

	eu_os_mutex_lock(&eu_chan_reg_mutex);
	ch->id = eu_next_chan_id++;
	ch->next = eu_chan_list;
	eu_chan_list = ch;
	atomic_fetch_add(&eu_open_chan_count, 1);
	eu_os_mutex_unlock(&eu_chan_reg_mutex);

	return eu_intptr_to_obj(ch->id);
}

static int eu_chan_send_impl_ex(eu_chan_t *ch, eu_msg_t *msg, int nonblocking, int keep_on_fail)
{
	int status = EU_CHAN_OK;

	eu_os_mutex_lock(&ch->lock);
	if (ch->cap > 0) {
		/* Buffered channel */
		if (nonblocking) {
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				if (!keep_on_fail) eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
			if (ch->count == ch->cap) {
				eu_os_mutex_unlock(&ch->lock);
				if (!keep_on_fail) eu_msg_free(msg);
				return EU_CHAN_FULL;
			}
		} else {
			while (ch->count == ch->cap && !ch->closed) {
				eu_os_cond_wait(&ch->can_send, &ch->lock);
			}
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				if (!keep_on_fail) eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
		}
		ch->buf[ch->tail] = msg;
		ch->tail = (ch->tail + 1) % ch->cap;
		ch->count++;
		eu_os_cond_signal(&ch->can_recv);
		eu_chan_notify_select_locked(ch);
		eu_os_mutex_unlock(&ch->lock);
		return EU_CHAN_OK;
	} else {
		/* Unbuffered channel (Go-style synchronous rendezvous) */
		if (nonblocking) {
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				if (!keep_on_fail) eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
			if (ch->has_sender || ch->waiting_receivers == 0) {
				eu_os_mutex_unlock(&ch->lock);
				if (!keep_on_fail) eu_msg_free(msg);
				return EU_CHAN_FULL;
			}
		} else {
			while (ch->has_sender && !ch->closed) {
				eu_os_cond_wait(&ch->sender_turn, &ch->lock);
			}
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				if (!keep_on_fail) eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
		}
		ch->has_sender = 1;
		ch->handoff_msg = msg;
		ch->handoff_taken = 0;
		eu_os_cond_signal(&ch->can_recv);
		eu_chan_notify_select_locked(ch);

		while (!ch->handoff_taken && !ch->closed) {
			eu_os_cond_wait(&ch->handoff_done, &ch->lock);
		}
		if (ch->handoff_taken) {
			status = EU_CHAN_OK;
		} else {
			/* Closed while waiting for receiver */
			if (ch->handoff_msg != NULL) {
				if (!keep_on_fail) eu_msg_free(ch->handoff_msg);
				ch->handoff_msg = NULL;
			}
			status = EU_CHAN_CLOSED;
		}
		ch->has_sender = 0;
		eu_os_cond_signal(&ch->sender_turn);
		eu_chan_notify_select_locked(ch);
		eu_os_mutex_unlock(&ch->lock);
		return status;
	}
}

static int eu_chan_send_impl(eu_chan_t *ch, eu_msg_t *msg, int nonblocking)
{
	return eu_chan_send_impl_ex(ch, msg, nonblocking, 0);
}

static int eu_chan_recv_impl(eu_chan_t *ch, eu_msg_t **out_msg, int nonblocking)
{
	*out_msg = NULL;
	eu_os_mutex_lock(&ch->lock);
	if (ch->cap > 0) {
		/* Buffered channel */
		if (nonblocking) {
			if (ch->count > 0) {
				*out_msg = ch->buf[ch->head];
				ch->buf[ch->head] = NULL;
				ch->head = (ch->head + 1) % ch->cap;
				ch->count--;
				eu_os_cond_signal(&ch->can_send);
				eu_chan_notify_select_locked(ch);
				eu_os_mutex_unlock(&ch->lock);
				return EU_CHAN_OK;
			}
			{
				int st = ch->closed ? EU_CHAN_CLOSED : EU_CHAN_EMPTY;
				eu_os_mutex_unlock(&ch->lock);
				return st;
			}
		} else {
			while (ch->count == 0 && !ch->closed) {
				eu_os_cond_wait(&ch->can_recv, &ch->lock);
			}
			if (ch->count == 0) {
				eu_os_mutex_unlock(&ch->lock);
				return EU_CHAN_CLOSED;
			}
			*out_msg = ch->buf[ch->head];
			ch->buf[ch->head] = NULL;
			ch->head = (ch->head + 1) % ch->cap;
			ch->count--;
			eu_os_cond_signal(&ch->can_send);
			eu_chan_notify_select_locked(ch);
			eu_os_mutex_unlock(&ch->lock);
			return EU_CHAN_OK;
		}
	} else {
		/* Unbuffered channel */
		if (nonblocking) {
			if (ch->has_sender && !ch->handoff_taken) {
				*out_msg = ch->handoff_msg;
				ch->handoff_msg = NULL;
				ch->handoff_taken = 1;
				eu_os_cond_signal(&ch->handoff_done);
				eu_os_mutex_unlock(&ch->lock);
				return EU_CHAN_OK;
			}
			{
				int st = ch->closed ? EU_CHAN_CLOSED : EU_CHAN_EMPTY;
				eu_os_mutex_unlock(&ch->lock);
				return st;
			}
		} else {
			ch->waiting_receivers++;
			eu_chan_notify_select_locked(ch);
			while ((!ch->has_sender || ch->handoff_taken) && !ch->closed) {
				eu_os_cond_wait(&ch->can_recv, &ch->lock);
			}
			ch->waiting_receivers--;
			if (!ch->has_sender || ch->handoff_taken) {
				eu_os_mutex_unlock(&ch->lock);
				return EU_CHAN_CLOSED;
			}
			*out_msg = ch->handoff_msg;
			ch->handoff_msg = NULL;
			ch->handoff_taken = 1;
			eu_os_cond_signal(&ch->handoff_done);
			eu_os_mutex_unlock(&ch->lock);
			return EU_CHAN_OK;
		}
	}
}

static void eu_chan_close_internal(eu_chan_t *ch)
{
	eu_os_mutex_lock(&ch->lock);
	ch->closed = 1;
	eu_os_cond_broadcast(&ch->can_send);
	eu_os_cond_broadcast(&ch->can_recv);
	eu_os_cond_broadcast(&ch->sender_turn);
	eu_os_cond_broadcast(&ch->handoff_done);
	eu_chan_notify_select_locked(ch);
	eu_os_mutex_unlock(&ch->lock);
}

object eu_m_chan_send(object x)
{
	s1_ptr s;
	intptr_t id;
	eu_chan_t *ch;
	eu_msg_t *msg;
	int st;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("chan_send: expected {ch, value}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &id)) {
		RTFatal("chan_send: invalid channel handle");
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return EU_CHAN_CLOSED;
	}
	msg = eu_msg_pack(s->base[2]);
	if (msg == NULL) {
		eu_chan_release(ch);
		SpaceMessage();
	}
	st = eu_chan_send_impl(ch, msg, 0);
	eu_chan_release(ch);
	return st;
}

object eu_m_chan_try_send(object x)
{
	s1_ptr s;
	intptr_t id;
	eu_chan_t *ch;
	eu_msg_t *msg;
	int st;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("chan_try_send: expected {ch, value}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &id)) {
		RTFatal("chan_try_send: invalid channel handle");
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return EU_CHAN_CLOSED;
	}
	msg = eu_msg_pack(s->base[2]);
	if (msg == NULL) {
		eu_chan_release(ch);
		SpaceMessage();
	}
	st = eu_chan_send_impl(ch, msg, 1);
	eu_chan_release(ch);
	return st;
}

object eu_m_chan_recv(object x)
{
	intptr_t id;
	eu_chan_t *ch;
	eu_msg_t *msg = NULL;
	int st;
	object val = 0;

	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("chan_recv: invalid channel handle");
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return eu_make_pair(EU_CHAN_CLOSED, 0);
	}
	st = eu_chan_recv_impl(ch, &msg, 0);
	eu_chan_release(ch);
	if (st == EU_CHAN_OK && msg != NULL) {
		val = eu_msg_unpack(msg);
		eu_msg_free(msg);
	}
	return eu_make_pair(st, val);
}

object eu_m_chan_try_recv(object x)
{
	intptr_t id;
	eu_chan_t *ch;
	eu_msg_t *msg = NULL;
	int st;
	object val = 0;

	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("chan_try_recv: invalid channel handle");
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return eu_make_pair(EU_CHAN_CLOSED, 0);
	}
	st = eu_chan_recv_impl(ch, &msg, 1);
	eu_chan_release(ch);
	if (st == EU_CHAN_OK && msg != NULL) {
		val = eu_msg_unpack(msg);
		eu_msg_free(msg);
	}
	return eu_make_pair(st, val);
}

void eu_m_chan_close(object x)
{
	intptr_t id;
	eu_chan_t *ch;
	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("chan_close: invalid channel handle");
	}
	ch = eu_chan_acquire(id);
	if (ch != NULL) {
		eu_chan_close_internal(ch);
		eu_chan_release(ch);
	}
}

object eu_m_chan_is_closed(object x)
{
	intptr_t id;
	eu_chan_t *ch;
	int closed;
	if (!eu_obj_to_intptr(x, &id)) {
		return 1;
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return 1;
	}
	eu_os_mutex_lock(&ch->lock);
	closed = ch->closed;
	eu_os_mutex_unlock(&ch->lock);
	eu_chan_release(ch);
	return closed ? 1 : 0;
}

object eu_m_chan_len(object x)
{
	intptr_t id;
	eu_chan_t *ch;
	size_t len;
	if (!eu_obj_to_intptr(x, &id)) {
		return 0;
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return 0;
	}
	eu_os_mutex_lock(&ch->lock);
	len = ch->cap > 0 ? ch->count : (size_t)(ch->has_sender && !ch->handoff_taken ? 1 : 0);
	eu_os_mutex_unlock(&ch->lock);
	eu_chan_release(ch);
	return eu_intptr_to_obj((intptr_t)len);
}

object eu_m_chan_cap(object x)
{
	intptr_t id;
	eu_chan_t *ch;
	size_t cap;
	if (!eu_obj_to_intptr(x, &id)) {
		return 0;
	}
	ch = eu_chan_acquire(id);
	if (ch == NULL) {
		return 0;
	}
	cap = ch->cap;
	eu_chan_release(ch);
	return eu_intptr_to_obj((intptr_t)cap);
}

void eu_m_chan_destroy(object x)
{
	intptr_t id;
	eu_chan_t **pp, *found = NULL;

	if (!eu_obj_to_intptr(x, &id)) {
		return;
	}
	eu_os_mutex_lock(&eu_chan_reg_mutex);
	pp = &eu_chan_list;
	while (*pp != NULL) {
		if ((*pp)->id == id) {
			found = *pp;
			*pp = found->next;
			atomic_fetch_sub(&eu_open_chan_count, 1);
			break;
		}
		pp = &(*pp)->next;
	}
	eu_os_mutex_unlock(&eu_chan_reg_mutex);

	if (found != NULL) {
		eu_chan_close_internal(found);
		eu_chan_release(found);
	}
}

typedef struct eu_select_case {
	int op;           /* EU_SELECT_RECV or EU_SELECT_SEND */
	eu_chan_t *ch;    /* acquired channel ref (or NULL if invalid/closed) */
	eu_msg_t *msg;    /* pre-packed message for EU_SELECT_SEND */
	int registered;   /* whether link is attached to ch->select_waiters */
	eu_chan_wait_link_t link;
} eu_select_case_t;

static _Atomic uint32_t eu_select_fair_ctr = 0;

object eu_m_chan_select(object x)
{
	s1_ptr outer, cases_seq;
	eudouble timeout_sec = -1.0;
	size_t n, i;
	eu_select_case_t *cases = NULL;
	eu_select_waiter_t waiter;
	int use_timeout = 0;
	int nonblocking = 0;
	double deadline = 0.0;
	object ret_val = 0;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("chan_select: expected {cases, timeout_sec}");
	}
	outer = SEQ_PTR(x);
	if (!IS_SEQUENCE(outer->base[1])) {
		RTFatal("chan_select: cases must be a sequence");
	}
	if (!eu_obj_to_double(outer->base[2], &timeout_sec)) {
		RTFatal("chan_select: timeout must be an atom");
	}
	cases_seq = SEQ_PTR(outer->base[1]);
	n = (size_t)cases_seq->length;

	if (timeout_sec == 0.0) {
		nonblocking = 1;
	} else if (timeout_sec > 0.0) {
		use_timeout = 1;
		deadline = eu_os_monotonic_now() + (double)timeout_sec;
	}

	if (n == 0) {
		if (use_timeout) {
			eu_os_sleep((double)timeout_sec);
		}
		return eu_make_triple(EU_SELECT_TIMEOUT, 0, 0);
	}

	cases = (eu_select_case_t *)calloc(n, sizeof(eu_select_case_t));
	if (cases == NULL) {
		SpaceMessage();
	}

	/* Parse and acquire all case channel handles */
	for (i = 0; i < n; i++) {
		object c = cases_seq->base[i + 1];
		intptr_t ch_id = 0;
		if (IS_ATOM(c)) {
			/* Shorthand: atom ch => receive */
			if (!eu_obj_to_intptr(c, &ch_id)) {
				goto bad_case;
			}
			cases[i].op = EU_SELECT_RECV;
			cases[i].ch = eu_chan_acquire(ch_id);
		} else {
			s1_ptr cs = SEQ_PTR(c);
			if (cs->length == 1) {
				if (!eu_obj_to_intptr(cs->base[1], &ch_id)) {
					goto bad_case;
				}
				cases[i].op = EU_SELECT_RECV;
				cases[i].ch = eu_chan_acquire(ch_id);
			} else if (cs->length == 2) {
				intptr_t op = 0;
				if (!eu_obj_to_intptr(cs->base[1], &op) ||
				    op != EU_SELECT_RECV ||
				    !eu_obj_to_intptr(cs->base[2], &ch_id)) {
					goto bad_case;
				}
				cases[i].op = EU_SELECT_RECV;
				cases[i].ch = eu_chan_acquire(ch_id);
			} else if (cs->length == 3) {
				intptr_t op = 0;
				if (!eu_obj_to_intptr(cs->base[1], &op) ||
				    op != EU_SELECT_SEND ||
				    !eu_obj_to_intptr(cs->base[2], &ch_id)) {
					goto bad_case;
				}
				cases[i].op = EU_SELECT_SEND;
				cases[i].ch = eu_chan_acquire(ch_id);
				if (cases[i].ch != NULL) {
					cases[i].msg = eu_msg_pack(cs->base[3]);
					if (cases[i].msg == NULL) {
						goto oom_cleanup;
					}
				}
			} else {
				goto bad_case;
			}
		}
	}

	eu_os_mutex_init(&waiter.lock);
	eu_os_cond_init(&waiter.cond);
	waiter.notified = 0;

	/* Register waiter on each distinct valid channel before polling (prevents lost wakeups) */
	if (!nonblocking) {
		for (i = 0; i < n; i++) {
			eu_chan_t *ch = cases[i].ch;
			size_t j;
			int dup = 0;
			if (ch == NULL) continue;
			for (j = 0; j < i; j++) {
				if (cases[j].ch == ch) {
					dup = 1;
					break;
				}
			}
			if (!dup) {
				cases[i].link.waiter = &waiter;
				eu_os_mutex_lock(&ch->lock);
				cases[i].link.next = ch->select_waiters;
				ch->select_waiters = &cases[i].link;
				eu_os_mutex_unlock(&ch->lock);
				cases[i].registered = 1;
			}
		}
	}

	{
		uint32_t start = atomic_fetch_add(&eu_select_fair_ctr, 1);
		int done_status = EU_SELECT_TIMEOUT;
		intptr_t done_index = 0;
		eu_msg_t *recv_msg = NULL;

		while (1) {
			/* Clear notified flag BEFORE scanning all cases */
			if (!nonblocking) {
				eu_os_mutex_lock(&waiter.lock);
				waiter.notified = 0;
				eu_os_mutex_unlock(&waiter.lock);
			}

			for (i = 0; i < n; i++) {
				size_t idx = (start + i) % n;
				eu_chan_t *ch = cases[idx].ch;
				if (ch == NULL) {
					done_status = EU_SELECT_CLOSED;
					done_index = (intptr_t)(idx + 1);
					goto select_done;
				}
				if (cases[idx].op == EU_SELECT_RECV) {
					eu_msg_t *m = NULL;
					int st = eu_chan_recv_impl(ch, &m, 1);
					if (st == EU_CHAN_OK) {
						done_status = EU_SELECT_RECV;
						done_index = (intptr_t)(idx + 1);
						recv_msg = m;
						goto select_done;
					} else if (st == EU_CHAN_CLOSED) {
						done_status = EU_SELECT_CLOSED;
						done_index = (intptr_t)(idx + 1);
						goto select_done;
					}
				} else {
					int st = eu_chan_send_impl_ex(ch, cases[idx].msg, 1, 1);
					if (st == EU_CHAN_OK) {
						cases[idx].msg = NULL; /* ownership transferred */
						done_status = EU_SELECT_SEND;
						done_index = (intptr_t)(idx + 1);
						goto select_done;
					} else if (st == EU_CHAN_CLOSED) {
						done_status = EU_SELECT_CLOSED;
						done_index = (intptr_t)(idx + 1);
						goto select_done;
					}
				}
			}

			if (nonblocking) {
				done_status = EU_SELECT_TIMEOUT;
				done_index = 0;
				break;
			}

			if (use_timeout) {
				double rem = deadline - eu_os_monotonic_now();
				if (rem <= 0.0) {
					done_status = EU_SELECT_TIMEOUT;
					done_index = 0;
					break;
				}
				eu_os_mutex_lock(&waiter.lock);
				if (!waiter.notified) {
					eu_os_cond_timedwait(&waiter.cond, &waiter.lock, rem);
				}
				eu_os_mutex_unlock(&waiter.lock);
			} else {
				eu_os_mutex_lock(&waiter.lock);
				while (!waiter.notified) {
					eu_os_cond_wait(&waiter.cond, &waiter.lock);
				}
				eu_os_mutex_unlock(&waiter.lock);
			}
			start++;
		}

select_done:
		/* Unregister all links BEFORE destroying waiter */
		for (i = 0; i < n; i++) {
			if (cases[i].registered && cases[i].ch != NULL) {
				eu_chan_t *ch = cases[i].ch;
				eu_chan_wait_link_t **pp;
				eu_os_mutex_lock(&ch->lock);
				pp = &ch->select_waiters;
				while (*pp != NULL) {
					if (*pp == &cases[i].link) {
						*pp = cases[i].link.next;
						break;
					}
					pp = &(*pp)->next;
				}
				eu_os_mutex_unlock(&ch->lock);
			}
		}
		eu_os_cond_destroy(&waiter.cond);
		eu_os_mutex_destroy(&waiter.lock);

		for (i = 0; i < n; i++) {
			if (cases[i].msg != NULL) {
				eu_msg_free(cases[i].msg);
			}
			if (cases[i].ch != NULL) {
				eu_chan_release(cases[i].ch);
			}
		}
		free(cases);

		if (done_status == EU_SELECT_RECV && recv_msg != NULL) {
			ret_val = eu_msg_unpack(recv_msg);
			eu_msg_free(recv_msg);
		}
		return eu_make_triple(done_status, eu_intptr_to_obj(done_index), ret_val);
	}

bad_case:
	for (i = 0; i < n; i++) {
		if (cases[i].msg != NULL) eu_msg_free(cases[i].msg);
		if (cases[i].ch != NULL) eu_chan_release(cases[i].ch);
	}
	free(cases);
	RTFatal("chan_select: invalid case descriptor (expected ch, {ch}, {SELECT_RECV, ch}, or {SELECT_SEND, ch, value})");
	return 0;

oom_cleanup:
	for (i = 0; i < n; i++) {
		if (cases[i].msg != NULL) eu_msg_free(cases[i].msg);
		if (cases[i].ch != NULL) eu_chan_release(cases[i].ch);
	}
	free(cases);
	SpaceMessage();
	return 0;
}

/* =========================================================================
 * 5. Mutexes (eu_mutex_t)
 * ========================================================================= */

typedef struct eu_user_mutex {
	intptr_t id;
	eu_os_mutex_t lock;
	_Atomic int refcount;
	struct eu_user_mutex *next;
} eu_user_mutex_t;

static eu_os_mutex_t eu_mtx_reg_mutex = EU_OS_MUTEX_INIT;
static eu_user_mutex_t *eu_mtx_list = NULL;
static intptr_t eu_next_mtx_id = 1;
static _Atomic int eu_open_mtx_count = 0;

static void eu_user_mutex_release(eu_user_mutex_t *m)
{
	if (atomic_fetch_sub(&m->refcount, 1) == 1) {
		eu_os_mutex_destroy(&m->lock);
		free(m);
	}
}

static eu_user_mutex_t *eu_user_mutex_acquire(intptr_t id)
{
	eu_user_mutex_t *cur;
	eu_os_mutex_lock(&eu_mtx_reg_mutex);
	cur = eu_mtx_list;
	while (cur != NULL) {
		if (cur->id == id) {
			atomic_fetch_add(&cur->refcount, 1);
			eu_os_mutex_unlock(&eu_mtx_reg_mutex);
			return cur;
		}
		cur = cur->next;
	}
	eu_os_mutex_unlock(&eu_mtx_reg_mutex);
	return NULL;
}

object eu_m_mutex_create(void)
{
	eu_user_mutex_t *m = (eu_user_mutex_t *)calloc(1, sizeof(eu_user_mutex_t));
	if (m == NULL) {
		SpaceMessage();
	}
	eu_os_mutex_init(&m->lock);
	atomic_init(&m->refcount, 1);

	eu_os_mutex_lock(&eu_mtx_reg_mutex);
	m->id = eu_next_mtx_id++;
	m->next = eu_mtx_list;
	eu_mtx_list = m;
	atomic_fetch_add(&eu_open_mtx_count, 1);
	eu_os_mutex_unlock(&eu_mtx_reg_mutex);

	return eu_intptr_to_obj(m->id);
}

void eu_m_mutex_lock(object x)
{
	intptr_t id;
	eu_user_mutex_t *m;
	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("mutex_lock: invalid mutex handle");
	}
	m = eu_user_mutex_acquire(id);
	if (m == NULL) {
		RTFatal("mutex_lock: invalid or destroyed mutex handle");
	}
	eu_os_mutex_lock(&m->lock);
	eu_user_mutex_release(m);
}

object eu_m_mutex_trylock(object x)
{
	intptr_t id;
	eu_user_mutex_t *m;
	int got;
	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("mutex_trylock: invalid mutex handle");
	}
	m = eu_user_mutex_acquire(id);
	if (m == NULL) {
		RTFatal("mutex_trylock: invalid or destroyed mutex handle");
	}
	got = eu_os_mutex_trylock(&m->lock);
	eu_user_mutex_release(m);
	return got ? 1 : 0;
}

void eu_m_mutex_unlock(object x)
{
	intptr_t id;
	eu_user_mutex_t *m;
	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("mutex_unlock: invalid mutex handle");
	}
	m = eu_user_mutex_acquire(id);
	if (m == NULL) {
		RTFatal("mutex_unlock: invalid or destroyed mutex handle");
	}
	eu_os_mutex_unlock(&m->lock);
	eu_user_mutex_release(m);
}

void eu_m_mutex_destroy(object x)
{
	intptr_t id;
	eu_user_mutex_t **pp, *found = NULL;

	if (!eu_obj_to_intptr(x, &id)) {
		return;
	}
	eu_os_mutex_lock(&eu_mtx_reg_mutex);
	pp = &eu_mtx_list;
	while (*pp != NULL) {
		if ((*pp)->id == id) {
			found = *pp;
			*pp = found->next;
			atomic_fetch_sub(&eu_open_mtx_count, 1);
			break;
		}
		pp = &(*pp)->next;
	}
	eu_os_mutex_unlock(&eu_mtx_reg_mutex);

	if (found != NULL) {
		eu_user_mutex_release(found);
	}
}

/* =========================================================================
 * 5B. Condition Variables (eu_user_cond_t)
 * ========================================================================= */

typedef struct eu_user_cond {
	intptr_t id;
	eu_os_cond_t cond;
	_Atomic int refcount;
	struct eu_user_cond *next;
} eu_user_cond_t;

static eu_os_mutex_t eu_cond_reg_mutex = EU_OS_MUTEX_INIT;
static eu_user_cond_t *eu_cond_list = NULL;
static intptr_t eu_next_cond_id = 1;
static _Atomic int eu_open_cond_count = 0;

static void eu_user_cond_release(eu_user_cond_t *cv)
{
	if (atomic_fetch_sub(&cv->refcount, 1) == 1) {
		eu_os_cond_destroy(&cv->cond);
		free(cv);
	}
}

static eu_user_cond_t *eu_user_cond_acquire(intptr_t id)
{
	eu_user_cond_t *cur;
	eu_os_mutex_lock(&eu_cond_reg_mutex);
	cur = eu_cond_list;
	while (cur != NULL) {
		if (cur->id == id) {
			atomic_fetch_add(&cur->refcount, 1);
			eu_os_mutex_unlock(&eu_cond_reg_mutex);
			return cur;
		}
		cur = cur->next;
	}
	eu_os_mutex_unlock(&eu_cond_reg_mutex);
	return NULL;
}

object eu_m_cond_create(void)
{
	eu_user_cond_t *cv = (eu_user_cond_t *)calloc(1, sizeof(eu_user_cond_t));
	if (cv == NULL) {
		SpaceMessage();
	}
	eu_os_cond_init(&cv->cond);
	atomic_init(&cv->refcount, 1);

	eu_os_mutex_lock(&eu_cond_reg_mutex);
	cv->id = eu_next_cond_id++;
	cv->next = eu_cond_list;
	eu_cond_list = cv;
	atomic_fetch_add(&eu_open_cond_count, 1);
	eu_os_mutex_unlock(&eu_cond_reg_mutex);

	return eu_intptr_to_obj(cv->id);
}

void eu_m_cond_wait(object x)
{
	s1_ptr s;
	intptr_t cv_id, mtx_id;
	eu_user_cond_t *cv;
	eu_user_mutex_t *m;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("cond_wait: expected {cv, mtx}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &cv_id) || !eu_obj_to_intptr(s->base[2], &mtx_id)) {
		RTFatal("cond_wait: invalid handle");
	}
	cv = eu_user_cond_acquire(cv_id);
	if (cv == NULL) {
		RTFatal("cond_wait: invalid or destroyed cond handle");
	}
	m = eu_user_mutex_acquire(mtx_id);
	if (m == NULL) {
		eu_user_cond_release(cv);
		RTFatal("cond_wait: invalid or destroyed mutex handle");
	}
	eu_os_cond_wait(&cv->cond, &m->lock);
	eu_user_mutex_release(m);
	eu_user_cond_release(cv);
}

object eu_m_cond_timedwait(object x)
{
	s1_ptr s;
	intptr_t cv_id, mtx_id;
	eudouble timeout_sec = 0.0;
	eu_user_cond_t *cv;
	eu_user_mutex_t *m;
	int woken;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 3) {
		RTFatal("cond_timedwait: expected {cv, mtx, timeout_sec}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &cv_id) || !eu_obj_to_intptr(s->base[2], &mtx_id)) {
		RTFatal("cond_timedwait: invalid handle");
	}
	if (!eu_obj_to_double(s->base[3], &timeout_sec) || timeout_sec < 0.0) {
		RTFatal("cond_timedwait: timeout must be a non-negative atom");
	}
	cv = eu_user_cond_acquire(cv_id);
	if (cv == NULL) {
		RTFatal("cond_timedwait: invalid or destroyed cond handle");
	}
	m = eu_user_mutex_acquire(mtx_id);
	if (m == NULL) {
		eu_user_cond_release(cv);
		RTFatal("cond_timedwait: invalid or destroyed mutex handle");
	}
	woken = eu_os_cond_timedwait(&cv->cond, &m->lock, (double)timeout_sec);
	eu_user_mutex_release(m);
	eu_user_cond_release(cv);
	return woken ? 1 : 0;
}

void eu_m_cond_signal(object x)
{
	intptr_t id;
	eu_user_cond_t *cv;
	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("cond_signal: invalid cond handle");
	}
	cv = eu_user_cond_acquire(id);
	if (cv == NULL) {
		RTFatal("cond_signal: invalid or destroyed cond handle");
	}
	eu_os_cond_signal(&cv->cond);
	eu_user_cond_release(cv);
}

void eu_m_cond_broadcast(object x)
{
	intptr_t id;
	eu_user_cond_t *cv;
	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("cond_broadcast: invalid cond handle");
	}
	cv = eu_user_cond_acquire(id);
	if (cv == NULL) {
		RTFatal("cond_broadcast: invalid or destroyed cond handle");
	}
	eu_os_cond_broadcast(&cv->cond);
	eu_user_cond_release(cv);
}

void eu_m_cond_destroy(object x)
{
	intptr_t id;
	eu_user_cond_t **pp, *found = NULL;

	if (!eu_obj_to_intptr(x, &id)) {
		return;
	}
	eu_os_mutex_lock(&eu_cond_reg_mutex);
	pp = &eu_cond_list;
	while (*pp != NULL) {
		if ((*pp)->id == id) {
			found = *pp;
			*pp = found->next;
			atomic_fetch_sub(&eu_open_cond_count, 1);
			break;
		}
		pp = &(*pp)->next;
	}
	eu_os_mutex_unlock(&eu_cond_reg_mutex);

	if (found != NULL) {
		eu_user_cond_release(found);
	}
}

/* =========================================================================
 * 6. Shared Synchronized Variables (eu_shared_t + atomic shared_add)
 * ========================================================================= */

typedef struct eu_shared {
	intptr_t id;
	eu_os_mutex_t lock;
	int is_scalar;
	eu_wire_node_t scalar;
	eu_msg_t *msg;
	_Atomic int refcount;
	struct eu_shared *next;
} eu_shared_t;

static eu_os_mutex_t eu_shared_reg_mutex = EU_OS_MUTEX_INIT;
static eu_shared_t *eu_shared_list = NULL;
static intptr_t eu_next_shared_id = 1;
static _Atomic int eu_open_shared_count = 0;

static void eu_shared_release(eu_shared_t *sv)
{
	if (atomic_fetch_sub(&sv->refcount, 1) == 1) {
		if (sv->msg != NULL) {
			eu_msg_free(sv->msg);
		}
		eu_os_mutex_destroy(&sv->lock);
		free(sv);
	}
}

static eu_shared_t *eu_shared_acquire(intptr_t id)
{
	eu_shared_t *cur;
	eu_os_mutex_lock(&eu_shared_reg_mutex);
	cur = eu_shared_list;
	while (cur != NULL) {
		if (cur->id == id) {
			atomic_fetch_add(&cur->refcount, 1);
			eu_os_mutex_unlock(&eu_shared_reg_mutex);
			return cur;
		}
		cur = cur->next;
	}
	eu_os_mutex_unlock(&eu_shared_reg_mutex);
	return NULL;
}

static void eu_shared_store_locked(eu_shared_t *sv, object val, eu_msg_t *packed_seq)
{
	if (sv->msg != NULL) {
		eu_msg_free(sv->msg);
		sv->msg = NULL;
	}
	if (IS_ATOM_INT(val)) {
		sv->is_scalar = 1;
		sv->scalar.tag = EU_WIRE_INT;
		sv->scalar.v.i = (intptr_t)val;
	} else if (IS_ATOM_DBL(val)) {
		sv->is_scalar = 1;
		sv->scalar.tag = EU_WIRE_DBL;
		sv->scalar.v.d = DBL_PTR(val)->dbl;
	} else {
		sv->is_scalar = 0;
		sv->msg = packed_seq;
	}
}

object eu_m_shared_create(object x)
{
	eu_msg_t *packed = NULL;
	eu_shared_t *sv;

	if (IS_SEQUENCE(x)) {
		packed = eu_msg_pack(x);
		if (packed == NULL) {
			SpaceMessage();
		}
	}
	sv = (eu_shared_t *)calloc(1, sizeof(eu_shared_t));
	if (sv == NULL) {
		eu_msg_free(packed);
		SpaceMessage();
	}
	eu_os_mutex_init(&sv->lock);
	atomic_init(&sv->refcount, 1);
	eu_shared_store_locked(sv, x, packed);

	eu_os_mutex_lock(&eu_shared_reg_mutex);
	sv->id = eu_next_shared_id++;
	sv->next = eu_shared_list;
	eu_shared_list = sv;
	atomic_fetch_add(&eu_open_shared_count, 1);
	eu_os_mutex_unlock(&eu_shared_reg_mutex);

	return eu_intptr_to_obj(sv->id);
}

object eu_m_shared_get(object x)
{
	intptr_t id;
	eu_shared_t *sv;
	object result;

	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("shared_get: invalid shared handle");
	}
	sv = eu_shared_acquire(id);
	if (sv == NULL) {
		RTFatal("shared_get: invalid or destroyed shared handle");
	}
	eu_os_mutex_lock(&sv->lock);
	if (sv->is_scalar) {
		if (sv->scalar.tag == EU_WIRE_INT) {
			result = (object)sv->scalar.v.i;
		} else {
			eudouble d = sv->scalar.v.d;
			eu_os_mutex_unlock(&sv->lock);
			eu_shared_release(sv);
			return NewDouble(d);
		}
	} else {
		result = eu_msg_unpack(sv->msg);
	}
	eu_os_mutex_unlock(&sv->lock);
	eu_shared_release(sv);
	return result;
}

void eu_m_shared_set(object x)
{
	s1_ptr s;
	intptr_t id;
	object val;
	eu_msg_t *packed = NULL;
	eu_shared_t *sv;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("shared_set: expected {sv, value}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &id)) {
		RTFatal("shared_set: invalid shared handle");
	}
	val = s->base[2];
	if (IS_SEQUENCE(val)) {
		packed = eu_msg_pack(val);
		if (packed == NULL) {
			SpaceMessage();
		}
	}
	sv = eu_shared_acquire(id);
	if (sv == NULL) {
		eu_msg_free(packed);
		RTFatal("shared_set: invalid or destroyed shared handle");
	}
	eu_os_mutex_lock(&sv->lock);
	eu_shared_store_locked(sv, val, packed);
	eu_os_mutex_unlock(&sv->lock);
	eu_shared_release(sv);
}

object eu_m_shared_add(object x)
{
	s1_ptr s;
	intptr_t id;
	object delta_obj;
	int delta_is_int = 0;
	intptr_t delta_i = 0;
	eudouble delta_d = 0.0;
	eu_shared_t *sv;
	int res_is_int = 0;
	intptr_t res_i = 0;
	eudouble res_d = 0.0;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("shared_add: expected {sv, delta}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &id)) {
		RTFatal("shared_add: invalid shared handle");
	}
	delta_obj = s->base[2];
	if (IS_ATOM_INT(delta_obj)) {
		delta_is_int = 1;
		delta_i = (intptr_t)delta_obj;
		delta_d = (eudouble)delta_i;
	} else if (IS_ATOM_DBL(delta_obj)) {
		delta_is_int = 0;
		delta_d = DBL_PTR(delta_obj)->dbl;
	} else {
		RTFatal("shared_add: delta must be an atom");
	}

	sv = eu_shared_acquire(id);
	if (sv == NULL) {
		RTFatal("shared_add: invalid or destroyed shared handle");
	}

	eu_os_mutex_lock(&sv->lock);
	if (!sv->is_scalar) {
		eu_os_mutex_unlock(&sv->lock);
		eu_shared_release(sv);
		RTFatal("shared_add requires a numeric shared value");
	}
	if (sv->scalar.tag == EU_WIRE_INT && delta_is_int) {
#if INTPTR_MAX == INT64_MAX && defined(__SIZEOF_INT128__)
		__int128 sum = (__int128)sv->scalar.v.i + (__int128)delta_i;
		if (sum >= (__int128)MININT && sum <= (__int128)MAXINT) {
			sv->scalar.v.i = (intptr_t)sum;
			res_is_int = 1;
			res_i = (intptr_t)sum;
		} else {
			sv->scalar.tag = EU_WIRE_DBL;
			sv->scalar.v.d = (eudouble)sv->scalar.v.i + (eudouble)delta_i;
			res_is_int = 0;
			res_d = sv->scalar.v.d;
		}
#else
		int64_t sum = (int64_t)sv->scalar.v.i + (int64_t)delta_i;
		if (sum >= (int64_t)MININT && sum <= (int64_t)MAXINT) {
			sv->scalar.v.i = (intptr_t)sum;
			res_is_int = 1;
			res_i = (intptr_t)sum;
		} else {
			sv->scalar.tag = EU_WIRE_DBL;
			sv->scalar.v.d = (eudouble)sv->scalar.v.i + (eudouble)delta_i;
			res_is_int = 0;
			res_d = sv->scalar.v.d;
		}
#endif
	} else {
		eudouble cur = (sv->scalar.tag == EU_WIRE_INT)
			? (eudouble)sv->scalar.v.i
			: sv->scalar.v.d;
		sv->scalar.tag = EU_WIRE_DBL;
		sv->scalar.v.d = cur + delta_d;
		res_is_int = 0;
		res_d = sv->scalar.v.d;
	}
	eu_os_mutex_unlock(&sv->lock);
	eu_shared_release(sv);

	return res_is_int ? (object)res_i : NewDouble(res_d);
}

void eu_m_shared_destroy(object x)
{
	intptr_t id;
	eu_shared_t **pp, *found = NULL;

	if (!eu_obj_to_intptr(x, &id)) {
		return;
	}
	eu_os_mutex_lock(&eu_shared_reg_mutex);
	pp = &eu_shared_list;
	while (*pp != NULL) {
		if ((*pp)->id == id) {
			found = *pp;
			*pp = found->next;
			atomic_fetch_sub(&eu_open_shared_count, 1);
			break;
		}
		pp = &(*pp)->next;
	}
	eu_os_mutex_unlock(&eu_shared_reg_mutex);

	if (found != NULL) {
		eu_shared_release(found);
	}
}

/* =========================================================================
 * 6B. Zero-Copy Read-Only Shared Sequences (shared_freeze / frozen_*)
 *     Immutable flat eu_msg_t arena + rwlock parallel-reader registry.
 * ========================================================================= */

typedef struct eu_frozen {
	intptr_t id;
	eu_msg_t *data;
	_Atomic int refcount;
	struct eu_frozen *next;
} eu_frozen_t;

static eu_os_rwlock_t eu_frozen_reg_rwlock = EU_OS_RWLOCK_INIT;
static eu_frozen_t *eu_frozen_list = NULL;
static intptr_t eu_next_frozen_id = 1;
static _Atomic int eu_open_frozen_count = 0;

static void eu_frozen_release(eu_frozen_t *fz)
{
	if (atomic_fetch_sub(&fz->refcount, 1) == 1) {
		if (fz->data != NULL) {
			eu_msg_free(fz->data);
		}
		free(fz);
	}
}

static eu_frozen_t *eu_frozen_acquire(intptr_t id)
{
	eu_frozen_t *cur;
	eu_os_rwlock_rdlock(&eu_frozen_reg_rwlock);
	cur = eu_frozen_list;
	while (cur != NULL) {
		if (cur->id == id) {
			atomic_fetch_add(&cur->refcount, 1);
			eu_os_rwlock_rdunlock(&eu_frozen_reg_rwlock);
			return cur;
		}
		cur = cur->next;
	}
	eu_os_rwlock_rdunlock(&eu_frozen_reg_rwlock);
	return NULL;
}

object eu_m_shared_freeze(object x)
{
	eu_msg_t *packed = eu_msg_pack(x);
	eu_frozen_t *fz;

	if (packed == NULL) {
		SpaceMessage();
	}
	fz = (eu_frozen_t *)calloc(1, sizeof(eu_frozen_t));
	if (fz == NULL) {
		eu_msg_free(packed);
		SpaceMessage();
	}
	fz->data = packed;
	atomic_init(&fz->refcount, 1);

	eu_os_rwlock_wrlock(&eu_frozen_reg_rwlock);
	fz->id = eu_next_frozen_id++;
	fz->next = eu_frozen_list;
	eu_frozen_list = fz;
	atomic_fetch_add(&eu_open_frozen_count, 1);
	eu_os_rwlock_wrunlock(&eu_frozen_reg_rwlock);

	return eu_intptr_to_obj(fz->id);
}

object eu_m_frozen_len(object x)
{
	intptr_t id;
	eu_frozen_t *fz;
	size_t len = 0;

	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("frozen_len: invalid frozen handle");
	}
	fz = eu_frozen_acquire(id);
	if (fz == NULL) {
		RTFatal("frozen_len: invalid or destroyed frozen handle");
	}
	if (fz->data == NULL || fz->data->count == 0 || fz->data->nodes[0].tag != EU_WIRE_SEQ) {
		eu_frozen_release(fz);
		RTFatal("frozen_len: frozen value is not a sequence");
	}
	len = fz->data->nodes[0].v.seq.len;
	eu_frozen_release(fz);
	return eu_intptr_to_obj((intptr_t)len);
}

object eu_m_frozen_at(object x)
{
	s1_ptr s;
	intptr_t id;
	object idx_obj;
	eu_frozen_t *fz;
	size_t slot = 0;
	object result;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("frozen_at: expected {fz, index_or_path}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &id)) {
		RTFatal("frozen_at: invalid frozen handle");
	}
	idx_obj = s->base[2];
	fz = eu_frozen_acquire(id);
	if (fz == NULL) {
		RTFatal("frozen_at: invalid or destroyed frozen handle");
	}

	if (IS_ATOM(idx_obj)) {
		intptr_t idx = 0;
		const eu_wire_node_t *node = &fz->data->nodes[0];
		if (!eu_obj_to_intptr(idx_obj, &idx) || node->tag != EU_WIRE_SEQ ||
		    idx < 1 || (size_t)idx > node->v.seq.len) {
			eu_frozen_release(fz);
			RTFatal("frozen_at: subscript out of bounds");
		}
		slot = node->v.seq.first_child + (size_t)(idx - 1);
	} else {
		s1_ptr path = SEQ_PTR(idx_obj);
		intptr_t p;
		for (p = 1; p <= path->length; p++) {
			intptr_t idx = 0;
			const eu_wire_node_t *node = &fz->data->nodes[slot];
			if (!eu_obj_to_intptr(path->base[p], &idx) || node->tag != EU_WIRE_SEQ ||
			    idx < 1 || (size_t)idx > node->v.seq.len) {
				eu_frozen_release(fz);
				RTFatal("frozen_at: path subscript out of bounds");
			}
			slot = node->v.seq.first_child + (size_t)(idx - 1);
		}
	}

	result = eu_msg_unpack_node(fz->data, slot);
	eu_frozen_release(fz);
	return result;
}

object eu_m_frozen_slice(object x)
{
	s1_ptr s;
	intptr_t id, start_idx = 0, end_idx = 0;
	eu_frozen_t *fz;
	const eu_wire_node_t *root;
	size_t slice_len, k, first;
	s1_ptr out;

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 3) {
		RTFatal("frozen_slice: expected {fz, start, stop}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &id) ||
	    !eu_obj_to_intptr(s->base[2], &start_idx) ||
	    !eu_obj_to_intptr(s->base[3], &end_idx)) {
		RTFatal("frozen_slice: invalid arguments");
	}
	fz = eu_frozen_acquire(id);
	if (fz == NULL) {
		RTFatal("frozen_slice: invalid or destroyed frozen handle");
	}
	root = &fz->data->nodes[0];
	if (root->tag != EU_WIRE_SEQ) {
		eu_frozen_release(fz);
		RTFatal("frozen_slice: frozen value is not a sequence");
	}
	if (start_idx < 1 || end_idx > (intptr_t)root->v.seq.len || end_idx < start_idx - 1) {
		eu_frozen_release(fz);
		RTFatal("frozen_slice: slice bounds out of range");
	}
	slice_len = (size_t)(end_idx - start_idx + 1);
	first = root->v.seq.first_child + (size_t)(start_idx - 1);
	out = NewS1((intptr_t)slice_len);
	for (k = 0; k < slice_len; k++) {
		out->base[k + 1] = eu_msg_unpack_node(fz->data, first + k);
	}
	eu_frozen_release(fz);
	return MAKE_SEQ(out);
}

object eu_m_frozen_get(object x)
{
	intptr_t id;
	eu_frozen_t *fz;
	object result;

	if (!eu_obj_to_intptr(x, &id)) {
		RTFatal("frozen_get: invalid frozen handle");
	}
	fz = eu_frozen_acquire(id);
	if (fz == NULL) {
		RTFatal("frozen_get: invalid or destroyed frozen handle");
	}
	result = eu_msg_unpack(fz->data);
	eu_frozen_release(fz);
	return result;
}

void eu_m_frozen_destroy(object x)
{
	intptr_t id;
	eu_frozen_t **pp, *found = NULL;

	if (!eu_obj_to_intptr(x, &id)) {
		return;
	}
	eu_os_rwlock_wrlock(&eu_frozen_reg_rwlock);
	pp = &eu_frozen_list;
	while (*pp != NULL) {
		if ((*pp)->id == id) {
			found = *pp;
			*pp = found->next;
			atomic_fetch_sub(&eu_open_frozen_count, 1);
			break;
		}
		pp = &(*pp)->next;
	}
	eu_os_rwlock_wrunlock(&eu_frozen_reg_rwlock);

	if (found != NULL) {
		eu_frozen_release(found);
	}
}

/* =========================================================================
 * 7. Thread Registry, Error Capture, Exit Guard, and Worker Lifecycle
 * ========================================================================= */

typedef struct eu_thread_entry {
	intptr_t tid;
	eu_os_thread_t os_thread;
	int rid;
	int is_func;
	char routine_name[128];

	_Atomic int status; /* EU_THREAD_* */
	int joining;
	time_t start_wall;

	eu_msg_t *args_msg;
	eu_msg_t *result_msg;
	char error_msg[512];

#ifdef ERUNTIME
	eu_msg_t **tls_globals;
	size_t tls_globals_count;
#else
	eu_interp_snapshot_t *interp_snap;
#endif

	eu_mailbox_t mailbox;
	struct eu_thread_entry *next;
} eu_thread_entry_t;

static eu_os_mutex_t eu_threads_mutex = EU_OS_MUTEX_INIT;
static eu_os_mutex_t eu_crash_mutex = EU_OS_MUTEX_INIT;
static eu_thread_entry_t *eu_thread_list = NULL;
static intptr_t eu_next_tid = 1;
static _Atomic int eu_crash_policy = EU_THREAD_CRASH_ISOLATE;

/* Main thread (tid = 0) static mailbox & entry */
static eu_thread_entry_t eu_main_entry;
static _Atomic int eu_main_inited = 0;

#if defined(__MINGW32__) && (defined(__x86_64__) || defined(__i386__))
/*
 * MinGW-w64 CRT initializes the main thread's x87 FPU control word to 64-bit
 * extended precision (FCW = 0x037F) for 80-bit `long double` (`eudouble`),
 * whereas Win32 `_beginthreadex()` starts worker threads in MSVC's 53-bit
 * default (0x027F). Capture the main thread's exact FCW once and restore it
 * at worker startup so floating-point results match bit-for-bit (without
 * modifying foreign C threads).
 */
static uint16_t eu_main_x87_fcw = 0x037F;
#endif

/* Foreign C-thread auto-attach baseline snapshot & OS TLS destructor key */
typedef struct eu_foreign_snap_box {
	_Atomic int refcount;
#ifdef ERUNTIME
	eu_msg_t **tls_globals;
	size_t tls_globals_count;
#else
	eu_interp_snapshot_t *interp_snap;
#endif
} eu_foreign_snap_box_t;

static eu_os_mutex_t eu_foreign_snap_mutex = EU_OS_MUTEX_INIT;
static eu_foreign_snap_box_t *eu_foreign_snap_box = NULL;
static eu_os_tls_key_t eu_foreign_tls_key;
static int eu_foreign_tls_key_ready = 0;

/* Per-thread TLS identity & error-capture live in eu_rt_tls_t (be_tls.h) */

/* Translator (ERUNTIME) TLS global hooks */
static eu_tls_init_lit_fn eu_g_tls_init_lit = NULL;
static eu_tls_pack_fn     eu_g_tls_pack = NULL;
static eu_tls_unpack_fn   eu_g_tls_unpack = NULL;
static eu_tls_cleanup_fn  eu_g_tls_cleanup = NULL;
static const void        *eu_g_user_globals_init = NULL;
static size_t             eu_g_user_globals_size = 0;

void eu_thread_register_user_globals(const void *init_template, size_t size_bytes)
{
	eu_g_user_globals_init = init_template;
	eu_g_user_globals_size = size_bytes;
}

#if defined(_WIN32) && defined(ERUNTIME)
static int eu_thread_alloc_user_globals(eu_rt_tls_t *tls)
{
	if (eu_g_user_globals_size == 0 || eu_g_user_globals_init == NULL) {
		return 1;
	}
	if (tls->pub.f_user_globals != NULL) {
		return 1;
	}
	{
		void *ug = malloc(eu_g_user_globals_size);
		if (ug == NULL) {
			return 0;
		}
		memcpy(ug, eu_g_user_globals_init, eu_g_user_globals_size);
		tls->pub.f_user_globals = ug;
	}
	return 1;
}

static void eu_thread_free_user_globals(eu_rt_tls_t *tls)
{
	if (tls != NULL && tls != &eu_main_rt_tls && tls->pub.f_user_globals != NULL) {
		free(tls->pub.f_user_globals);
		tls->pub.f_user_globals = NULL;
	}
}
#endif

static void eu_foreign_snap_box_release(eu_foreign_snap_box_t *box)
{
	if (box == NULL) {
		return;
	}
	if (atomic_fetch_sub(&box->refcount, 1) == 1) {
#ifdef ERUNTIME
		if (box->tls_globals != NULL) {
			size_t i;
			for (i = 0; i < box->tls_globals_count; i++) {
				eu_msg_free(box->tls_globals[i]);
			}
			free(box->tls_globals);
		}
#else
		if (box->interp_snap != NULL) {
			eu_interp_free_snapshot(box->interp_snap);
		}
#endif
		free(box);
	}
}

static void eu_foreign_tls_destructor(void *raw)
{
	eu_thread_entry_t *entry = (eu_thread_entry_t *)raw;
	eu_rt_tls_t *tls;
	if (entry == NULL) {
		return;
	}
	tls = eu_rt_tls_get_raw();
	if (tls != NULL) {
		tls->f_err_jmp = NULL;
	}
#ifdef ERUNTIME
	if (eu_g_tls_cleanup != NULL) {
		eu_g_tls_cleanup();
	}
#ifdef _WIN32
	eu_thread_free_user_globals(tls);
#endif
#else
	eu_interp_cleanup_worker();
#endif
	eu_task_thread_cleanup();
	eu_alloc_thread_cleanup();
	eu_mailbox_destroy(&entry->mailbox);
	free(entry);

	eu_rt_tls_detach_and_free();
}

void eu_thread_register_tls_hooks(
	eu_tls_init_lit_fn init_lit,
	eu_tls_pack_fn     pack_fn,
	eu_tls_unpack_fn   unpack_fn,
	eu_tls_cleanup_fn  cleanup_fn
)
{
	eu_g_tls_init_lit = init_lit;
	eu_g_tls_pack = pack_fn;
	eu_g_tls_unpack = unpack_fn;
	eu_g_tls_cleanup = cleanup_fn;
}

void eu_thread_runtime_init(void)
{
	eu_rt_tls_t *tls;
	eu_rt_tls_init_main();
	tls = eu_rt_tls_get_raw();

	eu_os_mutex_lock(&eu_threads_mutex);
	if (!atomic_load(&eu_main_inited)) {
		memset(&eu_main_entry, 0, sizeof(eu_main_entry));
		eu_main_entry.tid = 0;
		strncpy(eu_main_entry.routine_name, "<main>", sizeof(eu_main_entry.routine_name) - 1);
		atomic_init(&eu_main_entry.status, EU_THREAD_RUNNING);
		eu_main_entry.start_wall = time(NULL);
		eu_mailbox_init(&eu_main_entry.mailbox);
		if (!eu_foreign_tls_key_ready) {
			if (eu_os_tls_key_create(&eu_foreign_tls_key, eu_foreign_tls_destructor) == 0) {
				eu_foreign_tls_key_ready = 1;
			}
		}
#if defined(__MINGW32__) && (defined(__x86_64__) || defined(__i386__))
		if (tls == NULL || !(tls->f_thread_flags & EU_TF_WORKER)) {
			uint16_t fcw = 0x037F;
			__asm__ __volatile__ ("fnstcw %0" : "=m" (fcw));
			eu_main_x87_fcw = fcw;
		}
#endif
		atomic_store(&eu_main_inited, 1);
	}
	eu_os_mutex_unlock(&eu_threads_mutex);

	if (tls != NULL && !(tls->f_thread_flags & EU_TF_WORKER)) {
		tls->f_thread_flags |= EU_TF_ATTACHED;
		tls->f_tid = 0;
		tls->f_thread_entry = &eu_main_entry;
	}
}

static eu_thread_entry_t *eu_current_entry(void)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	if (tls == NULL || (tls->f_thread_entry == NULL && !(tls->f_thread_flags & EU_TF_WORKER))) {
		eu_thread_runtime_init();
		tls = eu_rt_tls_get_raw();
	}
	return tls != NULL ? (eu_thread_entry_t *)tls->f_thread_entry : NULL;
}

int eu_thread_is_attached(void)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	if (tls == NULL) {
		return 0;
	}
	if (tls->f_thread_flags & EU_TF_ATTACHED) {
		return 1;
	}
	/* Main thread may enter callbacks before calling any std/thread.e function */
	if (!(tls->f_thread_flags & EU_TF_WORKER) && atomic_load(&eu_main_inited) == 0) {
		return 1;
	}
	return 0;
}

int eu_thread_is_worker_thread(void)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	return (tls != NULL && (tls->f_thread_flags & EU_TF_WORKER)) ? 1 : 0;
}

int eu_thread_is_foreign_thread(void)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	return (tls != NULL && (tls->f_thread_flags & EU_TF_FOREIGN)) ? 1 : 0;
}

intptr_t eu_thread_self_id(void)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	return tls != NULL ? tls->f_tid : 0;
}

void eu_thread_snapshot_for_foreign(void)
{
	eu_foreign_snap_box_t *box;
	eu_foreign_snap_box_t *old_box;

	eu_thread_runtime_init();

	box = (eu_foreign_snap_box_t *)calloc(1, sizeof(eu_foreign_snap_box_t));
	if (box == NULL) {
		return;
	}
	atomic_init(&box->refcount, 1);

#ifdef ERUNTIME
	if (eu_g_tls_pack != NULL) {
		eu_g_tls_pack(&box->tls_globals, &box->tls_globals_count);
	}
#else
	box->interp_snap = eu_interp_capture_foreign_snapshot();
#endif

	eu_os_mutex_lock(&eu_foreign_snap_mutex);
	old_box = eu_foreign_snap_box;
	eu_foreign_snap_box = box;
	eu_os_mutex_unlock(&eu_foreign_snap_mutex);

	if (old_box != NULL) {
		eu_foreign_snap_box_release(old_box);
	}
}

int eu_thread_attach_foreign(void)
{
	eu_foreign_snap_box_t *box = NULL;
	eu_thread_entry_t *entry;
	eu_rt_tls_t *tls;

	tls = eu_rt_tls_alloc_and_attach();
	if (tls == NULL) {
		return 0;
	}
	if (tls->f_thread_flags & EU_TF_ATTACHED) {
		return 1;
	}

	entry = (eu_thread_entry_t *)calloc(1, sizeof(eu_thread_entry_t));
	if (entry == NULL) {
		eu_rt_tls_detach_and_free();
		return 0;
	}
	eu_os_mutex_lock(&eu_threads_mutex);
	entry->tid = eu_next_tid++;
	eu_os_mutex_unlock(&eu_threads_mutex);
	strncpy(entry->routine_name, "<foreign-c-thread>", sizeof(entry->routine_name) - 1);
	atomic_init(&entry->status, EU_THREAD_RUNNING);
	entry->start_wall = time(NULL);
	eu_mailbox_init(&entry->mailbox);

	tls->f_thread_flags = EU_TF_ATTACHED | EU_TF_WORKER | EU_TF_FOREIGN;
	tls->f_tid = entry->tid;
	tls->f_thread_entry = entry;
	tls->f_err_buf[0] = '\0';

	eu_alloc_thread_init();

	eu_os_mutex_lock(&eu_foreign_snap_mutex);
	box = eu_foreign_snap_box;
	if (box != NULL) {
		atomic_fetch_add(&box->refcount, 1);
	}
	eu_os_mutex_unlock(&eu_foreign_snap_mutex);

#ifdef ERUNTIME
#ifdef _WIN32
	if (!eu_thread_alloc_user_globals(tls)) {
		if (box != NULL) {
			eu_foreign_snap_box_release(box);
		}
		eu_alloc_thread_cleanup();
		eu_mailbox_destroy(&entry->mailbox);
		free(entry);
		eu_rt_tls_detach_and_free();
		return 0;
	}
#endif
	if (eu_g_tls_init_lit != NULL) {
		eu_g_tls_init_lit();
	}
	if (box != NULL && eu_g_tls_unpack != NULL && box->tls_globals != NULL) {
		eu_g_tls_unpack(box->tls_globals, box->tls_globals_count);
	}
	InitTask();
#else
	eu_interp_attach_foreign(box != NULL ? box->interp_snap : NULL);
#endif

	if (box != NULL) {
		eu_foreign_snap_box_release(box);
	}

	if (eu_foreign_tls_key_ready) {
		eu_os_tls_set(eu_foreign_tls_key, entry);
	}
	return 1;
}

jmp_buf *eu_thread_enter_foreign_cb(jmp_buf *jb)
{
	eu_rt_tls_t *tls = eu_rt_tls_get();
	jmp_buf *prev = tls->f_err_jmp;
	tls->f_err_buf[0] = '\0';
	tls->f_err_jmp = jb;
	return prev;
}

void eu_thread_leave_foreign_cb(jmp_buf *prev_jb)
{
	eu_rt_tls_get()->f_err_jmp = prev_jb;
}

const char *eu_thread_last_err_buf(void)
{
	return eu_rt_tls_get()->f_err_buf;
}

void eu_thread_crash_lock(void)
{
	eu_os_mutex_lock(&eu_crash_mutex);
}

void eu_thread_crash_unlock(void)
{
	eu_os_mutex_unlock(&eu_crash_mutex);
}

int eu_thread_try_catch_error(const char *msg, const char *location)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	if (tls != NULL && (tls->f_thread_flags & EU_TF_WORKER) && tls->f_err_jmp != NULL &&
	    atomic_load(&eu_crash_policy) == EU_THREAD_CRASH_ISOLATE) {
		const char *m = (msg != NULL && msg[0] != '\0') ? msg : "runtime error in worker thread";
		if (location != NULL && location[0] != '\0') {
			snprintf(tls->f_err_buf, sizeof(tls->f_err_buf), "%s: %s", location, m);
		} else {
			snprintf(tls->f_err_buf, sizeof(tls->f_err_buf), "%s", m);
		}
		tls->f_err_buf[sizeof(tls->f_err_buf) - 1] = '\0';
		longjmp(*tls->f_err_jmp, 1);
	}
	return 0;
}

void eu_thread_check_pending_on_exit(int status)
{
	eu_rt_tls_t *tls = eu_rt_tls_get_raw();
	/* If a worker thread calls abort()/Cleanup(), isolate it under ISOLATE policy */
	if (tls != NULL && (tls->f_thread_flags & EU_TF_WORKER)) {
		if (tls->f_err_jmp != NULL &&
		    atomic_load(&eu_crash_policy) == EU_THREAD_CRASH_ISOLATE) {
			snprintf(tls->f_err_buf, sizeof(tls->f_err_buf),
			         "worker thread called abort(%d)", status);
			longjmp(*tls->f_err_jmp, 1);
		}
		return;
	}

	if (status != 0) {
		return;
	}

	/* Main thread normal exit: check if any worker threads are still THREAD_RUNNING */
	{
		int pending = 0;
		eu_thread_entry_t *cur;
		time_t now = time(NULL);

		eu_os_mutex_lock(&eu_threads_mutex);
		for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
			if (atomic_load(&cur->status) == EU_THREAD_RUNNING) {
				pending++;
			}
		}
		if (pending > 0) {
			const char *err_path = (TempErrName != NULL && TempErrName[0] != '\0')
				? TempErrName : "ex.err";
			FILE *fp;

			fprintf(stderr,
				"\n[threaded_euphoria WARNING] Main thread exited while %d worker thread(s) were still RUNNING!\n",
				pending);
			for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
				if (atomic_load(&cur->status) == EU_THREAD_RUNNING) {
					double elapsed = difftime(now, cur->start_wall);
					fprintf(stderr, "  - tid=%lld routine=%s status=THREAD_RUNNING elapsed=%.1fs\n",
					        (long long)cur->tid, cur->routine_name, elapsed);
				}
			}
			fprintf(stderr, "--> See %s for diagnostics. Use thread_join() or thread_join_all() before exiting.\n",
			        err_path);

			fp = fopen(err_path, "w");
			if (fp != NULL) {
				fprintf(fp, "Fatal thread lifecycle error:\n");
				fprintf(fp, "Main thread exited while %d worker thread(s) were still active (THREAD_RUNNING).\n\n",
				        pending);
				fprintf(fp, "Active worker threads at exit:\n");
				for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
					if (atomic_load(&cur->status) == EU_THREAD_RUNNING) {
						double elapsed = difftime(now, cur->start_wall);
						fprintf(fp, "  tid=%lld  routine=%s  status=THREAD_RUNNING  elapsed=%.1fs\n",
						        (long long)cur->tid, cur->routine_name, elapsed);
					}
				}
				fprintf(fp, "\nOpen synchronization resources:\n");
				fprintf(fp, "  channels: %d\n", atomic_load(&eu_open_chan_count));
				fprintf(fp, "  mutexes:  %d\n", atomic_load(&eu_open_mtx_count));
				fprintf(fp, "  conds:    %d\n", atomic_load(&eu_open_cond_count));
				fprintf(fp, "  shared:   %d\n", atomic_load(&eu_open_shared_count));
				fprintf(fp, "  frozen:   %d\n", atomic_load(&eu_open_frozen_count));
				fprintf(fp, "\nHint: Call thread_join(tid) or thread_join_all() before main ends.\n");
				fclose(fp);
			}
			eu_os_mutex_unlock(&eu_threads_mutex);
			fflush(NULL);
			_exit(1);
		}
		eu_os_mutex_unlock(&eu_threads_mutex);
	}
}

/* =========================================================================
 * 8. Translated (ERUNTIME) Routine Invocation Helper
 * ========================================================================= */
#ifdef ERUNTIME
static object eu_call_translated_routine(int rid, object args_seq, int is_func)
{
	s1_ptr args_ptr = SEQ_PTR(args_seq);
	object_ptr b = args_ptr->base;
	int n = (int)args_ptr->length;
	int i;
	void (*void_fn)() = (void (*)())rt00[rid].addr;
	object (*obj_fn)() = (object (*)())rt00[rid].addr;

	/* Translated routines DeRef their parameter variables before returning */
	for (i = 1; i <= n; i++) {
		Ref(b[i]);
	}

	if (!is_func) {
		switch (n) {
			case 0:  (*void_fn)(); break;
			case 1:  (*void_fn)(b[1]); break;
			case 2:  (*void_fn)(b[1], b[2]); break;
			case 3:  (*void_fn)(b[1], b[2], b[3]); break;
			case 4:  (*void_fn)(b[1], b[2], b[3], b[4]); break;
			case 5:  (*void_fn)(b[1], b[2], b[3], b[4], b[5]); break;
			case 6:  (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6]); break;
			case 7:  (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7]); break;
			case 8:  (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8]); break;
			case 9:  (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9]); break;
			case 10: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10]); break;
			case 11: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11]); break;
			case 12: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12]); break;
			case 13: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13]); break;
			case 14: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14]); break;
			case 15: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]); break;
			case 16: (*void_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15], b[16]); break;
			default: RTFatal("thread_create: translated worker supports at most 16 arguments");
		}
		return 0;
	} else {
		switch (n) {
			case 0:  return (*obj_fn)();
			case 1:  return (*obj_fn)(b[1]);
			case 2:  return (*obj_fn)(b[1], b[2]);
			case 3:  return (*obj_fn)(b[1], b[2], b[3]);
			case 4:  return (*obj_fn)(b[1], b[2], b[3], b[4]);
			case 5:  return (*obj_fn)(b[1], b[2], b[3], b[4], b[5]);
			case 6:  return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6]);
			case 7:  return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7]);
			case 8:  return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8]);
			case 9:  return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9]);
			case 10: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10]);
			case 11: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11]);
			case 12: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12]);
			case 13: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13]);
			case 14: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14]);
			case 15: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
			case 16: return (*obj_fn)(b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15], b[16]);
			default: RTFatal("thread_create: translated worker supports at most 16 arguments");
		}
		return 0;
	}
}
#endif

/* =========================================================================
 * 9. Worker OS Thread Trampoline
 * ========================================================================= */

static void eu_worker_trampoline(void *arg)
{
	eu_thread_entry_t *entry = (eu_thread_entry_t *)arg;
	eu_rt_tls_t *tls;
	jmp_buf err_jmp;
	object args_seq = NOVALUE;
	object ret_val = 0;

#if defined(__MINGW32__) && (defined(__x86_64__) || defined(__i386__))
	{
		uint16_t fcw = eu_main_x87_fcw;
		__asm__ __volatile__ ("fldcw %0" : : "m" (fcw));
	}
#endif

	tls = eu_rt_tls_alloc_and_attach();
	if (tls == NULL) {
		strncpy(entry->error_msg, "out of memory allocating thread TLS", sizeof(entry->error_msg) - 1);
		entry->error_msg[sizeof(entry->error_msg) - 1] = '\0';
		eu_mailbox_close_and_drain(&entry->mailbox);
		atomic_store(&entry->status, EU_THREAD_ERROR);
		return;
	}

	tls->f_thread_flags = EU_TF_ATTACHED | EU_TF_WORKER;
	tls->f_tid = entry->tid;
	tls->f_thread_entry = entry;
	tls->f_err_buf[0] = '\0';
	tls->f_err_jmp = &err_jmp;

	eu_alloc_thread_init();

	if (setjmp(err_jmp) == 0) {
		args_seq = eu_msg_unpack(entry->args_msg);
		eu_msg_free(entry->args_msg);
		entry->args_msg = NULL;

#ifdef ERUNTIME
#ifdef _WIN32
		if (!eu_thread_alloc_user_globals(tls)) {
			RTFatal("thread_create: out of memory allocating worker globals");
		}
#endif
		if (eu_g_tls_init_lit != NULL) {
			eu_g_tls_init_lit();
		}
		if (eu_g_tls_unpack != NULL && entry->tls_globals != NULL) {
			eu_g_tls_unpack(entry->tls_globals, entry->tls_globals_count);
			{
				size_t i;
				for (i = 0; i < entry->tls_globals_count; i++) {
					eu_msg_free(entry->tls_globals[i]);
				}
				free(entry->tls_globals);
				entry->tls_globals = NULL;
				entry->tls_globals_count = 0;
			}
		}
		InitTask();
		ret_val = eu_call_translated_routine(entry->rid, args_seq, entry->is_func);
#else
		ret_val = eu_interp_run_worker(entry->interp_snap, args_seq, entry->is_func);
		eu_interp_free_snapshot(entry->interp_snap);
		entry->interp_snap = NULL;
#endif
		if (entry->is_func) {
			entry->result_msg = eu_msg_pack(ret_val);
			DeRef(ret_val);
		} else {
			entry->result_msg = NULL;
		}
		if (args_seq != NOVALUE) {
			DeRef(args_seq);
			args_seq = NOVALUE;
		}
		eu_mailbox_close_and_drain(&entry->mailbox);
		atomic_store(&entry->status, EU_THREAD_FINISHED);
	} else {
		/* Caught fatal error via longjmp (THREAD_CRASH_ISOLATE) */
		strncpy(entry->error_msg, tls->f_err_buf, sizeof(entry->error_msg) - 1);
		entry->error_msg[sizeof(entry->error_msg) - 1] = '\0';
		eu_mailbox_close_and_drain(&entry->mailbox);
		atomic_store(&entry->status, EU_THREAD_ERROR);
	}

	tls->f_err_jmp = NULL;

	/* Free any remaining packed startup payloads on error path */
	if (entry->args_msg != NULL) {
		eu_msg_free(entry->args_msg);
		entry->args_msg = NULL;
	}
#ifdef ERUNTIME
	if (entry->tls_globals != NULL) {
		size_t i;
		for (i = 0; i < entry->tls_globals_count; i++) {
			eu_msg_free(entry->tls_globals[i]);
		}
		free(entry->tls_globals);
		entry->tls_globals = NULL;
		entry->tls_globals_count = 0;
	}
	if (eu_g_tls_cleanup != NULL) {
		eu_g_tls_cleanup();
	}
#ifdef _WIN32
	eu_thread_free_user_globals(tls);
#endif
#else
	if (entry->interp_snap != NULL) {
		eu_interp_free_snapshot(entry->interp_snap);
		entry->interp_snap = NULL;
	}
	eu_interp_cleanup_worker();
#endif
	eu_task_thread_cleanup();
	eu_alloc_thread_cleanup();
	eu_rt_tls_detach_and_free();
}

static void eu_free_thread_entry(eu_thread_entry_t *entry)
{
	if (entry == NULL) {
		return;
	}
	if (entry->args_msg != NULL) {
		eu_msg_free(entry->args_msg);
	}
	if (entry->result_msg != NULL) {
		eu_msg_free(entry->result_msg);
	}
#ifdef ERUNTIME
	if (entry->tls_globals != NULL) {
		size_t i;
		for (i = 0; i < entry->tls_globals_count; i++) {
			eu_msg_free(entry->tls_globals[i]);
		}
		free(entry->tls_globals);
	}
#else
	if (entry->interp_snap != NULL) {
		eu_interp_free_snapshot(entry->interp_snap);
	}
#endif
	eu_mailbox_destroy(&entry->mailbox);
	free(entry);
}

/* =========================================================================
 * 10. Thread Lifecycle & Mailbox Machine Opcodes
 * ========================================================================= */

object eu_m_thread_create(object x)
{
	s1_ptr s;
	intptr_t rid_val = -1;
	intptr_t auto_start = 0;
	object args_obj;
	int is_func = 0;
	int expected_args = 0;
	const char *rname = "<routine>";
	eu_thread_entry_t *entry;

	eu_thread_runtime_init();

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 3) {
		RTFatal("thread_create: expected {rid, args, auto_start}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &rid_val)) {
		RTFatal("thread_create: routine_id must be an integer");
	}
	args_obj = s->base[2];
	if (!IS_SEQUENCE(args_obj)) {
		RTFatal("thread_create: args must be a sequence");
	}
	if (!eu_obj_to_intptr(s->base[3], &auto_start)) {
		RTFatal("thread_create: auto_start must be an integer");
	}

	entry = (eu_thread_entry_t *)calloc(1, sizeof(eu_thread_entry_t));
	if (entry == NULL) {
		SpaceMessage();
	}

#ifdef ERUNTIME
	{
		int count = 0;
		if (rt00 == NULL || rid_val < 0) {
			free(entry);
			RTFatal("thread_create: invalid routine_id (%d)", (int)rid_val);
		}
		while (rt00[count].addr != NULL) {
			count++;
		}
		if (rid_val >= count) {
			free(entry);
			RTFatal("thread_create: invalid routine_id (%d)", (int)rid_val);
		}
		if (rt00[rid_val].kind == EU_RTN_KIND_TYPE) {
			free(entry);
			RTFatal("thread_create: routine must be a procedure or function, not a type");
		}
		expected_args = rt00[rid_val].num_args;
		if (SEQ_PTR(args_obj)->length != expected_args) {
			free(entry);
			RTFatal("thread_create: routine '%s' expects %d argument(s), got %d",
			        rt00[rid_val].name, expected_args, (int)SEQ_PTR(args_obj)->length);
		}
		is_func = (rt00[rid_val].kind == EU_RTN_KIND_FUNC) ? 1 : 0;
		rname = rt00[rid_val].name ? rt00[rid_val].name : "<routine>";
		if (eu_g_tls_pack != NULL) {
			eu_g_tls_pack(&entry->tls_globals, &entry->tls_globals_count);
		}
	}
#else
	entry->interp_snap = eu_interp_capture_snapshot((int)rid_val, &is_func, &expected_args, &rname);
	if (entry->interp_snap == NULL) {
		free(entry);
		RTFatal("thread_create: invalid routine_id (%d)", (int)rid_val);
	}
	if (SEQ_PTR(args_obj)->length != expected_args) {
		eu_interp_free_snapshot(entry->interp_snap);
		free(entry);
		RTFatal("thread_create: routine '%s' expects %d argument(s), got %d",
		        rname, expected_args, (int)SEQ_PTR(args_obj)->length);
	}
#endif

	entry->args_msg = eu_msg_pack(args_obj);
	if (entry->args_msg == NULL) {
		eu_free_thread_entry(entry);
		SpaceMessage();
	}

	entry->rid = (int)rid_val;
	entry->is_func = is_func;
	strncpy(entry->routine_name, rname, sizeof(entry->routine_name) - 1);
	entry->routine_name[sizeof(entry->routine_name) - 1] = '\0';
	atomic_init(&entry->status, EU_THREAD_SUSPENDED);
	entry->joining = 0;
	entry->start_wall = time(NULL);
	eu_mailbox_init(&entry->mailbox);

	eu_os_mutex_lock(&eu_threads_mutex);
	entry->tid = eu_next_tid++;
	entry->next = eu_thread_list;
	eu_thread_list = entry;
	if (auto_start) {
		atomic_store(&entry->status, EU_THREAD_RUNNING);
		entry->start_wall = time(NULL);
		if (eu_os_thread_create(&entry->os_thread, eu_worker_trampoline, entry) != 0) {
			eu_thread_list = entry->next;
			eu_os_mutex_unlock(&eu_threads_mutex);
			eu_free_thread_entry(entry);
			RTFatal("thread_create: failed to create OS thread");
		}
	}
	eu_os_mutex_unlock(&eu_threads_mutex);

	return eu_intptr_to_obj(entry->tid);
}

object eu_m_thread_start(object x)
{
	intptr_t tid;
	eu_thread_entry_t *cur;

	if (!eu_obj_to_intptr(x, &tid) || tid <= 0) {
		return 0;
	}

	eu_os_mutex_lock(&eu_threads_mutex);
	for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
		if (cur->tid == tid) {
			if (atomic_load(&cur->status) != EU_THREAD_SUSPENDED) {
				eu_os_mutex_unlock(&eu_threads_mutex);
				return 0;
			}
			atomic_store(&cur->status, EU_THREAD_RUNNING);
			cur->start_wall = time(NULL);
			if (eu_os_thread_create(&cur->os_thread, eu_worker_trampoline, cur) != 0) {
				atomic_store(&cur->status, EU_THREAD_SUSPENDED);
				eu_os_mutex_unlock(&eu_threads_mutex);
				return 0;
			}
			eu_os_mutex_unlock(&eu_threads_mutex);
			return 1;
		}
	}
	eu_os_mutex_unlock(&eu_threads_mutex);
	return 0;
}

object eu_m_thread_join(object x)
{
	intptr_t tid;
	eu_thread_entry_t *cur = NULL;
	eu_thread_entry_t **pp;
	eu_os_thread_t os_th;
	int st;
	object result_pair;

	if (!eu_obj_to_intptr(x, &tid)) {
		return eu_make_pair(EU_JOIN_ERROR, NewString("thread_join: invalid thread id"));
	}
	if (tid == 0 || tid == eu_thread_self_id()) {
		return eu_make_pair(EU_JOIN_ERROR, NewString("thread_join: cannot join main or current thread"));
	}

	eu_os_mutex_lock(&eu_threads_mutex);
	for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
		if (cur->tid == tid) {
			break;
		}
	}
	if (cur == NULL || cur->joining) {
		eu_os_mutex_unlock(&eu_threads_mutex);
		return eu_make_pair(EU_JOIN_ERROR, NewString("thread_join: thread not found or already joining"));
	}
	if (atomic_load(&cur->status) == EU_THREAD_SUSPENDED) {
		eu_os_mutex_unlock(&eu_threads_mutex);
		return eu_make_pair(EU_JOIN_ERROR, NewString("thread_join: thread is suspended; call thread_start() first"));
	}
	cur->joining = 1;
	os_th = cur->os_thread;
	eu_os_mutex_unlock(&eu_threads_mutex);

	eu_os_thread_join(os_th);

	/* Unlink from active registry now that OS thread has terminated */
	eu_os_mutex_lock(&eu_threads_mutex);
	pp = &eu_thread_list;
	while (*pp != NULL) {
		if (*pp == cur) {
			*pp = cur->next;
			break;
		}
		pp = &(*pp)->next;
	}
	eu_os_mutex_unlock(&eu_threads_mutex);

	st = atomic_load(&cur->status);
	if (st == EU_THREAD_ERROR) {
		result_pair = eu_make_pair(EU_JOIN_ERROR, NewString(cur->error_msg));
	} else {
		object val = 0;
		if (cur->result_msg != NULL) {
			val = eu_msg_unpack(cur->result_msg);
		}
		result_pair = eu_make_pair(EU_JOIN_OK, val);
	}
	eu_free_thread_entry(cur);
	return result_pair;
}

void eu_m_thread_join_all(void)
{
	while (1) {
		eu_thread_entry_t *target = NULL;
		eu_thread_entry_t *cur;
		eu_thread_entry_t **pp;
		eu_os_thread_t os_th;

		eu_os_mutex_lock(&eu_threads_mutex);
		for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
			int st = atomic_load(&cur->status);
			if (cur->tid != 0 && cur->tid != eu_thread_self_id() && !cur->joining &&
			    (st == EU_THREAD_RUNNING || st == EU_THREAD_FINISHED || st == EU_THREAD_ERROR)) {
				target = cur;
				target->joining = 1;
				os_th = target->os_thread;
				break;
			}
		}
		eu_os_mutex_unlock(&eu_threads_mutex);

		if (target == NULL) {
			break;
		}

		eu_os_thread_join(os_th);

		eu_os_mutex_lock(&eu_threads_mutex);
		pp = &eu_thread_list;
		while (*pp != NULL) {
			if (*pp == target) {
				*pp = target->next;
				break;
			}
			pp = &(*pp)->next;
		}
		eu_os_mutex_unlock(&eu_threads_mutex);

		eu_free_thread_entry(target);
	}
}

object eu_m_thread_self(void)
{
	eu_thread_runtime_init();
	return eu_intptr_to_obj(eu_thread_self_id());
}

object eu_m_thread_status(object x)
{
	intptr_t tid;
	eu_thread_entry_t *cur;

	if (!eu_obj_to_intptr(x, &tid)) {
		return EU_THREAD_NOT_FOUND;
	}
	if (tid == 0) {
		return EU_THREAD_RUNNING;
	}
	eu_os_mutex_lock(&eu_threads_mutex);
	for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
		if (cur->tid == tid) {
			int st = atomic_load(&cur->status);
			eu_os_mutex_unlock(&eu_threads_mutex);
			return st;
		}
	}
	eu_os_mutex_unlock(&eu_threads_mutex);
	return EU_THREAD_NOT_FOUND;
}

object eu_m_thread_error(object x)
{
	intptr_t tid;
	eu_thread_entry_t *cur;
	char copy[512];

	copy[0] = '\0';
	if (eu_obj_to_intptr(x, &tid) && tid > 0) {
		eu_os_mutex_lock(&eu_threads_mutex);
		for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
			if (cur->tid == tid) {
				if (atomic_load(&cur->status) == EU_THREAD_ERROR) {
					strncpy(copy, cur->error_msg, sizeof(copy) - 1);
					copy[sizeof(copy) - 1] = '\0';
				}
				break;
			}
		}
		eu_os_mutex_unlock(&eu_threads_mutex);
	}
	return NewString(copy);
}

object eu_m_thread_list(void)
{
	intptr_t count = 1; /* includes tid 0 (main) */
	eu_thread_entry_t *cur;
	intptr_t *ids;
	intptr_t idx = 0;
	s1_ptr s;

	eu_os_mutex_lock(&eu_threads_mutex);
	for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
		count++;
	}
	ids = (intptr_t *)malloc((size_t)count * sizeof(intptr_t));
	if (ids == NULL) {
		eu_os_mutex_unlock(&eu_threads_mutex);
		SpaceMessage();
	}
	ids[idx++] = 0;
	for (cur = eu_thread_list; cur != NULL; cur = cur->next) {
		ids[idx++] = cur->tid;
	}
	eu_os_mutex_unlock(&eu_threads_mutex);

	s = NewS1(count);
	for (idx = 0; idx < count; idx++) {
		s->base[idx + 1] = eu_intptr_to_obj(ids[idx]);
	}
	free(ids);
	return MAKE_SEQ(s);
}

void eu_m_thread_yield(void)
{
	eu_os_yield();
}

void eu_m_thread_sleep(object x)
{
	eudouble secs = 0.0;
	if (!eu_obj_to_double(x, &secs) || secs < 0.0) {
		RTFatal("thread_sleep: seconds must be a non-negative atom");
	}
	eu_os_sleep((double)secs);
}

object eu_m_thread_cpu_count(void)
{
	return (object)eu_os_cpu_count();
}

object eu_m_thread_crash_policy(object x)
{
	intptr_t policy = -1;
	if (!eu_obj_to_intptr(x, &policy)) {
		RTFatal("thread_crash_policy: policy must be an integer");
	}
	if (policy == -1) {
		return (object)atomic_load(&eu_crash_policy);
	}
	if (policy != EU_THREAD_CRASH_ISOLATE && policy != EU_THREAD_CRASH_ABORT) {
		RTFatal("thread_crash_policy: invalid policy (expected THREAD_CRASH_ISOLATE or THREAD_CRASH_ABORT)");
	}
	atomic_store(&eu_crash_policy, (int)policy);
	return (object)policy;
}

object eu_m_thread_send(object x)
{
	s1_ptr s;
	intptr_t tid;
	eu_msg_t *msg;
	eu_thread_entry_t *target = NULL;
	int ok = 0;

	eu_thread_runtime_init();

	if (!IS_SEQUENCE(x) || SEQ_PTR(x)->length != 2) {
		RTFatal("thread_send: expected {tid, message}");
	}
	s = SEQ_PTR(x);
	if (!eu_obj_to_intptr(s->base[1], &tid) || tid < 0) {
		return 0;
	}
	msg = eu_msg_pack(s->base[2]);
	if (msg == NULL) {
		SpaceMessage();
	}

	if (tid == 0) {
		ok = eu_mailbox_push(&eu_main_entry.mailbox, msg);
		return ok ? 1 : 0;
	}

	eu_os_mutex_lock(&eu_threads_mutex);
	for (target = eu_thread_list; target != NULL; target = target->next) {
		if (target->tid == tid) {
			int st = atomic_load(&target->status);
			if (st == EU_THREAD_SUSPENDED || st == EU_THREAD_RUNNING) {
				ok = eu_mailbox_push(&target->mailbox, msg);
				msg = NULL; /* ownership transferred */
			}
			break;
		}
	}
	eu_os_mutex_unlock(&eu_threads_mutex);

	if (msg != NULL) {
		eu_msg_free(msg);
	}
	return ok ? 1 : 0;
}

object eu_m_thread_recv(void)
{
	eu_thread_entry_t *self = eu_current_entry();
	eu_msg_t *msg;
	object val;

	if (self == NULL) {
		RTFatal("thread_recv: unattached thread");
	}
	msg = eu_mailbox_pop_blocking(&self->mailbox);
	if (msg == NULL) {
		return 0;
	}
	val = eu_msg_unpack(msg);
	eu_msg_free(msg);
	return val;
}

object eu_m_thread_try_recv(void)
{
	eu_thread_entry_t *self = eu_current_entry();
	eu_msg_t *msg = NULL;

	if (self == NULL) {
		RTFatal("thread_try_recv: unattached thread");
	}
	if (eu_mailbox_try_pop(&self->mailbox, &msg)) {
		object val = eu_msg_unpack(msg);
		eu_msg_free(msg);
		return eu_make_pair(EU_CHAN_OK, val);
	}
	return eu_make_pair(EU_CHAN_EMPTY, 0);
}
