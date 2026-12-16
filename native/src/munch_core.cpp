#include "munch_core.h"

using namespace godot;

void MunchCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("ping"), &MunchCore::ping);
	ClassDB::bind_method(D_METHOD("build_info"), &MunchCore::build_info);
}

String MunchCore::build_info() const {
#if defined(__aarch64__)
	const char *arch = "arm64";
#elif defined(__x86_64__) || defined(_M_X64)
	const char *arch = "x86_64";
#else
	const char *arch = "other";
#endif
	return String("MunchCore ") + arch;
}
