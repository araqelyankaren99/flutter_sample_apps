// Intentionally empty.
//
// This C target exists only so Swift Package Manager exposes the system
// SQLite library to common-mobile under a private module name (`CSQLite`,
// from include/CSQLite.h). All the real declarations come from the system
// <sqlite3.h>; there is no code to compile here. SPM requires a C target
// to have at least one source file, so this file satisfies that.
