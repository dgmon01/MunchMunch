#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace godot {

// MunchCore: a small probe class that shows the add-on has loaded.
class MunchCore : public RefCounted {
	GDCLASS(MunchCore, RefCounted)

protected:
	static void _bind_methods();

public:
	int64_t ping() const { return 42; }
	String build_info() const;
};

} // namespace godot
