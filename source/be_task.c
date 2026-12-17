/*****************************************************************************/
/*      (c) Copyright - See License.txt       */
/*****************************************************************************/
/*                                                                           */
/*                            Multitasking                                   */
/*                                                                           */
/*****************************************************************************/

/******************/
/* Included files */
/******************/
#include <stdint.h>
#if defined(_WIN32) && INTPTR_MAX == INT64_MAX
// MSVCRT doesn't handle long double output correctly
#define __USE_MINGW_ANSI_STDIO 1
#endif
#include <stdio.h>
#include <inttypes.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <time.h>

#ifdef _WIN32
#include <windows.h> /* for Sleep(), Fibers */
#endif

#include "global.h"
#include "execute.h"
#include "symtab.h"
#include "reswords.h"
#include "be_runtime.h"
#include "be_task.h"
#include "be_alloc.h"
#include "be_machine.h"

#ifndef ERUNTIME
#include "be_execute.h"
#include "be_symtab.h"
#endif
/*********************/
/* Local definitions */
/*********************/
struct eu_task_sched {
	struct tcb *tcb;
	int tcb_size;
	int current_task;
	int rt_first;
	int ts_first;
	int clock_stopped;
	int id_wrap;
	double next_task_id;
	double save_clock;
	TASK_HANDLE stale_task;
	int earliest_task;
};

#ifndef _WIN32
struct eu_posix_fiber {
	ucontext_t ctx;
	void *stack;
	size_t stack_size;
	int is_main;
};
#endif

/* eu_sched, tcb, tcb_size, current_task live in eu_rt_tls_t (be_tls.h) */
// Windows/Linux/FreeBSD
double clock_period = 0.01;  // should check this at run-time

double eu_task_self_tid(void) {
	eu_rt_tls_t *tls = eu_rt_tls_get();
	return tls->f_tcb[tls->f_current_task].tid;
}

static inline void sync_task_tls(void) {
	eu_rt_tls_t *tls = eu_rt_tls_get();
	struct eu_task_sched *sched = tls->f_eu_sched;
	if (sched) {
		tls->f_tcb = sched->tcb;
		tls->f_tcb_size = sched->tcb_size;
		tls->f_current_task = sched->current_task;
	}
}

#define rt_first      (eu_sched->rt_first)
#define ts_first      (eu_sched->ts_first)
#define clock_stopped (eu_sched->clock_stopped)
#define id_wrap       (eu_sched->id_wrap)
#define next_task_id  (eu_sched->next_task_id)
#define save_clock    (eu_sched->save_clock)
#define stale_task    (eu_sched->stale_task)
#define earliest_task (eu_sched->earliest_task)


/*********************/
/* Declared functions */
/*********************/

#include "alldefs.h"
static void init_task( intptr_t tx );
static void run_current_task( int task );
void release_task_later( TASK_HANDLE task );

/*********************/
/* Defined functions */
/*********************/

void InitTask()
// initialize the first (top-level) task - task id 0
{   
	eu_sched = (struct eu_task_sched *)malloc(sizeof(struct eu_task_sched));
	memset(eu_sched, 0, sizeof(struct eu_task_sched));
	clock_stopped = FALSE;
	id_wrap = FALSE;
	next_task_id = 1.0;
	save_clock = -1.0;
	stale_task = (TASK_HANDLE)0;
	earliest_task = 0;
	
	eu_sched->tcb = (struct tcb *)EMalloc(sizeof(struct tcb)); // allocate one entry
	EU_TCB = eu_sched->tcb;
	EU_TCB[0].rid = -1;
	EU_TCB[0].tid = 0.0;
	EU_TCB[0].type = T_TIME_SHARE;
	EU_TCB[0].status = ST_ACTIVE;
	EU_TCB[0].start = 0.0;
	EU_TCB[0].min_inc = 0.0;
	EU_TCB[0].max_inc = 0.0;
	EU_TCB[0].min_time = 1.0;
	EU_TCB[0].max_time = 1.0;
	EU_TCB[0].runs_left = 1;
	EU_TCB[0].runs_max = 1;
	EU_TCB[0].next = -1; // end marker
	EU_TCB[0].args = 0;
	
#ifdef ERUNTIME 
	EU_TCB[0].mode = TRANSLATED_TASK;
#ifdef _WIN32
	EU_TCB[0].impl.translated.task = ConvertThreadToFiber( 0 );
#else
	{
		struct eu_posix_fiber *main_f = (struct eu_posix_fiber *)malloc(sizeof(struct eu_posix_fiber));
		memset(main_f, 0, sizeof(*main_f));
		main_f->is_main = 1;
		getcontext(&main_f->ctx);
		EU_TCB[0].impl.translated.task = main_f;
	}
#endif
#else
	EU_TCB[0].mode = INTERPRETED_TASK;
	// these things will be set when task 0 yields for the first time
	EU_TCB[0].impl.interpreted.pc = (intptr_t *)1; 
	EU_TCB[0].impl.interpreted.expr_max = NULL;
	EU_TCB[0].impl.interpreted.expr_limit = NULL;
	EU_TCB[0].impl.interpreted.expr_top = NULL;
	EU_TCB[0].impl.interpreted.expr_stack = NULL;
	EU_TCB[0].impl.interpreted.stack_size = 0; 
#endif  

	eu_sched->tcb_size = 1;
	
	ts_first = 0;    // this ts task only
	rt_first = -1;   // no rt tasks
	
	eu_sched->current_task = 0;
	sync_task_tls();
}

void eu_task_thread_cleanup(void)
{
	if (eu_sched == NULL) {
		return;
	}
#ifdef ERUNTIME
#ifdef _WIN32
	if (eu_sched->tcb != NULL && eu_sched->tcb[0].impl.translated.task != NULL) {
		ConvertFiberToThread();
	}
#else
	if (stale_task != NULL) {
		if (!stale_task->is_main && stale_task->stack != NULL) {
			free(stale_task->stack);
		}
		free(stale_task);
		stale_task = NULL;
	}
	if (eu_sched->tcb != NULL) {
		int i;
		for (i = 0; i < eu_sched->tcb_size; i++) {
			struct eu_posix_fiber *f = eu_sched->tcb[i].impl.translated.task;
			if (f != NULL) {
				if (!f->is_main && f->stack != NULL) {
					free(f->stack);
				}
				free(f);
				eu_sched->tcb[i].impl.translated.task = NULL;
			}
		}
	}
#endif
#endif
	if (eu_sched->tcb != NULL) {
		EFree((char *)eu_sched->tcb);
		eu_sched->tcb = NULL;
	}
	free(eu_sched);
	eu_sched = NULL;
	EU_TCB = NULL;
	EU_TCB_SIZE = 0;
	EU_CURRENT_TASK = 0;
}

static int task_delete(int first, int task)
// Remove a task from a list of tasks (if it's there).
// Return the new first element of the list.    
{
	int p, prev_p;
	
	prev_p = -1;
	p = first;
	while (p != -1) {
		if (p == task) {
			if (prev_p == -1) {
				// it was first on list
				return EU_TCB[p].next;
			}
			else {
				// skip around it
				EU_TCB[prev_p].next = EU_TCB[p].next;
				return first;
			}
		}
		prev_p = p;
		p = EU_TCB[p].next;
	}
	// couldn't find it
	return first;
}

void terminate_task(int task)
// mark a task for deletion (task is the internal task number)
{
	if (EU_TCB[task].type == T_REAL_TIME) {
		rt_first = task_delete(rt_first, task);
	}
	else {    
		ts_first = task_delete(ts_first, task);
	}
	EU_TCB[task].status = ST_DEAD; // its tcb entry will be recycled later
	if( EU_TCB[task].mode == TRANSLATED_TASK ){
#ifndef _WIN32
		if (EU_TCB[task].impl.translated.task != (TASK_HANDLE)0) {
			release_task_later(EU_TCB[task].impl.translated.task);
		}
#endif
		EU_TCB[task].impl.translated.task = (TASK_HANDLE) 0;
	}
}

double Wait(double t)
// Wait for a while 
{   
#ifdef _WIN32

	Sleep( floor(1000.0 * t) );
	
#else // _WIN32
	
	double t_int, t_frac;
	int it;
	long itsme;
	struct timespec req;

	t_int  = floor(t);
	it     = (int) t_int;
	t_frac = t - t_int;
	itsme  = (long) floor(1000000000.0 * t_frac);

	req.tv_sec  = it;
	req.tv_nsec = itsme;
	nanosleep(&req, NULL);
	
#endif // __unix
	return current_time();
}

// Created by the translator:
extern struct routine_list _00[];
static void call_task(int rid, object args) 
/* translated code: call a task for the first time, passing its arguments */
{
	s1_ptr args_ptr;
	object_ptr base_ptr;
	int *proc_addr;
	int num_args, i;
	
	// call_proc(p, args) 
	args_ptr = SEQ_PTR(args);
	base_ptr = args_ptr->base;
	proc_addr = (int *)_00[rid].addr;
	num_args = args_ptr->length;
	
	for (i = 1; i <= num_args; i++) {
		// Ref each argument
		Ref(*(base_ptr+i));
	}
	
	switch(num_args) {
		case 0:
			(*(object (*)())proc_addr)(
							);
			break;
		
		case 1:
			(*(object (*)())proc_addr)(
							*(base_ptr+1)
							);
			break;
		
		case 2:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2)
							);
			break;
		
		case 3:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3)
							);
			break;
	
		case 4:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4)
							);
			break;
	
		case 5:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5)
							);
			break;
	
		case 6:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6)
							);
			break;
	
		case 7:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6), 
							*(base_ptr+7)
							);
			break;
	
		case 8:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6), 
							*(base_ptr+7), 
							*(base_ptr+8)
							);
			break;
	
		case 9:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6), 
							*(base_ptr+7), 
							*(base_ptr+8), 
							*(base_ptr+9)
							);
			break;
		
		case 10:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6), 
							*(base_ptr+7), 
							*(base_ptr+8), 
							*(base_ptr+9), 
							*(base_ptr+10)
							);
			break;
	
		case 11:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6), 
							*(base_ptr+7), 
							*(base_ptr+8), 
							*(base_ptr+9), 
							*(base_ptr+10),
							*(base_ptr+11)
							);
			break;
	
		case 12:
			(*(object (*)())proc_addr)(
							*(base_ptr+1), 
							*(base_ptr+2), 
							*(base_ptr+3), 
							*(base_ptr+4), 
							*(base_ptr+5), 
							*(base_ptr+6), 
							*(base_ptr+7), 
							*(base_ptr+8), 
							*(base_ptr+9), 
							*(base_ptr+10),
							*(base_ptr+11),
							*(base_ptr+12)
							);
			break;
	
		
		default:
			RTFatal("the Translator supports a maximum of 12 arguments for tasks"); 
	}
	
	// task returns (i.e. it's finished and should now be terminated)
	terminate_task(EU_CURRENT_TASK);
	
	scheduler(current_time()); // this call stack is going to die soon
}

void task_yield()
// temporarily stop running this task, and give the scheduler a chance
// to pick a new task
{   
	double now;
	eu_rt_tls_t * const _tls = eu_rt_tls_get();
	struct tcb * const cur = &_tls->f_tcb[_tls->f_current_task];
	
	now = current_time();
	if (cur->status == ST_ACTIVE) {
		if (cur->runs_left > 0) {
			cur->runs_left -= 1;
		}
		
		if (cur->type == T_REAL_TIME) {
			if (cur->runs_max > 1 && 
				fabs(cur->start - now) < 1e-6) {
				// Quick run of rapid-cycling task - clock hasn't even ticked.
				// N.B. due to f.p. fuzz, "equal" numbers might differ
				// in the 15th or so decimal digit.
				
				if (cur->runs_left == 0) {
					// avoid excessive number of runs per clock period
					
					cur->runs_left = cur->runs_max;
					
					cur->min_time = now + cur->min_inc;
					cur->max_time = now + cur->max_inc;
				}
				else {
					// let it run multiple times per tick
				}
			}
			else {
				cur->min_time = now + cur->min_inc;
				cur->max_time = now + cur->max_inc;
			}
		}
	}
	scheduler(now);
}

static int task_insert(int first, int task)
// add a task to the appropriate list of tasks
{   
	EU_TCB[task].next = first;
	return task;
}

static int which_task(double tid)
// find internal task number, given external task id
{   
	int i;

	
	for (i = 0; i < EU_TCB_SIZE; i++) {
		if (EU_TCB[i].tid == tid) {
			return i;
		}
	}
	RTFatal("Invalid task id: %10.3g", tid);
}


void task_schedule(object task, object sparams)
// schedule a task by linking it into the real-time tcb queue,
// or the time sharing tcb queue
{
	
	double now, d;
	int repeats;
	object min, max;
	double min_dbl, max_dbl, dtask;
	
	if (IS_ATOM_INT(task))
		dtask = (double)task;
	else if (IS_ATOM_DBL(task))
		dtask = DBL_PTR(task)->dbl;
	else
		RTFatal("task id must not be a sequence");
	
	task = (object)which_task(dtask);
	
	if IS_ATOM(sparams) {
		// time-sharing
		if (IS_ATOM_INT(sparams)) {
			repeats = sparams;
		}
		else {
			d = DBL_PTR(sparams)->dbl;
			if (d <= 0.0 || d > MAXINT_DBL) {
				repeats = -1;
			}
			else {
				repeats = (int)d;
			}
		}
		if (repeats <= 0) {
			RTFatal("number of executions must be an integer value greater than 0");
		}
			
		//tcb[task].runs_left = repeats;  // current execution count
		EU_TCB[task].runs_max = repeats;   // max execution count
		if (EU_TCB[task].type == T_REAL_TIME) {
			rt_first = task_delete(rt_first, task);
		}
		if (EU_TCB[task].type == T_REAL_TIME ||
			EU_TCB[task].status == ST_SUSPENDED) {
			ts_first = task_insert(ts_first, task);
		}
		EU_TCB[task].type = T_TIME_SHARE;
	}
	else {
		// real-time
		sparams = (object)SEQ_PTR(sparams);
			
		if (((s1_ptr)sparams)->length != 2) {
			RTFatal("second argument must be {min-time, max-time}");
		}
		min = *(((s1_ptr)sparams)->base+1);
		max = *(((s1_ptr)sparams)->base+2);
		if (IS_SEQUENCE(min) || IS_SEQUENCE(max)) {
			RTFatal("min and max times must be atoms");
		}
		if (IS_ATOM_INT(min))
			min_dbl = (double)min;
		else
			min_dbl = DBL_PTR(min)->dbl;
		if (IS_ATOM_INT(max))
			max_dbl = (double)max;
		else
			max_dbl = DBL_PTR(max)->dbl;
		if (min_dbl < 0.0 || max_dbl < 0.0) {
			RTFatal("min and max times must be greater than or equal to 0");
		}
		if (min_dbl > max_dbl) {
			RTFatal("task min time must be <= task max time");
		}
		EU_TCB[task].min_inc = min_dbl;
		
		if (min_dbl < clock_period / 2.0) {
			// allow multiple runs per clock period
			if (min_dbl > 1.0e-9) {
				EU_TCB[task].runs_max =  EUFLOOR(clock_period / min_dbl);
			}
			else {
				// avoid divide by zero or almost zero
				EU_TCB[task].runs_max = 1000000000;  // arbitrary, large
			}
		}
		else {
			EU_TCB[task].runs_max = 1;
		}
		EU_TCB[task].max_inc = max_dbl;
			
		now = current_time();
		EU_TCB[task].min_time = now + min_dbl;
		EU_TCB[task].max_time = now + max_dbl;
		EU_TCB[task].start = now; // not exact
			
		if (EU_TCB[task].type == T_TIME_SHARE) {
			ts_first = task_delete(ts_first, task);
		}
		if (EU_TCB[task].type == T_TIME_SHARE ||
			   EU_TCB[task].status == ST_SUSPENDED) {
			rt_first = task_insert(rt_first, task);
		}
		EU_TCB[task].type = T_REAL_TIME;
	}
	EU_TCB[task].status = ST_ACTIVE;
}

void task_suspend(object a)
// suspend a task
{
	double tid; // external task id
	int task;   // internal task number
	
	if (IS_ATOM_INT(a)) {
		tid = (double)a;
	}
	else if (IS_ATOM(a)) {
		tid = DBL_PTR(a)->dbl;
	}
	else {
		RTFatal("a task id must be an atom");
	}

	task = which_task(tid);
	
	EU_TCB[task].status = ST_SUSPENDED;
	EU_TCB[task].max_time = TASK_NEVER;
	
	if (EU_TCB[task].type == T_REAL_TIME) {
		rt_first = task_delete(rt_first, task);
	}    
	else {  
		ts_first = task_delete(ts_first, task);
	}
}

object task_list()
// Make a sequence of the tid's of all non-dead tasks.
// Translator assumes they are all doubles.
{
	s1_ptr s;
	object ss;
	int i;
	
	s = (s1_ptr)NewS1(0);  // start with empty sequence
	ss = MAKE_SEQ(s);
	
	for (i = 0; i < EU_TCB_SIZE; i++) {
		if (EU_TCB[i].status != ST_DEAD) {
			Append((object_ptr)&ss, ss, NewDouble(EU_TCB[i].tid));
		}
	}
	
	return ss;
}

object task_status(object a)
{
	int r, t;
	double tid;
	
	if (IS_ATOM_INT(a)) {
		tid = (double)a;
	}
	else if (IS_ATOM(a)) {
		tid = DBL_PTR(a)->dbl;
	}
	else {
		RTFatal("a task id must be an atom");
	}
	r = -1;
	
	for (t = 0; t < EU_TCB_SIZE; t++) {
		if (EU_TCB[t].tid == tid) {
			if (EU_TCB[t].status == ST_ACTIVE) {
				r = 1;
			}
			else if (EU_TCB[t].status == ST_SUSPENDED) {
				r = 0;
			}
			break;
		}
	}
	
	return r;
}

void task_clock_stop()
// stop the scheduler clock 
{
	if (!clock_stopped) {
		save_clock = current_time();
		clock_stopped = TRUE;
	}
}

void task_clock_start()
// resume the scheduler clock   
{
	int i;
	double shift;
	
	if (clock_stopped) {
		if (save_clock >= 0 && save_clock < current_time()) {
			shift = current_time() - save_clock;
			for (i = 0; i < EU_TCB_SIZE; i++) {
				EU_TCB[i].min_time += shift;
				EU_TCB[i].max_time += shift;
			}
		}
		clock_stopped = FALSE;
	}
}

#ifndef ERUNTIME
object task_create(object r_id, object args)
// Create a new task for the interpreter - return a double task id - assumed by Translator
{
	symtab_ptr sub;
	struct tcb *new_entry;
	int recycle, recycle_size, i, j, proc_args;
	double id, t;
	
	
	
	r_id = (object)get_pos_int("task_create", r_id);

  
	if (r_id >= e_routine_next) {
		eu_symtab_sync_routines();
	}
	if ( r_id >= e_routine_next)
		RTFatal("invalid routine id");
	sub = e_routine[r_id];
	
	if (sub->token != PROC) {
		RTFatal("specify the routine id of a procedure, not a function or type");
	} 
	
	if (!IS_SEQUENCE(args))
		RTFatal("Argument list must be a sequence");

	proc_args = sub->u.subp.num_args; 
	
	if (SEQ_PTR(args)->length != proc_args) {
		RTFatal("Incorrect number of arguments (passing %" PRIdPTR " where %d are expected)",
				(intptr_t)SEQ_PTR(args)->length, proc_args);
	}
	
	recycle = -1;
	recycle_size = -1;
 
	for (i = 0; i < EU_TCB_SIZE; i++) {  
		if (EU_TCB[i].status == ST_DEAD) {
			// this task is dead, can recycle its entry 
			// (but not its external task id)
			// try to pick ST_DEAD task with biggest stack space
			// (this mainly helps translated code, but also helps interpeter)
			if (EU_TCB[i].impl.interpreted.stack_size > recycle_size) {
				recycle_size = EU_TCB[i].impl.interpreted.stack_size;
				recycle = i;
			}
		}
	}
	
	if (recycle == -1) {
		// nothing is ST_DEAD, must expand the tcb
		eu_sched->tcb_size++;
		// n.b. tcb could get moved because of this:
		eu_sched->tcb = (struct tcb *)ERealloc((char *)eu_sched->tcb, sizeof(struct tcb) * eu_sched->tcb_size);
		sync_task_tls();
		new_entry = &EU_TCB[EU_TCB_SIZE-1];
	}
	else {
		// found a ST_DEAD task
		// release the call stack 
		if (EU_TCB[recycle].impl.interpreted.expr_stack != NULL) {
			EFree((char *)EU_TCB[recycle].impl.interpreted.expr_stack);
		}
		DeRef(EU_TCB[recycle].args);
		new_entry = &EU_TCB[recycle];
	}
	
	// initially it's suspended
	new_entry->rid = r_id;  // always an integer - no Ref()
	
	new_entry->tid = next_task_id;
	new_entry->type = T_REAL_TIME;
	new_entry->status = ST_SUSPENDED;
	new_entry->start = 0.0;
	new_entry->min_inc = 0.0;
	new_entry->max_inc = 0.0;
	new_entry->min_time = 0.0;
	new_entry->max_time = TASK_NEVER;
	new_entry->runs_left = 1;
	new_entry->runs_max = 1;
	new_entry->next = -1; 
	new_entry->mode = INTERPRETED_TASK;
	
	new_entry->args = args;
	Ref(args);
	
	// interpreter sets these things when the task executes for the first time
	new_entry->impl.interpreted.pc = NULL;


	new_entry->impl.interpreted.expr_max = NULL;
	new_entry->impl.interpreted.expr_limit = NULL;
	new_entry->impl.interpreted.expr_top = NULL;
	new_entry->impl.interpreted.expr_stack = NULL;
	new_entry->impl.interpreted.stack_size = 0;
	
	id = next_task_id;
	
	// choose task id for next time
	if (!id_wrap && next_task_id < TASK_ID_MAX) {
		next_task_id += 1.0;
	}
	else {
		// extremely rare
		id_wrap = TRUE;  // id's have wrapped
		for (t = 1.0; t <= TASK_ID_MAX; t += 1.0) { 
			next_task_id = t;
			for (j = 0; j < EU_TCB_SIZE; j++) {
				if (next_task_id == EU_TCB[j].tid) {
					next_task_id = 0.0;
					break;  // this id is still in use
				}
			}
			if (next_task_id > 0) {
				break;   // found unused id for next time
			}
		}
		// must have found one - couldn't have trillions of non-dead tasks!
	}
	
	return NewDouble(id);
}
#endif

void release_task( TASK_HANDLE task ){
	#ifdef _WIN32
	DeleteFiber( task );
	#else
	if (task != NULL) {
		if (!task->is_main && task->stack != NULL) {
			free(task->stack);
		}
		free(task);
	}
	#endif
}

void release_task_later( TASK_HANDLE task ){
	if( stale_task != 0 ){
		release_task( stale_task );
	}
	stale_task = task;
}

object ctask_create(object r_id, object args)
// Create a new task for translated code - return a double task id - assumed by Translator
{
	
	
	struct tcb *new_entry;
	int recycle, i, j, proc_args;
	double id, t;
	
	
	r_id = (object)get_pos_int("task_create", r_id);

	if ((unsigned)(r_id) >= 0xFFFFFF00) // small negatives will be caught
		RTFatal("invalid routine id");

	if (!IS_SEQUENCE(args))
		RTFatal("Argument list must be a sequence");

	proc_args = _00[r_id].num_args;

	
	if (SEQ_PTR(args)->length != proc_args) {
		RTFatal("Incorrect number of arguments (passing %" PRIdPTR " where %d are expected)",
				(intptr_t)SEQ_PTR(args)->length, proc_args);
	}
	
	recycle = -1;

	for (i = 0; i < EU_TCB_SIZE; i++) { 
    
		if (EU_TCB[i].status == ST_DEAD) {
			// this task is dead, can recycle its entry 
			// (but not its external task id)
			recycle = i;
			break;
		}
	}
	
	if (recycle == -1) {
		// nothing is ST_DEAD, must expand the tcb
		eu_sched->tcb_size++;
		// n.b. tcb could get moved because of this:
		eu_sched->tcb = (struct tcb *)ERealloc((char *)eu_sched->tcb, sizeof(struct tcb) * eu_sched->tcb_size);
		sync_task_tls();
		new_entry = &EU_TCB[EU_TCB_SIZE-1];
		recycle = EU_TCB_SIZE-1;
	}
	else {
		// found a ST_DEAD task
		DeRef(EU_TCB[recycle].args);
		new_entry = &EU_TCB[recycle];
		if( new_entry->mode == TRANSLATED_TASK && new_entry->impl.translated.task != 0 ){
			if( recycle == EU_CURRENT_TASK ){
				// we can't release it from itself, or the entire proces would die
				release_task_later( new_entry->impl.translated.task );
			}
			else{
				release_task( new_entry->impl.translated.task );
			}
		}
	}
	
	// initially it's suspended
	new_entry->rid = r_id;  // always an integer - no Ref()
	
	new_entry->tid = next_task_id;
	new_entry->type = T_REAL_TIME;
	new_entry->status = ST_SUSPENDED;
	new_entry->start = 0.0;
	new_entry->min_inc = 0.0;
	new_entry->max_inc = 0.0;
	new_entry->min_time = 0.0;
	new_entry->max_time = TASK_NEVER;
	new_entry->runs_left = 1;
	new_entry->runs_max = 1;
	new_entry->next = -1;
	new_entry->mode = TRANSLATED_TASK;
	
	new_entry->args = args;
	Ref(args);
	
	// interpreter sets these things when the task executes for the first time
	new_entry->impl.translated.task = (TASK_HANDLE) NULL;

	id = next_task_id;
	
	// choose task id for next time
	if (!id_wrap && next_task_id < TASK_ID_MAX) {
		next_task_id += 1.0;
	}
	else {
		// extremely rare
		id_wrap = TRUE;  // id's have wrapped
		for (t = 1.0; t <= TASK_ID_MAX; t += 1.0) { 
			next_task_id = t;
			for (j = 0; j < EU_TCB_SIZE; j++) {
				if (next_task_id == EU_TCB[j].tid) {
					next_task_id = 0.0;
					break;  // this id is still in use
				}
			}
			if (next_task_id > 0) {
				break;   // found unused id for next time
			}
		}
		// must have found one - couldn't have trillions of non-dead tasks!
	}
	init_task( recycle );
	return NewDouble(id);
}

void run_task( int tx ){
	eu_rt_tls_t * const _tls = eu_rt_tls_get();
	struct tcb * const tcb_arr = _tls->f_tcb;
	struct eu_task_sched * const _sched = _tls->f_eu_sched;
#undef eu_sched
#define eu_sched (_sched)
#ifndef ERUNTIME
	intptr_t ***code = _tls->f_task_code;
	if( tcb_arr[tx].mode == INTERPRETED_TASK ){
		struct tcb *tp;
		
		// save current stack info
		tp = &tcb_arr[_tls->f_current_task];
		tp->impl.interpreted.pc = _tls->f_tpc; 
		tp->impl.interpreted.expr_stack = _tls->f_expr_stack;
		tp->impl.interpreted.expr_max   = _tls->f_expr_max; 
		tp->impl.interpreted.expr_limit = _tls->f_expr_limit;
		tp->impl.interpreted.expr_top   = _tls->f_expr_top;   
		tp->impl.interpreted.stack_size = _tls->f_stack_size;
		
		// load new task 
		
		_sched->current_task = earliest_task;
		_tls->f_current_task = _sched->current_task;
	
		if (tcb_arr[_tls->f_current_task].impl.interpreted.pc == NULL) {
			// first time we are running this task - no stack to restore
			// call its procedure, passing the args from task_create

			InitStack(EXPR_SIZE, 0); // create its call stack
			
			// re-entrant? - ok, we use code right away
			// infinite calls to scheduler?
			code[0] = (intptr_t **)opcode(CALL_PROC);
			code[1] = (intptr_t **)&tcb_arr[_tls->f_current_task].rid;
			code[2] = (intptr_t **)&tcb_arr[_tls->f_current_task].args;
			_tls->f_tpc = (intptr_t *)code;
		}
		else {
			// Resuming an already-started task after a task_yield().
			// Must restore its stack.
			// set up stack
			tp = &tcb_arr[earliest_task];
			_tls->f_tpc = tp->impl.interpreted.pc;
			_tls->f_expr_stack = tp->impl.interpreted.expr_stack;
			_tls->f_expr_max = tp->impl.interpreted.expr_max;
			_tls->f_expr_limit = tp->impl.interpreted.expr_limit;
			_tls->f_expr_top = tp->impl.interpreted.expr_top;
			_tls->f_stack_size = tp->impl.interpreted.stack_size;
			restore_privates((symtab_ptr)_tls->f_expr_top[-1]);
			_tls->f_tpc += 1;    
		}
	}
	else
#endif // !ERUNTIME 
	{ // TRANSLATED_TASK
		
		if ( (tcb_arr[earliest_task].impl.translated.task == (TASK_HANDLE)NULL) ){
			// first time we are running this task
			init_task( earliest_task );
			
		}
		
		run_current_task( earliest_task );
	}
#undef eu_sched
#define eu_sched (eu_rt_tls_get()->f_eu_sched)
}



#ifdef _WIN32

static void run_current_task( int task ){
	eu_rt_tls_t * const _tls = eu_rt_tls_get();
	_tls->f_eu_sched->current_task = task;
	_tls->f_current_task = task;
	SwitchToFiber( _tls->f_tcb[task].impl.translated.task );
}

void WINAPI exec_task( void *task ){
	struct tcb *t = &EU_TCB[(intptr_t)task];

	call_task( t->rid, t->args );
}

#if defined(__GNUC__) || defined(__clang__)
__attribute__((noinline, cold))
#endif
static void init_task( intptr_t tx ){
	// fibers...
	EU_TCB[tx].impl.translated.task = (TASK_HANDLE) CreateFiber( 0, exec_task, (void *)tx );
}

#else

static void eu_posix_fiber_entry(void)
{
	int tx = eu_sched->current_task;
	sync_task_tls();
	call_task(EU_TCB[tx].rid, EU_TCB[tx].args);
}

static void init_task( intptr_t tx ){
	struct eu_posix_fiber *f = (struct eu_posix_fiber *)malloc(sizeof(struct eu_posix_fiber));
	memset(f, 0, sizeof(*f));
	f->stack_size = 256 * 1024;
	f->stack = malloc(f->stack_size);
	getcontext(&f->ctx);
	f->ctx.uc_stack.ss_sp = f->stack;
	f->ctx.uc_stack.ss_size = f->stack_size;
	f->ctx.uc_link = NULL;
	makecontext(&f->ctx, eu_posix_fiber_entry, 0);
	EU_TCB[tx].impl.translated.task = f;
}

static void run_current_task( int task ){
	int prev_task = eu_sched->current_task;
	struct eu_posix_fiber *prev_f = EU_TCB[prev_task].impl.translated.task;
	struct eu_posix_fiber *next_f = EU_TCB[task].impl.translated.task;
	eu_sched->current_task = task;
	sync_task_tls();
	if (prev_f != NULL) {
		swapcontext(&prev_f->ctx, &next_f->ctx);
	} else {
		setcontext(&next_f->ctx);
	}
}
#endif

void scheduler(double now)
// pick the next task to run
{
	eu_rt_tls_t * const _tls = eu_rt_tls_get();
	struct eu_task_sched * const _sched = _tls->f_eu_sched;
	struct tcb * const tcb_arr = _tls->f_tcb;
	int cur_task = _tls->f_current_task;
	double earliest_time, start_time;
	int ts_found;
	struct tcb *tp;
	int p;
	int etask;
#undef eu_sched
#define eu_sched (_sched)

	
	// find the task with the earliest MAX_TIME
	etask = rt_first;
	
	if (clock_stopped || etask == -1) {
		// no real-time tasks are active
		start_time = 1.0;
		now = -1.0;
	}
	else {
		// choose a real-time task
		earliest_time = tcb_arr[etask].max_time;
		
		p = tcb_arr[rt_first].next;
		while (p != -1) {
			tp = &tcb_arr[p];
			if (tp->max_time < earliest_time) {
				etask = p;
				earliest_time = tp->max_time;
			}
			p = tp->next;
		}
		
		// when can we start? how many runs?
		start_time = tcb_arr[etask].min_time;
		
		if (etask == cur_task && 
			tcb_arr[cur_task].runs_left > 0) {
			// runs left - continue with the current task
		}
		else {
			if (tcb_arr[cur_task].type == T_REAL_TIME) {
				tcb_arr[cur_task].runs_left = 0;
			}
			tcb_arr[etask].runs_left = tcb_arr[etask].runs_max;
		}
	}

	if (start_time > now) {
		// No real-time task is ready to run.
		// Look for a time-share task.
		
		ts_found = FALSE;
		p = ts_first;

		while (p != -1) {
			tp = &tcb_arr[p];
			if (tp->runs_left > 0) {
				  etask = p;
				  ts_found = TRUE;
				  break;
			}
			p = tp->next;
		}
		
		if (!ts_found) {
			// all time-share tasks are at zero, recharge them all, 
			// and choose one to run
			p = ts_first;
			while (p != -1) {
				tp = &tcb_arr[p];
				etask = p;
				tp->runs_left = tp->runs_max;
				p = tp->next;
			}
		}
			
		if (etask == -1) {
			// no tasks are active - no task will ever run again
			// RTFatal("no task to run") ??
			earliest_task = etask;
			Cleanup(0);
		}
			
		if (tcb_arr[etask].type == T_REAL_TIME) {
			// no time-sharing tasks, Wait and run this real-time task
			now = Wait(start_time - now);
		}
	}

	/* we've chosen the task - now switch to it */
	earliest_task = etask;
	tcb_arr[etask].start = now; //current_time(); 
	
	if (etask == cur_task) {
#ifndef ERUNTIME         
		 _tls->f_tpc += 1;  // continue with current task
#endif  
	}
	else {
		run_task( etask );
	}
#undef eu_sched
#define eu_sched (eu_rt_tls_get()->f_eu_sched)
}
