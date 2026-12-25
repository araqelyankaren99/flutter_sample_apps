#ifndef COMMONMOBILE_CSQLITE_H
#define COMMONMOBILE_CSQLITE_H

// Private SQLite shim for common-mobile.
//
// common-mobile needs the system SQLite library, but importing the system
// `SQLite3` clang module directly (`import SQLite3`) forces Clang to build
// that module — which also pulls in `sqlite3ext.h` and, in consumer apps
// that use CocoaPods `use_modular_headers!` together with SQLCipher,
// collides with SQLCipher's vendored `sqlite3.h` ("unknown type name
// 'sqlite3_context'", "failed to emit precompiled module 'SQLite3'").
//
// By exposing the system `sqlite3.h` under our own module name (`CSQLite`)
// we never trigger building the system `SQLite3` module, and we only pull
// in `sqlite3.h` — never `sqlite3ext.h`. Runtime behaviour is identical;
// this is purely build-level isolation. The library itself is still the
// system libsqlite3 (linked via Package.swift).

#include <sqlite3.h>

#endif /* COMMONMOBILE_CSQLITE_H */
