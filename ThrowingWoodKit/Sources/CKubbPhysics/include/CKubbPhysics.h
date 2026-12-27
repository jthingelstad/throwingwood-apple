/* The newest engine's physics in C (../native, kubb-engine docs/NATIVE.md). */
#ifndef CKUBBPHYSICS_H
#define CKUBBPHYSICS_H

struct lua_State;

/* Leaves the module on the global kubbPhysics, where the engine takes it as it loads, and
 * its table on the stack: pop one. */
int kubb_physics_open(struct lua_State *L);

#endif
