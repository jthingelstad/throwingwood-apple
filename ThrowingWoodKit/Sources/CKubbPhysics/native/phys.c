// The world's step in C (docs/NATIVE.md). phys_gen.h is made from core/*.lua by
// tools/native/emit.mjs, so there is one source for the physics: the Lua. This file carries
// a world across: it reads the Lua tables into structs, runs a whole throw (or a slice of
// one) and writes back what changed. A world it cannot carry is left alone, and the Lua
// runs it.
#include <float.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "lua.h"
#include "lauxlib.h"

typedef struct { const char *name; size_t at; char kind; } Fld;
typedef struct Ctx Ctx; typedef struct Body Body;
static void ev_onContact(Ctx *X, double t, Body *a, Body *b, double peak, double net);
static void ev_onGround(Ctx *X, double t, Body *a, double peak, double x, double y, double speed);
#include "phys_gen.h"

#define H (X->hand)
static const char *const ARR[] = { "gStamp", "gN", "gT1", "gT2", "gDig", "gBite", "gMf", "gEf", "gYf" };
static const size_t ARR_AT[] = { offsetof(Body, gStamp), offsetof(Body, gN), offsetof(Body, gT1), offsetof(Body, gT2),
	offsetof(Body, gDig), offsetof(Body, gBite), offsetof(Body, gMf), offsetof(Body, gEf), offsetof(Body, gYf) };
static const char *const PWN[] = { "S", "F", "N", "X", "Y", "Z" };
static const size_t PWN_AT[] = { offsetof(Pw, S), offsetof(Pw, F), offsetof(Pw, N), offsetof(Pw, X), offsetof(Pw, Y), offsetof(Pw, Z) };

static void lose(Ctx *X, const char *why) { if (!H.lost) { H.lost = 1; H.why = why; } }

// The names of a struct's fields, on the stack, so that a field is one raw read.
static int keys(lua_State *L, const Fld *f) {
	int base = lua_gettop(L) + 1;
	for (; f->name; f++) lua_pushstring(L, f->name);
	return base;
}
static double number(Ctx *X, lua_State *L, const char *name) {
	switch (lua_type(L, -1)) {
		case LUA_TNUMBER: return lua_tonumber(L, -1);
		case LUA_TNIL: return NIL;
		case LUA_TBOOLEAN: if (!lua_toboolean(L, -1)) return NIL; // fall through
		default: lose(X, name); return NIL;
	}
}
static void take(Ctx *X, lua_State *L, int t, int k, const Fld *f, void *to) {
	const int plain = !lua_getmetatable(L, t);   // a set made from another inherits its fields
	if (!plain) lua_pop(L, 1);
	for (; f->name; f++, k++) {
		lua_pushvalue(L, k);
		if (plain) lua_rawget(L, t); else lua_gettable(L, t);
		char *at = (char *)to + f->at;
		if (f->kind == 'n') *(double *)at = number(X, L, f->name);
		else if (f->kind == 'b') *(int *)at = lua_toboolean(L, -1);
		else if (lua_type(L, -1) == LUA_TNIL) *(int64_t *)at = NILI;
		else { int ok; *(int64_t *)at = lua_tointegerx(L, -1, &ok); if (!ok) lose(X, f->name); }
		lua_pop(L, 1);
	}
}
static void give(lua_State *L, int t, int k, const Fld *f, const void *now, void *was) {
	for (; f->name; f++, k++) {
		const char *a = (const char *)now + f->at;
		char *b = (char *)was + f->at;
		if (f->kind == 'b') {
			if (!*(const int *)a == !*(int *)b) continue;
			*(int *)b = *(const int *)a;
			lua_pushvalue(L, k);
			lua_pushboolean(L, *(const int *)a);
		} else {
			if (memcmp(a, b, 8) == 0) continue;
			memcpy(b, a, 8);
			lua_pushvalue(L, k);
			if (f->kind == 'i') { if (*(const int64_t *)a == NILI) lua_pushnil(L); else lua_pushinteger(L, *(const int64_t *)a); }
			else if (isnil(*(const double *)a)) lua_pushnil(L);
			else lua_pushnumber(L, *(const double *)a);
		}
		lua_rawset(L, t);
	}
}
// A plain list of numbers, places 1 to the end; what is past it is nil.
static int64_t takeList(Ctx *X, lua_State *L, int t, double *to, int64_t cap, const char *name) {
	int64_t n = (int64_t)lua_rawlen(L, t);
	if (n > cap) { lose(X, name); n = cap; }
	for (int64_t i = 1; i <= n; i++) { lua_rawgeti(L, t, i); to[i] = number(X, L, name); lua_pop(L, 1); }
	return n;
}
static void giveList(lua_State *L, int t, const double *now, double *was, int64_t cap) {
	for (int64_t i = 1; i <= cap; i++) if (memcmp(&now[i], &was[i], 8) != 0) {
		was[i] = now[i];
		lua_pushnumber(L, now[i]);
		lua_rawseti(L, t, i);
	}
}
static void takeRows(Ctx *X, lua_State *L, int t, Row *to, int width, int64_t cap) {
	int64_t n = (int64_t)lua_rawlen(L, t);
	if (n > cap) { lose(X, "rows"); n = cap; }
	to[0].v[0] = (double)n;
	for (int64_t i = 1; i <= n; i++) {
		lua_rawgeti(L, t, i);
		int row = lua_gettop(L);
		for (int j = 1; j <= width; j++) { lua_rawgeti(L, row, j); to[i].v[j] = number(X, L, "row"); lua_pop(L, 1); }
		lua_pop(L, 1);
	}
}
// The struct of the body whose table is on top; NULL for nil or false. Pops it.
static Body *bodyAt(Ctx *X, lua_State *L) {
	Body *b = NULL;
	if (lua_istable(L, -1)) {
		lua_getfield(L, -1, "index");
		int64_t i = lua_tointeger(L, -1);
		lua_pop(L, 1);
		if (i >= 1 && i <= H.world.n && lua_rawequal(L, -1, H.bodies + (int)i)) b = &H.body[i];
		else lose(X, "a body of another world");
	}
	lua_pop(L, 1);
	return b;
}
static int sub(lua_State *L, int t, const char *name) {   // t[name] is a table: left on the stack
	lua_getfield(L, t, name);
	if (lua_istable(L, -1)) return lua_gettop(L);
	lua_pop(L, 1);
	return 0;
}
static void once(Ctx *X, lua_State *L, int t, const Fld *f, void *to) {
	int top = lua_gettop(L);
	take(X, L, t, keys(L, f), f, to);
	lua_settop(L, top);
}
// Kings normally share a single immutable profile. Reuse the storage between
// calls, but compare table identities only within this bind, while Lua holds them.
static Row *crownEdges(Ctx *X, lua_State *L, int e) {
	const void *source = lua_topointer(L, e);
	for (int j = 0; j < H.profiles; j++) if (H.edges[j].source == source) return H.edges[j].rows;
	CrownEdges *profile = &H.edges[H.profiles++];   // at most one new profile per body
	if (!profile->rows) profile->rows = calloc(CAP_lines + 1, sizeof(Row));
	if (!profile->rows) { lose(X, "memory"); return NULL; }
	takeRows(X, L, e, profile->rows, 6, CAP_lines);
	profile->source = source;
	return profile->rows;
}
static void bindBody(Ctx *X, lua_State *L, int t, int64_t i) {
	Body *b = &H.body[i];
	int top = lua_gettop(L), s;
	take(X, L, t, H.bodyKeys, F_Body, b);
	if (b->index != i) lose(X, "index");
	b->isle = 0;   // a step's own mark; the Lua counts its islands apart
	b->ring = NULL; b->crown = NULL;
	for (int j = 0; j < 9; j++) {
		double *to = (double *)((char *)b + ARR_AT[j]);
		if (!(s = sub(L, t, ARR[j]))) { lose(X, ARR[j]); continue; }
		int64_t n = takeList(X, L, s, to, CAP_slots, ARR[j]);
		for (n++; n <= CAP_slots; n++) to[n] = NIL;
		lua_pop(L, 1);
	}
	if ((s = sub(L, t, "ring"))) { takeRows(X, L, s, H.ring[i], 4, CAP_slots); b->ring = H.ring[i]; }
	if ((s = sub(L, t, "crown"))) {
		once(X, L, s, F_Crown, &H.crown[i]);
		int e = sub(L, s, "edges");
		if (e) H.crown[i].edges = crownEdges(X, L, e); else lose(X, "edges");
		b->crown = &H.crown[i];
	}
	lua_getfield(L, t, "propBy");
	b->propBy = bodyAt(X, L);
	if ((s = sub(L, t, "pw"))) {
		lua_getfield(L, s, "n");
		int64_t n = lua_tointeger(L, -1);
		if (n > CAP_warm - 2) { lose(X, "pw"); n = 0; }
		b->pw.n = n;
		for (int j = 0; j < 6; j++) {
			double *to = (double *)((char *)&b->pw + PWN_AT[j]);
			int l = sub(L, s, PWN[j]);
			for (int64_t q = 1; q <= n + 1; q++) { lua_rawgeti(L, l, q); to[q] = number(X, L, PWN[j]); lua_pop(L, 1); }
			for (int64_t q = n + 2; q <= CAP_warm; q++) to[q] = NIL;
		}
		int l = sub(L, s, "B");
		memset(b->pw.B, 0, sizeof b->pw.B);
		for (int64_t q = 1; q <= n; q++) { lua_rawgeti(L, l, q); b->pw.B[q] = bodyAt(X, L); }
	} else lose(X, "pw");
	lua_settop(L, top);
}
static void pushBody(Ctx *X, lua_State *L, const Body *b, int no) {
	if (b) lua_pushvalue(L, H.bodies + (int)(b - H.body));
	else if (no) lua_pushboolean(L, 0);
	else lua_pushnil(L);
}
static void giveBody(Ctx *X, lua_State *L, const Body *b) {
	int64_t i = b->index;
	Body *w = &H.was[i];
	w->isle = b->isle;
	int t = H.bodies + (int)i, top = lua_gettop(L), s;
	give(L, t, H.bodyKeys, F_Body, b, w);
	if (b->propBy != w->propBy) { pushBody(X, L, b->propBy, 1); lua_setfield(L, t, "propBy"); w->propBy = b->propBy; }
	for (int j = 0; j < 9; j++) {
		const double *a = (const double *)((char *)b + ARR_AT[j]);
		double *o = (double *)((char *)w + ARR_AT[j]);
		if (memcmp(a, o, sizeof b->gN) == 0) continue;
		s = sub(L, t, ARR[j]);
		giveList(L, s, a, o, CAP_slots);
		lua_pop(L, 1);
	}
	if (memcmp(&b->pw, &w->pw, sizeof b->pw) != 0) {
		s = sub(L, t, "pw");
		if (b->pw.n != w->pw.n) { lua_pushinteger(L, b->pw.n); lua_setfield(L, s, "n"); w->pw.n = b->pw.n; }
		for (int j = 0; j < 6; j++) {
			int l = sub(L, s, PWN[j]);
			giveList(L, l, (const double *)((char *)&b->pw + PWN_AT[j]), (double *)((char *)&w->pw + PWN_AT[j]), CAP_warm);
			lua_pop(L, 1);
		}
		int l = sub(L, s, "B");
		for (int64_t q = 1; q <= CAP_warm; q++) if (b->pw.B[q] != w->pw.B[q]) {
			pushBody(X, L, b->pw.B[q], 1);
			lua_rawseti(L, l, q);
			w->pw.B[q] = b->pw.B[q];
		}
	}
	lua_settop(L, top);
}

// ---- a world
// The arguments every call starts with: the world, the three tunes, the epoch, loneFlight.
enum { A_W = 1, A_WT, A_BT, A_CT, A_EPOCH, A_LONE, A_REST };
static const Note SEEN = { 0 };

static int bind(Ctx *X, lua_State *L) {
	World *w = &H.world;
	int s;
	X->fault = 0; H.lost = 0; H.why = NULL; H.profiles = H.pending = 0;
	luaL_checkstack(L, 400 + CAP_bodies * 2, "the physics");
	lua_getfield(L, A_W, "n");
	int64_t n = lua_tointeger(L, -1);
	lua_pop(L, 1);
	if (n < 1 || n > CAP_bodies) { lose(X, "bodies"); return 0; }
	once(X, L, A_W, F_World, w);
	once(X, L, A_WT, F_WTune, &X->world_tune);
	once(X, L, A_BT, F_BTune, &X->body_tune);
	once(X, L, A_CT, F_CTune, &X->collide_tune);
	X->world_epoch = lua_tointeger(L, A_EPOCH);
	X->world_loneFlight = lua_toboolean(L, A_LONE);
	if ((s = sub(L, A_W, "surface"))) {
		int u;
		once(X, L, s, F_Surf, &H.surf);
		H.surf.texture = NULL; H.surf.field = NULL;
		if ((u = sub(L, s, "texture"))) { once(X, L, u, F_Tex, &H.texture); H.surf.texture = &H.texture; }
		if ((u = sub(L, s, "field"))) { once(X, L, u, F_Tex, &H.field); H.surf.field = &H.field; }
		w->surface = &H.surf;
	} else lose(X, "surface");
	w->law = NULL; w->special = NULL; w->blast = NULL; w->patches = NULL;
	if ((s = sub(L, A_W, "law"))) { once(X, L, s, F_Law, &H.law); w->law = &H.law; }
	if ((s = sub(L, A_W, "special"))) {
		H.special.blast = NULL;
		if ((s = sub(L, s, "blast"))) { once(X, L, s, F_Blast, &H.charge); H.special.blast = &H.charge; }
		w->special = &H.special;
	}
	if ((s = sub(L, A_W, "blast"))) { once(X, L, s, F_Blast, &H.blast); w->blast = &H.blast; }
	if ((s = sub(L, A_W, "patches"))) {
		lua_getfield(L, s, "flip");
		H.view.flip = lua_toboolean(L, -1);
		int g = sub(L, s, "G"), a = g ? sub(L, g, "HARD") : 0;
		if (!a) lose(X, "patches");
		else if (H.grid != lua_topointer(L, a)) {   // held, so that the address is only ever this pitch's
			takeList(X, L, a, H.view.HARD, GRID_X * GRID_Y, "HARD");
			int b = sub(L, g, "THICK");
			if (b) takeList(X, L, b, H.view.THICK, GRID_X * GRID_Y, "THICK"); else lose(X, "THICK");
			luaL_unref(L, LUA_REGISTRYINDEX, H.gridRef);
			lua_pushvalue(L, a);
			H.gridRef = luaL_ref(L, LUA_REGISTRYINDEX);
			H.grid = H.lost ? NULL : lua_topointer(L, a);
		}
		w->patches = &H.view;
	}
	lua_settop(L, A_REST + 8);
	s = sub(L, A_W, "bodies");
	H.bodies = s;
	for (int64_t i = 1; i <= n; i++) { lua_rawgeti(L, s, i); if (!lua_istable(L, -1)) { lose(X, "bodies"); return 0; } }
	H.bodyKeys = keys(L, F_Body);
	for (int64_t i = 1; i <= n; i++) { w->bodies[i] = &H.body[i]; bindBody(X, L, H.bodies + (int)i, i); }
	lua_getfield(L, A_W, "projectile"); w->projectile = bodyAt(X, L);
	lua_getfield(L, A_W, "shield"); w->shield = bodyAt(X, L);
	lua_getfield(L, A_W, "lone"); w->lone = bodyAt(X, L);
	static const char *const NOTES[] = { "firstContact", "firstHit", "shieldHit" };
	Note **at[] = { &w->firstContact, &w->firstHit, &w->shieldHit };
	for (int i = 0; i < 3; i++) { lua_getfield(L, A_W, NOTES[i]); *at[i] = lua_toboolean(L, -1) ? (Note *)&SEEN : NULL; lua_pop(L, 1); }
	if (H.lost) return 0;
	H.worldWas = *w;
	memcpy(&H.was[1], &H.body[1], (size_t)n * sizeof(Body));
	return 1;
}
static void note(lua_State *L, const char *name, const Note *n) {
	lua_createtable(L, 0, 5);
	lua_pushnumber(L, n->t); lua_setfield(L, -2, "t");
	lua_pushnumber(L, n->x); lua_setfield(L, -2, "x");
	lua_pushnumber(L, n->y); lua_setfield(L, -2, "y");
	lua_pushnumber(L, n->z); lua_setfield(L, -2, "z");
	lua_pushvalue(L, -1);
	lua_setfield(L, A_W, name);
}
static void idOf(Ctx *X, lua_State *L, const Body *b) {
	if (!b) { lua_pushliteral(L, "ground"); return; }
	pushBody(X, L, b, 0);
	lua_getfield(L, -1, "id");
	lua_remove(L, -2);
}
static void unbind(Ctx *X, lua_State *L) {
	World *w = &H.world, *o = &H.worldWas;
	int top = lua_gettop(L);
	for (int64_t i = 1; i <= w->n; i++) giveBody(X, L, &H.body[i]);
	give(L, A_W, keys(L, F_World), F_World, w, o);
	if (w->lone != o->lone) { pushBody(X, L, w->lone, 1); lua_setfield(L, A_W, "lone"); }
	if (w->firstContact != o->firstContact) { note(L, "firstContact", w->firstContact); idOf(X, L, H.firstWith); lua_setfield(L, -2, "with"); }
	// one touch that is the first of both is one record, as it is in the Lua
	if (w->firstHit != o->firstHit) {
		if (w->firstContact != o->firstContact && H.first.t == H.hit.t && H.firstWith == H.hitWith && H.first.x == H.hit.x && H.first.y == H.hit.y) {
			lua_getfield(L, A_W, "firstContact"); lua_setfield(L, A_W, "firstHit");
		} else { note(L, "firstHit", w->firstHit); idOf(X, L, H.hitWith); lua_setfield(L, -2, "with"); }
	}
	if (w->shieldHit != o->shieldHit) { note(L, "shieldHit", w->shieldHit); idOf(X, L, w->shield); lua_setfield(L, -2, "id"); }
	if (w->blast != o->blast) {
		lua_createtable(L, 0, 4);
		lua_pushnumber(L, w->blast->t); lua_setfield(L, -2, "t");
		lua_pushnumber(L, w->blast->x); lua_setfield(L, -2, "x");
		lua_pushnumber(L, w->blast->y); lua_setfield(L, -2, "y");
		lua_pushnumber(L, w->blast->r); lua_setfield(L, -2, "r");
		lua_setfield(L, A_W, "blast");
	}
	lua_settop(L, top);
}

// A listener hears of a touch as it happens, with the two pieces as they are at that instant.
static void call(Ctx *X, lua_State *L, int args, int results) {
	if (lua_pcall(L, args, results, 0) != LUA_OK) { H.busy = 0; lua_error(L); }
}
// Only a completed step may call out. If the queue fills, take the same
// fallback as a full contact table, before any listener has heard this step.
static Impact *remember(Ctx *X, double t, Body *a, Body *b, double peak, int ground) {
	if (X->fault) return NULL;
	if (H.pending == H.room) {
		// m36-sand-off-B-near-stacking reaches 70 in one step. Keep the queue below 1 MiB.
		const int limit = 96;
		if (H.room == limit) { X->fault = 1; return NULL; }
		int room = H.room ? 2 * H.room : 4;
		if (room > limit) room = limit;
		Impact *more = realloc(H.impacts, room * sizeof(Impact));
		if (!more) { X->fault = 1; return NULL; }
		H.impacts = more; H.room = room;
	}
	Impact *e = &H.impacts[H.pending++];
	e->t = t; e->peak = peak; e->ground = ground;
	e->a = *a; e->pair = b != NULL;
	if (b) e->b = *b;
	return e;
}
static void ev_onContact(Ctx *X, double t, Body *a, Body *b, double peak, double net) {
	if (!b && H.skipLanding) return;
	Impact *e = remember(X, t, a, b, peak, 0);
	if (e) e->net = net;
}
static void ev_onGround(Ctx *X, double t, Body *a, double peak, double x, double y, double speed) {
	Impact *e = remember(X, t, a, NULL, peak, 1);
	if (e) { e->x = x; e->y = y; e->speed = speed; }
}
static void deliver(Ctx *X, lua_State *L) {
	for (int j = 0; j < H.pending; j++) {
		const Impact *e = &H.impacts[j];
		giveBody(X, L, &e->a);
		if (e->pair) giveBody(X, L, &e->b);
		lua_getfield(L, A_W, e->ground ? "onGround" : "onContact");
		lua_pushnumber(L, e->t);
		lua_pushvalue(L, H.bodies + (int)e->a.index);
		if (e->ground) {
			lua_pushnumber(L, e->peak); lua_pushnumber(L, e->x); lua_pushnumber(L, e->y); lua_pushnumber(L, e->speed);
			call(X, L, 6, 0);
		} else {
			if (e->pair) lua_pushvalue(L, H.bodies + (int)e->b.index); else lua_pushnil(L);
			lua_pushnumber(L, e->peak); lua_pushnumber(L, e->net);
			call(X, L, 5, 0);
		}
	}
}

enum { MOVING, REST, DEADLINE };
#define EPSILON 1e-9
static int completion(Ctx *X, World *w) {
	for (;;) {
		int ends = !world_hasAwakeBody(X, w) ? REST : w->time >= world_timeLimit(X, w) - EPSILON ? DEADLINE : MOVING;
		if (!(ends && w->special && w->special->blast && !w->blast && w->projectile)) return ends;
		world_setOff(X, w);
	}
}
// A step that runs out of room is dropped: the world goes back to where it was last kept, and the
// Lua carries on from there. Keeping it costs as much as a step, so that is done at the start of
// a call and then before each step of a crowded world: a crowd builds up over many steps, and one
// that did not would only be played again from further back.
// Never roll back across a delivered callback.
// contacts counts touches across substeps. The record capacity is per substep.
static int checkpoint(Ctx *X, int64_t n) { return !n || H.pending || H.world.contacts > 128; }

// Only the listener that opted out can skip projectile-only contacts.
// Read its choice after the previous step committed, also across slices.
static int skipLanding(lua_State *L) {
	lua_getfield(L, A_W, "skipLandingFor");
	int skip = lua_isfunction(L, -1);
	if (skip) {
		lua_getfield(L, A_W, "onContact");
		skip = lua_rawequal(L, -1, -2);
		lua_pop(L, 1);
	}
	lua_pop(L, 1);
	return skip;
}

static int step(Ctx *X, lua_State *L) {
	H.pending = 0;
	H.skipLanding = H.world.onContact && skipLanding(L);
	world_step(X, &H.world);
	if (X->fault) return 0;
	if (H.pending) deliver(X, L);
	return 1;
}
static void keep(Ctx *X) {
	H.good.world = H.world; memcpy(&H.good.body[1], &H.body[1], (size_t)H.world.n * sizeof(Body));
	H.good.first = H.first; H.good.hit = H.hit; H.good.shield = H.shield;
	H.good.firstWith = H.firstWith; H.good.hitWith = H.hitWith; H.good.blast = H.blast; H.good.epoch = X->world_epoch;
}
static void goBack(Ctx *X) {
	H.world = H.good.world; memcpy(&H.body[1], &H.good.body[1], (size_t)H.world.n * sizeof(Body));
	H.first = H.good.first; H.hit = H.good.hit; H.shield = H.good.shield;
	H.firstWith = H.good.firstWith; H.hitWith = H.good.hitWith; H.blast = H.good.blast; X->world_epoch = H.good.epoch;
}
static Ctx *start(lua_State *L) {
	Ctx **p = lua_touserdata(L, lua_upvalueindex(1));
	if (!*p) {
		Ctx *X = *p = calloc(1, sizeof(Ctx));
		if (!X) return NULL;
		for (int i = 0; i <= CAP_contacts; i++) {
			H.rec[i].rimFeedback = NIL;
			for (int k = 0; k <= 84; k++) H.rec[i].v[k] = NIL;
			X->world_REC[i] = &H.rec[i];
			X->world_cuts[i] = NIL;
		}
		H.gridRef = LUA_NOREF;
		ctx_init(X);
		for (int k = 0; k < 8; k++) {
			double c = cos((double)k * 3.141592653589793 / 4), s = sin((double)k * 3.141592653589793 / 4);
			if (k % 2 == 0) { c = X->collide_RIMC_4[k / 2 + 1]; s = X->collide_RIMS_4[k / 2 + 1]; }
			X->collide_RIMC_8[k + 1] = c; X->collide_RIMS_8[k + 1] = s;
		}
		X->collide_halfSector_4 = cos(3.141592653589793 / 4);
		X->collide_halfSector_8 = cos(3.141592653589793 / 8);
	}
	return *p;
}
static int refused(lua_State *L, Ctx *X) {
	lua_pushnil(L);
	lua_pushstring(L, !X ? "memory" : H.busy ? "busy" : H.why ? H.why : "room");
	return 2;
}

// run(w, tunes.., epoch, loneFlight, stop, seconds): world.run. Gives the epoch, and
// whether it ran out of room with some of the run left for the Lua.
static int l_run(lua_State *L) {
	Ctx *X = start(L);
	double stop = lua_tonumber(L, A_REST);
	int seconds = lua_toboolean(L, A_REST + 1);
	if (!X || H.busy || !bind(X, L)) return refused(L, X);
	World *w = &H.world;
	int64_t n = 0;
	H.busy = 1;
	int64_t kept = 0;
	while (!completion(X, w) && (w->time < stop - EPSILON || (w->blast && !seconds))) {
		if (checkpoint(X, n)) { keep(X); kept = n; }
		if (!step(X, L)) break;
		n++;
	}
	H.busy = 0;
	if (X->fault) { goBack(X); n = kept; }
	unbind(X, L);
	lua_pushinteger(L, X->world_epoch);
	lua_pushinteger(L, n);
	lua_pushboolean(L, X->fault);
	return 3;
}

// advance(w, tunes.., epoch, loneFlight, pb, want, until, clock, start): playback.advance's loop.
// Gives the epoch, the steps taken and whether it ran out of room.
static int l_advance(lua_State *L) {
	enum { A_PB = A_REST, A_WANT, A_UNTIL, A_CLOCK, A_START };
	Ctx *X = start(L);
	if (!X || H.busy) return refused(L, X);
	double last = luaL_checknumber(L, A_START);
	double want = lua_tonumber(L, A_WANT), stop = lua_tonumber(L, A_UNTIL);
	if (!bind(X, L)) return refused(L, X);
	World *w = &H.world;
	const int64_t nb = w->n;
	struct { int64_t begun[CAP_bodies + 1], frames, calm, n, awakeMax, contactsMax; } at, good;
	int64_t *begun = at.begun;
	at.n = 0;
#define PB(name, to) lua_getfield(L, A_PB, name); to; lua_pop(L, 1)
	double frameDt, l2, a2;
	PB("frames", at.frames = lua_tointeger(L, -1));
	PB("calmFrom", at.calm = lua_isnil(L, -1) ? -1 : lua_tointeger(L, -1));
	PB("awakeMax", at.awakeMax = lua_tointeger(L, -1));
	PB("contactsMax", at.contactsMax = lua_tointeger(L, -1));
	PB("frameDt", frameDt = lua_tonumber(L, -1));
	PB("calmLin2", l2 = lua_tonumber(L, -1));
	PB("calmAng2", a2 = lua_tonumber(L, -1));
	int rec = sub(L, A_PB, "rec"), data = lua_gettop(L);
	for (int64_t i = 1; i <= nb; i++) {
		lua_rawgeti(L, rec, i);
		if (!lua_istable(L, -1)) { lose(X, "rec"); return refused(L, X); }
		lua_getfield(L, -1, "start"); begun[i] = lua_tointeger(L, -1); lua_pop(L, 1);
		lua_getfield(L, -1, "data"); lua_remove(L, -2);
	}
	int64_t was[CAP_bodies + 1];
	memcpy(was, begun, sizeof was);
	good = at;
	const double dt = X->world_tune.dt;
	int ends = MOVING;
	H.busy = 1;
	while ((double)at.frames < want) {
		if (checkpoint(X, at.n)) { keep(X); good = at; }
		if (!step(X, L)) {
			goBack(X);
			// Pose arrays live in Lua. Remove the uncommitted suffix, including
			// every sample of a piece first woken after the checkpoint.
			for (int64_t i = 1; i <= nb; i++) {
				if (begun[i] < 0) continue;
				int t = data + (int)i;
				int64_t keep = good.begun[i] < 0 ? 0 : (good.frames - good.begun[i] + 1) * 7;
				for (int64_t k = (int64_t)lua_rawlen(L, t); k > keep; k--) {
					lua_pushnil(L);
					lua_rawseti(L, t, k);
				}
			}
			// A short slice may end before Lua reaches the failed step.
			lua_pushinteger(L, w->steps + (at.n - good.n) + 1);
			lua_setfield(L, A_PB, "luaUntil");
			at = good;
			break;
		}
		at.n++;
		if (w->awakeCount > at.awakeMax) at.awakeMax = w->awakeCount;
		if (w->contacts > at.contactsMax) at.contactsMax = w->contacts;
		ends = completion(X, w);
		for (int over = ends != MOVING;;) {
			if (w->time + dt * 0.5 >= (double)(at.frames + 1) * frameDt) ; else if (over) over = 0; else break;
			at.frames++;
			int still = 1;
			for (int64_t i = 1; i <= nb; i++) {
				const Body *b = &H.body[i];
				if (begun[i] < 0 && b->everAwake) begun[i] = at.frames;
				if (begun[i] < 0) continue;
				const double v[7] = { b->x, b->y, b->z, b->qw, b->qx, b->qy, b->qz };
				const int64_t k = (at.frames - begun[i]) * 7;
				for (int j = 0; j < 7; j++) { lua_pushnumber(L, v[j]); lua_rawseti(L, data + (int)i, k + j + 1); }
				if (still && b->awake && (b->vx * b->vx + b->vy * b->vy + b->vz * b->vz > l2
					|| b->wx * b->wx + b->wy * b->wy + b->wz * b->wz > a2)) still = 0;
			}
			if (!still) at.calm = -1; else if (at.calm < 0) at.calm = at.frames;
			if (ends && !over) break;
		}
		if (ends) break;
		lua_pushvalue(L, A_CLOCK);
		call(X, L, 0, 1);
		double now = lua_tonumber(L, -1);
		lua_pop(L, 1);
		if (now + (now - last) * 0.5 >= stop) break;
		last = now;
	}
	H.busy = 0;
	unbind(X, L);
	for (int64_t i = 1; i <= nb; i++) if (begun[i] != was[i]) {
		lua_rawgeti(L, rec, i); lua_pushinteger(L, begun[i]); lua_setfield(L, -2, "start"); lua_pop(L, 1);
	}
	lua_pushinteger(L, at.frames); lua_setfield(L, A_PB, "frames");
	if (at.calm < 0) lua_pushnil(L); else lua_pushinteger(L, at.calm);
	lua_setfield(L, A_PB, "calmFrom");
	lua_pushinteger(L, at.awakeMax); lua_setfield(L, A_PB, "awakeMax");
	lua_pushinteger(L, at.contactsMax); lua_setfield(L, A_PB, "contactsMax");
	if (ends) {
		lua_pushstring(L, ends == REST ? "rest" : "deadline"); lua_setfield(L, A_PB, "completion");
		lua_pushboolean(L, 1); lua_setfield(L, A_PB, "done");
	}
	lua_pushinteger(L, X->world_epoch);
	lua_pushinteger(L, at.n);
	lua_pushboolean(L, X->fault);
	return 3;
}
static int l_free(lua_State *L) {
	Ctx **p = lua_touserdata(L, 1);
	Ctx *X = *p;
	if (X) {
		for (int i = 0; i < CAP_bodies; i++) free(H.edges[i].rows);
		free(H.impacts);
		free(X); *p = NULL;
	}
	return 0;
}

// session/fnv.lua over the same bytes, including embedded zeroes.
static int l_fnv(lua_State *L) {
	size_t n;
	luaL_checktype(L, 1, LUA_TSTRING);
	const unsigned char *text = (const unsigned char *)lua_tolstring(L, 1, &n);
	uint32_t h = 0x811c9dc5u;
	for (size_t i = 0; i < n; i++) h = (h ^ text[i]) * 0x01000193u;
	char out[8];
	for (int i = 7; i >= 0; i--, h >>= 4) out[i] = "0123456789abcdef"[h & 15];
	lua_pushlstring(L, out, sizeof out);
	return 1;
}

// Puts the table `kubbPhysics` in the globals: call it before the engine is loaded.
int kubb_physics_open(lua_State *L) {
	static const luaL_Reg FNS[] = { { "run", l_run }, { "advance", l_advance }, { "fnv", l_fnv }, { NULL, NULL } };
	lua_newtable(L);
	*(Ctx **)lua_newuserdatauv(L, sizeof(Ctx *), 0) = NULL;
	lua_newtable(L);
	lua_pushcfunction(L, l_free);
	lua_setfield(L, -2, "__gc");
	lua_setmetatable(L, -2);
	luaL_setfuncs(L, FNS, 1);
	lua_pushvalue(L, -1);
	lua_setglobal(L, "kubbPhysics");
	return 1;
}

// The same as a module for a desktop Lua (`make native`): LUA_INIT='require "kubbphys"'.
int luaopen_kubbphys(lua_State *L) { return kubb_physics_open(L); }
