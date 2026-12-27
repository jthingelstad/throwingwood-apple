// What the generated structs lean on: the pitch's material as the C reads it, and the
// memory the hand-written parts keep in the context.
#define GRID_X 29
#define GRID_Y 61
struct View { int flip; double HARD[GRID_X * GRID_Y + 1], THICK[GRID_X * GRID_Y + 1]; };
typedef struct { Rec **v; int64_t n; } Group;
typedef struct lua_State lua_State;
typedef struct {
	Rec rec[CAP_contacts + 1];
	Rec *pool[2 * CAP_contacts + 2];
	Group group[CAP_bodies + 1];
	Note first, hit, shield;      // the records made in C, read back when a call ends
	Body *firstWith, *hitWith;    // NULL: the ground
	Blast blast;
	int busy, lost;               // running; a value of a kind the C does not know
	const char *why;
	const void *grid; int gridRef;   // the pitch whose material is in `view`
	View view;
	World world, worldWas;
	Body body[CAP_bodies + 1], was[CAP_bodies + 1];
	Crown crown[CAP_bodies + 1];
	Row ring[CAP_bodies + 1][CAP_slots + 1], edges[CAP_bodies + 1][CAP_lines + 1];
	Surf surf; Tex texture, field; Law law; Special special; Blast charge;
	struct { World world; Body body[CAP_bodies + 1]; Note first, hit, shield; Body *firstWith, *hitWith; Blast blast; int64_t epoch; } good;   // where a step that runs out of room goes back to
	int bodyKeys, bodies;         // where the listeners' tables are on the stack
	lua_State *L;                 // for the listeners (w.onContact, w.onGround)
} HandCtx;
