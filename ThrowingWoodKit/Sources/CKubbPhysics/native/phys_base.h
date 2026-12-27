// Lua's arithmetic, in C. Each of these gives what Lua 5.4 gives for the same numbers,
// to the last bit (docs/DETERMINISM.md).
#define NILBITS UINT64_C(0x7ff8000000c0bb00)
#define NILI INT64_MIN
static inline double nil_(void) { union { uint64_t u; double d; } x = { NILBITS }; return x.d; }
#define NIL nil_()
static inline int isnil(double v) { union { double d; uint64_t u; } x = { v }; return x.u == NILBITS; }
static inline int same(double a, double b) { return a == b || (isnil(a) && isnil(b)); }
static inline double sq(double v) { return v * v; }
static inline double dmax(double a, double b) { return a < b ? b : a; }
static inline double dmin(double a, double b) { return b < a ? b : a; }
static inline int64_t imax(int64_t a, int64_t b) { return a < b ? b : a; }
static inline int64_t imin(int64_t a, int64_t b) { return b < a ? b : a; }
static inline double lrad(double v) { return v * (3.141592653589793238462643383279502884 / 180.0); }
static inline double dmod(double a, double b) { double m = fmod(a, b); if ((m > 0) ? b < 0 : (m < 0 && b != m)) m += b; return m; }
static inline int64_t idiv(int64_t a, int64_t b) { int64_t q = a / b; return (a % b != 0 && (a ^ b) < 0) ? q - 1 : q; }
static inline int64_t imod(int64_t a, int64_t b) { int64_t m = a % b; return (m != 0 && (m ^ b) < 0) ? m + b : m; }
// A place past an array's end is place 0, and the run is given back to the Lua.
static inline int64_t place__(Ctx *restrict X, int64_t i, int64_t cap) { if (__builtin_expect((uint64_t)i <= (uint64_t)cap, 1)) return i; X->fault = 1; return 0; }
#define IDX(i, cap) place__(X, (i), (cap))
// The square roots and roundings are the machine's own: exact by the standard.
#undef sqrt
#undef fabs
#undef floor
#undef ceil
#define sqrt __builtin_sqrt
#define fabs __builtin_fabs
#define floor __builtin_floor
#define ceil __builtin_ceil
static int64_t alen(const double *a) { int64_t n = 0; while (n < CAP_contacts && !isnil(a[n + 1])) n++; return n; }
static void tinsert(double *a, int64_t at, double v) {
	int64_t n = alen(a);
	if (n >= CAP_contacts) return;
	for (int64_t i = n; i >= at; i--) a[i + 1] = a[i];
	a[at] = v;
}
