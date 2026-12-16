#include "register_types.h"
#include "munch_core.h"
#include "munch_sim.h"
#include "munch_mesh.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

void initialize_munchcore(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(MunchCore);
	GDREGISTER_CLASS(MunchSim);
	GDREGISTER_CLASS(MunchMesh);
}

void uninitialize_munchcore(ModuleInitializationLevel p_level) {
}

extern "C" {
GDExtensionBool GDE_EXPORT munchcore_init(GDExtensionInterfaceGetProcAddress p_get_proc_address, const GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_munchcore);
	init_obj.register_terminator(uninitialize_munchcore);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
