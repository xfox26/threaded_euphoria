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

void eu_tls_cleanup_slots(object **slots, size_t n)
{
	size_t i;
	for (i = 0; i < n; i++) {
		object v = *slots[i];
		if (v != NOVALUE) {
			DeRef(v);
			*slots[i] = NOVALUE;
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

	int closed;
	_Atomic int refcount;
	struct eu_chan *next;
} eu_chan_t;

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

static int eu_chan_send_impl(eu_chan_t *ch, eu_msg_t *msg, int nonblocking)
{
	int status = EU_CHAN_OK;

	eu_os_mutex_lock(&ch->lock);
	if (ch->cap > 0) {
		/* Buffered channel */
		if (nonblocking) {
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
			if (ch->count == ch->cap) {
				eu_os_mutex_unlock(&ch->lock);
				eu_msg_free(msg);
				return EU_CHAN_FULL;
			}
		} else {
			while (ch->count == ch->cap && !ch->closed) {
				eu_os_cond_wait(&ch->can_send, &ch->lock);
			}
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
		}
		ch->buf[ch->tail] = msg;
		ch->tail = (ch->tail + 1) % ch->cap;
		ch->count++;
		eu_os_cond_signal(&ch->can_recv);
		eu_os_mutex_unlock(&ch->lock);
		return EU_CHAN_OK;
	} else {
		/* Unbuffered channel (Go-style synchronous rendezvous) */
		if (nonblocking) {
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
			if (ch->has_sender || ch->waiting_receivers == 0) {
				eu_os_mutex_unlock(&ch->lock);
				eu_msg_free(msg);
				return EU_CHAN_FULL;
			}
		} else {
			while (ch->has_sender && !ch->closed) {
				eu_os_cond_wait(&ch->sender_turn, &ch->lock);
			}
			if (ch->closed) {
				eu_os_mutex_unlock(&ch->lock);
				eu_msg_free(msg);
				return EU_CHAN_CLOSED;
			}
		}
		ch->has_sender = 1;
		ch->handoff_msg = msg;
		ch->handoff_taken = 0;
		eu_os_cond_signal(&ch->can_recv);

		while (!ch->handoff_taken && !ch->closed) {
			eu_os_cond_wait(&ch->handoff_done, &ch->lock);
		}
		if (ch->handoff_taken) {
			status = EU_CHAN_OK;
		} else {
			/* Closed while waiting for receiver */
			if (ch->handoff_msg != NULL) {
				eu_msg_free(ch->handoff_msg);
				ch->handoff_msg = NULL;
			}
			status = EU_CHAN_CLOSED;
		}
		ch->has_sender = 0;
		eu_os_cond_signal(&ch->sender_turn);
		eu_os_mutex_unlock(&ch->lock);
		return status;
	}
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
static int eu_main_inited = 0;

/* Per-thread TLS identity & error-capture context */
static EU_TLS int eu_tls_attached = 0;
static EU_TLS int eu_tls_is_worker = 0;
static EU_TLS intptr_t eu_tls_tid = 0;
static EU_TLS eu_thread_entry_t *eu_tls_entry = NULL;
static EU_TLS jmp_buf *eu_tls_err_jmp = NULL;
static EU_TLS char eu_tls_err_buf[512];

/* Translator (ERUNTIME) TLS global hooks */
static eu_tls_init_lit_fn eu_g_tls_init_lit = NULL;
static eu_tls_pack_fn     eu_g_tls_pack = NULL;
static eu_tls_unpack_fn   eu_g_tls_unpack = NULL;
static eu_tls_cleanup_fn  eu_g_tls_cleanup = NULL;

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
	eu_os_mutex_lock(&eu_threads_mutex);
	if (!eu_main_inited) {
		memset(&eu_main_entry, 0, sizeof(eu_main_entry));
		eu_main_entry.tid = 0;
		strncpy(eu_main_entry.routine_name, "<main>", sizeof(eu_main_entry.routine_name) - 1);
		atomic_init(&eu_main_entry.status, EU_THREAD_RUNNING);
		eu_main_entry.start_wall = time(NULL);
		eu_mailbox_init(&eu_main_entry.mailbox);
		eu_main_inited = 1;
	}
	eu_os_mutex_unlock(&eu_threads_mutex);

	if (!eu_tls_is_worker) {
		eu_tls_attached = 1;
		eu_tls_tid = 0;
		eu_tls_entry = &eu_main_entry;
	}
}

static eu_thread_entry_t *eu_current_entry(void)
{
	if (eu_tls_entry == NULL && !eu_tls_is_worker) {
		eu_thread_runtime_init();
	}
	return eu_tls_entry;
}

int eu_thread_is_attached(void)
{
	if (eu_tls_attached) {
		return 1;
	}
	/* Main thread may enter callbacks before calling any std/thread.e function */
	if (!eu_tls_is_worker && eu_main_inited == 0) {
		return 1;
	}
	return eu_tls_attached;
}

int eu_thread_is_worker_thread(void)
{
	return eu_tls_is_worker;
}

intptr_t eu_thread_self_id(void)
{
	return eu_tls_tid;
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
	if (eu_tls_is_worker && eu_tls_err_jmp != NULL &&
	    atomic_load(&eu_crash_policy) == EU_THREAD_CRASH_ISOLATE) {
		const char *m = (msg != NULL && msg[0] != '\0') ? msg : "runtime error in worker thread";
		if (location != NULL && location[0] != '\0') {
			snprintf(eu_tls_err_buf, sizeof(eu_tls_err_buf), "%s: %s", location, m);
		} else {
			snprintf(eu_tls_err_buf, sizeof(eu_tls_err_buf), "%s", m);
		}
		eu_tls_err_buf[sizeof(eu_tls_err_buf) - 1] = '\0';
		longjmp(*eu_tls_err_jmp, 1);
	}
	return 0;
}

void eu_thread_check_pending_on_exit(int status)
{
	/* If a worker thread calls abort()/Cleanup(), isolate it under ISLOATE policy */
	if (eu_tls_is_worker) {
		if (eu_tls_err_jmp != NULL &&
		    atomic_load(&eu_crash_policy) == EU_THREAD_CRASH_ISOLATE) {
			snprintf(eu_tls_err_buf, sizeof(eu_tls_err_buf),
			         "worker thread called abort(%d)", status);
			longjmp(*eu_tls_err_jmp, 1);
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
				fprintf(fp, "  shared:   %d\n", atomic_load(&eu_open_shared_count));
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
	jmp_buf err_jmp;
	object args_seq = NOVALUE;
	object ret_val = 0;

	eu_tls_attached = 1;
	eu_tls_is_worker = 1;
	eu_tls_tid = entry->tid;
	eu_tls_entry = entry;
	eu_tls_err_buf[0] = '\0';
	eu_tls_err_jmp = &err_jmp;

	eu_alloc_thread_init();

	if (setjmp(err_jmp) == 0) {
		args_seq = eu_msg_unpack(entry->args_msg);
		eu_msg_free(entry->args_msg);
		entry->args_msg = NULL;

#ifdef ERUNTIME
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
		strncpy(entry->error_msg, eu_tls_err_buf, sizeof(entry->error_msg) - 1);
		entry->error_msg[sizeof(entry->error_msg) - 1] = '\0';
		eu_mailbox_close_and_drain(&entry->mailbox);
		atomic_store(&entry->status, EU_THREAD_ERROR);
	}

	eu_tls_err_jmp = NULL;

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
#else
	if (entry->interp_snap != NULL) {
		eu_interp_free_snapshot(entry->interp_snap);
		entry->interp_snap = NULL;
	}
	eu_interp_cleanup_worker();
#endif
	eu_task_thread_cleanup();
	eu_alloc_thread_cleanup();
	eu_tls_attached = 0;
	eu_tls_entry = NULL;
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
	if (tid == 0 || tid == eu_tls_tid) {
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
			if (cur->tid != 0 && cur->tid != eu_tls_tid && !cur->joining &&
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
	return eu_intptr_to_obj(eu_tls_tid);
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
