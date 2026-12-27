#ifndef CBN_STUB_XPC_XPC_H
#define CBN_STUB_XPC_XPC_H

/* Minimal stub for iPhoneOS SDKs that omit <xpc/xpc.h>.
 * Only declares the subset used by Vendor/WQAccess/WQAccess.m.
 * Symbols are provided by libxpc (re-exported by libSystem.B.dylib).
 */
typedef void *xpc_object_t;
typedef const struct _xpc_type_s *xpc_type_t;
typedef const void *xpc_type_t;

#ifdef __cplusplus
extern "C" {
#endif

xpc_object_t xpc_string_create(const char *string);

#ifdef __cplusplus
}
#endif

#endif /* CBN_STUB_XPC_XPC_H */
