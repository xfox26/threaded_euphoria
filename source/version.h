#ifndef VERSION_H_

/* The following files all must be
 * changed when changing the patch version,
 * minor version or major version:
 * 1. /source/version.h
 * 2. /source/version_info.rc
 * 3. /tests/t_condcmp.e
 * 4. /tests/t_euphoria_info.e
 * 5. /docs/refman_2.txt (Euphoria MT Version Definitions)
 * 6. /docs/release/ (Release notes)
 * 7. /docs/manual.af (title + release notes)
 * 8. /docs/offline-template.html (footer version)
 * 9. /tools/build_bundle_docs.py (footer version)
*/

#define MAJ_VER 1
#define MIN_VER 0
#define PAT_VER 0

#ifndef EREL_TYPE
#  define REL_TYPE "development"
#else
#  if EREL_TYPE == 1
#    define REL_TYPE ""
#  else
#    define XSTR( S ) STR( S )
#    define STR( S ) #S
#    define REL_TYPE XSTR( EREL_TYPE )
#  endif
#endif

#endif
