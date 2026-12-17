#ifndef BE_SYMTAB_H
#define BE_SYMTAB_H

#include "symtab.h"
#include "be_os_thread.h"
#include "be_tls.h"
#include <stdint.h>

/* TopLevelSub, e_routine, e_cleanup, e_routine_next live in be_tls.h */
symtab_ptr Locate(intptr_t *pc);
symtab_ptr RTLookup(char *name, int file, intptr_t *pc, symtab_ptr routine, int stlen, unsigned long current_line);
int FindLine(intptr_t *pc, symtab_ptr proc);
int RoutineId(symtab_ptr current_sub, object name, int file_no);
int PrivateName(char *name, symtab_ptr proc);
int ValidPrivate(symtab_ptr sym, symtab_ptr proc);
void eu_symtab_init_worker(const intptr_t *indices, intptr_t count);
void eu_symtab_sync_routines(void);
void eu_symtab_cleanup_worker(void);

#endif
