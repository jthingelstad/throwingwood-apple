// The few functions of the step that make tables or call out, written by hand.
static struct R_ground_stuff ground_stuff(Ctx *restrict X, View *V, double x, double y) {
	(void)X;
	if (V->flip) { x = -x; y = 8 - y; }
	double gx = (x - -3.5) / 0.25, gy = (y - -3.5) / 0.25;
	if (gx < 0) gx = 0; else if (gx > GRID_X - 1) gx = GRID_X - 1;
	if (gy < 0) gy = 0; else if (gy > GRID_Y - 1) gy = GRID_Y - 1;
	int64_t ix = (int64_t)floor(gx), iy = (int64_t)floor(gy);
	if (ix > GRID_X - 2) ix = GRID_X - 2;
	if (iy > GRID_Y - 2) iy = GRID_Y - 2;
	const double u = gx - (double)ix, v = gy - (double)iy;
	const int64_t k = iy * GRID_X + ix + 1, k2 = k + 1, k3 = k + GRID_X, k4 = k + GRID_X + 1;
	const double a = (1 - u) * (1 - v), b = u * (1 - v), c = (1 - u) * v, d = u * v;
	const double *A = V->HARD, *T = V->THICK;
	return (struct R_ground_stuff){ a * A[k] + b * A[k2] + c * A[k3] + d * A[k4], a * T[k] + b * T[k2] + c * T[k3] + d * T[k4] };
}
static void world_manifoldFrame(Ctx *restrict X, Body *b) { (void)X; b->manifoldFrame = *(Frame *)b; }
static void world_noteContact(Ctx *restrict X, World *w, Body *b, Body *other, double px, double py, double pz) {
	(void)b;
	Note n = { .t = w->time, .x = px, .y = py, .z = pz };
	if (!w->firstContact) { X->hand.first = n; X->hand.firstWith = other; w->firstContact = &X->hand.first; }
	if (other && !w->firstHit) { X->hand.hit = n; X->hand.hitWith = other; w->firstHit = &X->hand.hit; }
}
static void note_shield(Ctx *restrict X, World *w, double x, double y, double z) {
	X->hand.shield = (Note){ .t = w->time, .x = x, .y = y, .z = z };
	w->shieldHit = &X->hand.shield;
}
static int64_t world_contactGroups_prepare(Ctx *restrict X, int64_t n) {
	Rec **R = X->world_REC;
	Group *g = X->hand.group;
	if (X->fault) return 0;   // more contacts than there are records: the step is dropped
	for (int64_t i = 1; i <= n; i++) { R[i]->a->solveGroup = 0; if (R[i]->b) R[i]->b->solveGroup = 0; }
	int64_t count = 0;
	for (int64_t i = 1; i <= n; i++) {
		Body *a = R[i]->a;
		if (a->solveGroup != 0) continue;
		if (count >= CAP_bodies) { X->fault = 1; return 0; }
		g[++count].n = 0;
		a->solveGroup = count;
		for (int grew = 1; grew;) {
			grew = 0;
			for (int64_t j = 1; j <= n; j++) {
				Body *x = R[j]->a, *y = R[j]->b;
				if (y && x->solveGroup != y->solveGroup && (x->solveGroup == count || y->solveGroup == count)) {
					x->solveGroup = y->solveGroup = count;
					grew = 1;
				}
			}
		}
	}
	for (int64_t i = 1; i <= n; i++) g[R[i]->a->solveGroup].n++;
	Rec **at = X->hand.pool;
	for (int64_t i = 1; i <= count; i++) { g[i].v = at; at += g[i].n + 1; g[i].n = 0; }
	for (int64_t i = 1; i <= n; i++) { Group *k = &g[R[i]->a->solveGroup]; k->v[++k->n] = R[i]; }
	return count;
}
static void world_contactGroups_solve(Ctx *restrict X, int64_t tk, int64_t count, int64_t least, WTune *t) {
	const double limit = dmax((double)least, t->contactIterations);
	for (int64_t i = 1; i <= count; i++) {
		Group *g = &X->hand.group[i];
		for (int64_t pass = 1; (double)pass <= limit; pass++) {
			const double change = world_solve(X, tk, g->v, g->n);
			if (pass >= least && change < t->restitutionTol) break;
		}
	}
}
// A piece pushed by the blast (world.setOff), at the end of the throw that carries it.
static void world_setOff(Ctx *restrict X, World *w) {
	Blast *s = w->special->blast;
	Body *p = w->projectile;
	X->hand.blast = (Blast){ .t = w->time, .x = p->x, .y = p->y, .r = s->r };
	w->blast = &X->hand.blast;
	for (int64_t i = 1; i <= w->n; i++) {
		Body *b = w->bodies[i];
		if (b == p || b->stat) continue;
		const double dx = b->x - p->x, dy = b->y - p->y, dz = b->z;
		const double flat = sqrt(dx * dx + dy * dy);
		if (flat < s->r) {
			const double d = sqrt(flat * flat + dz * dz);
			const double v = s->push * (1 - flat / s->r) * b->im / dmax(d, 1e-6);
			world_wake(X, b);
			const double vx = b->vx + v * dx, vy = b->vy + v * dy, vz = b->vz + v * dz;
			b->vx = vx; b->vy = vy; b->vz = vz;
			b->touched = 1;
		}
	}
}
