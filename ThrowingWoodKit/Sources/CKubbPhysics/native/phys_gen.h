// Made by tools/native/emit.mjs from core/*.lua: do not edit. `make native` makes it again.

#ifndef CAP_bodies
#define CAP_bodies 64
#endif
#ifndef CAP_contacts
#define CAP_contacts 256
#endif
#ifndef CAP_slots
#define CAP_slots 28
#endif
#ifndef CAP_lines
#define CAP_lines 512
#endif
#ifndef CAP_warm
#define CAP_warm 24
#endif
#ifndef CAP_cand
#define CAP_cand 1024
#endif
#ifndef CAP_small
#define CAP_small 72
#endif

typedef struct { double v[8]; } Row;
typedef struct Body Body;
typedef struct Frame Frame;
typedef struct Pw Pw;
typedef struct Crown Crown;
typedef struct Rec Rec;
typedef struct Mat Mat;
typedef struct Lu Lu;
typedef struct World World;
typedef struct Note Note;
typedef struct Law Law;
typedef struct Blast Blast;
typedef struct Special Special;
typedef struct Surf Surf;
typedef struct Tex Tex;
typedef struct View View;
typedef struct WTune WTune;
typedef struct BTune BTune;
typedef struct CTune CTune;
typedef struct Prof Prof;
typedef struct Ctx Ctx;
struct Frame {
	double x;
	double y;
	double z;
	double i11;
	double i12;
	double i13;
	double i22;
	double i23;
	double i33;
};
struct Pw {
	int64_t n;
	double S[CAP_warm + 1];
	double F[CAP_warm + 1];
	double N[CAP_warm + 1];
	double X[CAP_warm + 1];
	double Y[CAP_warm + 1];
	double Z[CAP_warm + 1];
	Body *B[CAP_warm + 1];
};
struct Lu {
	double pivots[CAP_small + 1];
	double v[CAP_small + 1];
};
struct Mat {
	Lu full;
	double v[CAP_small + 1];
};
struct Body {
	double x;
	double y;
	double z;
	double i11;
	double i12;
	double i13;
	double i22;
	double i23;
	double i33;
	int64_t index;
	int64_t solveGroup;
	int64_t shape;
	int64_t rimN;
	int id;
	int awake;
	int everAwake;
	int seated;
	int toppled;
	int touched;
	int leftPitch;
	int stat;
	int fixture;
	Crown *crown;
	Row *ring;
	Body *propBy;
	double isle;
	double runNow;
	double hz;
	double radius;
	double vx;
	double vy;
	double vz;
	double wx;
	double wy;
	double wz;
	double aeroK;
	double Ix;
	double Iy;
	double groundImpulse;
	double plough;
	double qw;
	double qx;
	double qy;
	double qz;
	double r11;
	double r12;
	double r13;
	double r21;
	double r22;
	double r23;
	double r31;
	double r32;
	double r33;
	double iIx;
	double iIy;
	double iIz;
	double dig;
	double toppleT;
	double sleepTime;
	double dragK;
	double Iz;
	double hx;
	double hy;
	double sideRadius;
	double bevel;
	double rim;
	double ec;
	double rc;
	double hl;
	double r;
	double contactCut;
	double splitReach;
	double dead;
	double deadAt;
	double flySpin;
	double flyTurn;
	double flyYaw;
	double inRun;
	double runPrev;
	double dtNow;
	double dtPrev;
	double gyroX;
	double gyroY;
	double gyroZ;
	double wokeStep;
	double m;
	double cStep;
	double im;
	double impact;
	double bounceStep;
	double seatLo;
	double seatHi;
	double digStep;
	double oldAx;
	double oldAy;
	double oldAz;
	double rowStep;
	double restStep;
	double rrStamp;
	double rrImp;
	double propStep;
	double mateStep;
	double mateMin;
	double touchT;
	double batonT;
	double seatS;
	double seatX;
	double seatY;
	double seatZ;
	double supportStep;
	double endRadius;
	double rimDX;
	double rimDY;
	double rimDZ;
	double rimShift;
	Pw pw;
	Frame manifoldFrame;
	double gStamp[CAP_slots + 1];
	double gN[CAP_slots + 1];
	double gT1[CAP_slots + 1];
	double gT2[CAP_slots + 1];
	double gDig[CAP_slots + 1];
	double gBite[CAP_slots + 1];
	double gMf[CAP_slots + 1];
	double gEf[CAP_slots + 1];
	double gYf[CAP_slots + 1];
};
struct Crown {
	Row *edges;
	double base;
	double groove;
	double slope;
	double a;
	double e;
	double h;
	double r;
	double depth;
};
struct Rec {
	Body *a, *b;
	int solveDig;
	int impact;
	double dwx;
	double dwy;
	double dwz;
	double axisX;
	double axisY;
	double axisZ;
	double rimFeedback;
	Mat matrix;
	double v[84 + 1];
};
struct World {
	int64_t n;
	int64_t steps;
	int64_t runs;
	int64_t groundSeed;
	int64_t contacts;
	int64_t awakeCount;
	int64_t bouncePasses;
	int64_t awakeHint;
	int64_t loneEpoch;
	int64_t loneStep;
	int deadLanded;
	int pitch;
	int windOn;
	int onContact;
	int onGround;
	Surf *surface;
	Body *projectile;
	Body *lone;
	Body *shield;
	Law *law;
	Blast *blast;
	Special *special;
	View *patches;
	Note *firstContact;
	Note *firstHit;
	Note *shieldHit;
	double loneTop;
	double time;
	double windX;
	double windY;
	Body *bodies[CAP_bodies + 1];
};
struct Note {
	double t;
	double x;
	double y;
	double z;
};
struct Law {
	double g;
};
struct Blast {
	double t;
	double x;
	double y;
	double r;
	double push;
};
struct Special {
	Blast *blast;
};
struct Surf {
	Tex *texture;
	Tex *field;
	double impactStiffness;
	double biteTime;
	double digTime;
	double dustWork;
	double mu;
	double e;
	double digSpeed;
	double dig;
	double digRamp;
	double digLever;
	double bite;
	double seatMu;
	double roll;
	double boxRoll;
};
struct Tex {
	double digVar;
	double muVar;
	double eVar;
	double cell;
	double bumpSpeed;
	double bump;
	double footMu;
	double footSpeed;
	double hold;
	double drag;
	double grip;
	double plough;
	double dragVar;
	double gripSpeed;
};
struct WTune {
	int gyro;
	double atTouch;
	double restitutionSpeed;
	double islands;
	double islandWarm;
	double dt;
	double maxTime;
	double gravityClock;
	double g;
	double margin;
	double groundSub;
	double freeTurn;
	double flightTurns;
	double toppleDeg;
	double pitchHalfWidth;
	double pitchLength;
	double outMargin;
	double islandSub;
	double groundSplit;
	double blockSplit;
	double supportPatch;
	double airSplit;
	double releaseDig;
	double deadLanding;
	double deadHold;
	double deadFlat;
	double deadRoll;
	double contactMomentum;
	double wakeLin;
	double wakeAng;
	double contactOnPressure;
	double supportDrag;
	double slop;
	double pushRate;
	double maxPush;
	double warm;
	double pairMu;
	double pairE;
	double warmClosing;
	double blockPatch;
	double coupledDig;
	double contactFrame;
	double contactIterations;
	double iterations;
	double relaxIterations;
	double restitutionTol;
	double restitutionIterations;
	double restitutionMaxIterations;
	double deadNoseMin;
	double deadNoseMax;
	double deadSpinMin;
	double deadTurnMax;
	double deadYawMax;
	double deadSpin;
	double deadRun;
	double supportGraph;
	double sleepLin;
	double sleepAng;
	double sleepTime;
	double batonTurnHold;
	double kubbSpinHold;
	double pairRoll;
	double seatSlide;
	double seatLift;
	double flatTol;
	double pairDisk;
	double groundDisk;
};
struct BTune {
	double rounded;
	double recoverContact;
	double rimExact;
};
struct CTune {
	double batonRound;
	double prismSweep;
};
#include "phys_view.h"
struct Ctx {
	int fault;
	HandCtx hand;
	int64_t collide_n;
	int64_t roundcontact_count;
	int64_t roundcontact_deepest;
	BTune body_tune;
	double collide_FEAT;
	double collide_refX;
	double collide_refY;
	double collide_refZ;
	int64_t collide_refK;
	double collide_REF_COS;
	int64_t collide_INCF;
	double collide_a11;
	double collide_a21;
	double collide_a31;
	double collide_a12;
	double collide_a22;
	double collide_a32;
	double collide_a13;
	double collide_a23;
	double collide_a33;
	double collide_ahx;
	double collide_ahyc;
	double collide_ahxc;
	double collide_ahy;
	double collide_ahz;
	double collide_b11;
	double collide_b21;
	double collide_b31;
	double collide_b12;
	double collide_b22;
	double collide_b32;
	double collide_b13;
	double collide_b23;
	double collide_b33;
	double collide_bhx;
	double collide_bhyc;
	double collide_bhxc;
	double collide_bhy;
	double collide_bhz;
	double collide_AX_BEST;
	int64_t collide_AX_BW;
	int64_t collide_AX_BK;
	int64_t collide_AX_BS;
	double collide_AX_EB;
	int64_t collide_AX_EI;
	int64_t collide_AX_EJ;
	double collide_AX_EX;
	double collide_AX_EY;
	double collide_AX_EZ;
	CTune collide_tune;
	double collide_dt;
	Body collide_GA;
	Body collide_GB;
	double collide_SNX;
	double collide_SNY;
	double collide_SNZ;
	int collide_INCORE;
	double collide_halfSector_4;
	double collide_halfSector_8;
	int64_t world_epoch;
	WTune world_tune;
	int world_AT_ON;
	double world_RS_IN;
	Lu world_MS;
	int world_MANIFOLDS;
	int64_t world_nRec;
	int world_ISL;
	int64_t world_SEL;
	int64_t world_ISLE;
	int world_DEADOK;
	int world_WARMP;
	int64_t world_nGH;
	Prof *world_prof;
	int world_loneFlight;
	Body *collide_A[CAP_contacts + 1];
	Body *collide_B[CAP_contacts + 1];
	int64_t collide_slot[CAP_contacts + 1];
	double collide_px[CAP_contacts + 1];
	double collide_py[CAP_contacts + 1];
	double collide_pz[CAP_contacts + 1];
	double collide_sep[CAP_contacts + 1];
	double collide_nx[CAP_contacts + 1];
	double collide_ny[CAP_contacts + 1];
	double collide_nz[CAP_contacts + 1];
	double roundcontact_G[CAP_cand + 1];
	double roundcontact_PX[CAP_cand + 1];
	double roundcontact_PY[CAP_cand + 1];
	double roundcontact_PZ[CAP_cand + 1];
	double roundcontact_NX[CAP_cand + 1];
	double roundcontact_NY[CAP_cand + 1];
	double roundcontact_NZ[CAP_cand + 1];
	int64_t roundcontact_F[CAP_cand + 1];
	double roundcontact_X[CAP_cand + 1];
	double roundcontact_Y[CAP_cand + 1];
	double roundcontact_Z[CAP_cand + 1];
	double roundcontact_U[CAP_cand + 1];
	double roundcontact_V[CAP_cand + 1];
	double roundcontact_W[CAP_cand + 1];
	double roundcontact_D[CAP_cand + 1];
	int64_t collide_feat[CAP_contacts + 1];
	double roundcontact_spread[CAP_cand + 1];
	double collide_SX[CAP_small + 1];
	double collide_SY[CAP_small + 1];
	double collide_SZ[CAP_small + 1];
	double collide_ABX[CAP_small + 1];
	double collide_ABY[CAP_small + 1];
	double collide_ABZ[CAP_small + 1];
	double collide_RLX[CAP_small + 1];
	double collide_RLY[CAP_small + 1];
	double collide_RFX[CAP_small + 1];
	double collide_RFY[CAP_small + 1];
	double collide_RFZ[CAP_small + 1];
	double collide_SNXL[CAP_small + 1];
	double collide_SNYL[CAP_small + 1];
	double collide_P1X[CAP_small + 1];
	double collide_P1Y[CAP_small + 1];
	double collide_P1Z[CAP_small + 1];
	double collide_DX[CAP_small + 1];
	double collide_DY[CAP_small + 1];
	double collide_DZ[CAP_small + 1];
	double collide_P2X[CAP_small + 1];
	double collide_P2Y[CAP_small + 1];
	double collide_P2Z[CAP_small + 1];
	double collide_ID1[CAP_small + 1];
	double collide_LB1[CAP_small + 1];
	double collide_ID2[CAP_small + 1];
	double collide_LB2[CAP_small + 1];
	double collide_RIMC_4[CAP_small + 1];
	double collide_RIMC_8[CAP_contacts + 1];
	double collide_RIMS_4[CAP_small + 1];
	double collide_RIMS_8[CAP_contacts + 1];
	double world_OVX[CAP_bodies + 1];
	double world_OVY[CAP_bodies + 1];
	double world_OVZ[CAP_bodies + 1];
	double world_OWX[CAP_bodies + 1];
	double world_OWY[CAP_bodies + 1];
	double world_OWZ[CAP_bodies + 1];
	int64_t world_MI[CAP_small + 1];
	Rec *world_REC[CAP_contacts + 1];
	double world_MV[CAP_small + 1];
	double world_ML0[CAP_small + 1];
	double world_MF[CAP_small + 1];
	int world_MA[CAP_small + 1];
	double world_MB[CAP_small + 1];
	double world_ML[CAP_small + 1];
	double world_SUPX[CAP_small + 1];
	double world_SUPY[CAP_small + 1];
	int world_AW[CAP_bodies + 1];
	double world_SPD[CAP_bodies + 1];
	double world_ends[CAP_contacts + 1];
	int64_t world_last[CAP_bodies + 1];
	int64_t world_first[CAP_bodies + 1];
	double world_BX[CAP_bodies + 1];
	double world_BY[CAP_bodies + 1];
	double world_BZ[CAP_bodies + 1];
	double world_BR[CAP_bodies + 1];
	int world_EX[CAP_bodies + 1];
	int64_t world_NXT[CAP_bodies + 1];
	int64_t world_WK[CAP_bodies + 1];
	int64_t world_WLO[CAP_bodies + 1];
	double world_WT[CAP_bodies + 1];
	int64_t world_WPOS[CAP_bodies + 1];
	int64_t world_GH[CAP_contacts + 1];
	int64_t world_GE[CAP_contacts + 1];
	Rec *world_BOUNCE[CAP_contacts + 1];
	double world_cuts[CAP_contacts + 1];
};
#include "phys_base.h"

static void ctx_init(Ctx *X) {
	X->collide_n = 0;
	X->roundcontact_count = 0;
	X->roundcontact_deepest = 0;
	X->collide_FEAT = 0;
	X->collide_SX[1] = -1;
	X->collide_SX[2] = 1;
	X->collide_SX[3] = 1;
	X->collide_SX[4] = -1;
	X->collide_SX[5] = -1;
	X->collide_SX[6] = 1;
	X->collide_SX[7] = 1;
	X->collide_SX[8] = -1;
	X->collide_SY[1] = -1;
	X->collide_SY[2] = -1;
	X->collide_SY[3] = 1;
	X->collide_SY[4] = 1;
	X->collide_SY[5] = -1;
	X->collide_SY[6] = -1;
	X->collide_SY[7] = 1;
	X->collide_SY[8] = 1;
	X->collide_SZ[1] = -1;
	X->collide_SZ[2] = -1;
	X->collide_SZ[3] = -1;
	X->collide_SZ[4] = -1;
	X->collide_SZ[5] = 1;
	X->collide_SZ[6] = 1;
	X->collide_SZ[7] = 1;
	X->collide_SZ[8] = 1;
	X->collide_REF_COS = cos((double)(lrad((double)(25))));
	X->collide_ABX[1] = 0;
	X->collide_ABX[2] = 0;
	X->collide_ABX[3] = 0;
	X->collide_ABY[1] = 0;
	X->collide_ABY[2] = 0;
	X->collide_ABY[3] = 0;
	X->collide_ABZ[1] = 0;
	X->collide_ABZ[2] = 0;
	X->collide_ABZ[3] = 0;
	X->collide_RLX[1] = 0;
	X->collide_RLX[2] = 0;
	X->collide_RLX[3] = 0;
	X->collide_RLX[4] = 0;
	X->collide_RLX[5] = 0;
	X->collide_RLX[6] = 0;
	X->collide_RLX[7] = 0;
	X->collide_RLX[8] = 0;
	X->collide_RLY[1] = 0;
	X->collide_RLY[2] = 0;
	X->collide_RLY[3] = 0;
	X->collide_RLY[4] = 0;
	X->collide_RLY[5] = 0;
	X->collide_RLY[6] = 0;
	X->collide_RLY[7] = 0;
	X->collide_RLY[8] = 0;
	X->collide_SNXL[1] = (sqrt((double)(0.5)));
	X->collide_SNXL[2] = 0;
	X->collide_SNXL[3] = -(sqrt((double)(0.5)));
	X->collide_SNXL[4] = -1;
	X->collide_SNXL[5] = -(sqrt((double)(0.5)));
	X->collide_SNXL[6] = 0;
	X->collide_SNXL[7] = (sqrt((double)(0.5)));
	X->collide_SNXL[8] = 1;
	X->collide_SNYL[1] = (sqrt((double)(0.5)));
	X->collide_SNYL[2] = 1;
	X->collide_SNYL[3] = (sqrt((double)(0.5)));
	X->collide_SNYL[4] = 0;
	X->collide_SNYL[5] = -(sqrt((double)(0.5)));
	X->collide_SNYL[6] = -1;
	X->collide_SNYL[7] = -(sqrt((double)(0.5)));
	X->collide_SNYL[8] = 0;
	X->collide_INCF = 0;
	X->collide_a11 = 0;
	X->collide_a21 = 0;
	X->collide_a31 = 0;
	X->collide_a12 = 0;
	X->collide_a22 = 0;
	X->collide_a32 = 0;
	X->collide_a13 = 0;
	X->collide_a23 = 0;
	X->collide_a33 = 0;
	X->collide_ahx = 0;
	X->collide_ahyc = 0;
	X->collide_ahxc = 0;
	X->collide_ahy = 0;
	X->collide_ahz = 0;
	X->collide_b11 = 0;
	X->collide_b21 = 0;
	X->collide_b31 = 0;
	X->collide_b12 = 0;
	X->collide_b22 = 0;
	X->collide_b32 = 0;
	X->collide_b13 = 0;
	X->collide_b23 = 0;
	X->collide_b33 = 0;
	X->collide_bhx = 0;
	X->collide_bhyc = 0;
	X->collide_bhxc = 0;
	X->collide_bhy = 0;
	X->collide_bhz = 0;
	X->collide_DX[1] = 0;
	X->collide_DX[2] = 0;
	X->collide_DX[3] = 0;
	X->collide_DX[4] = 0;
	X->collide_DX[5] = 0;
	X->collide_DX[6] = 0;
	X->collide_DX[7] = 0;
	X->collide_DX[8] = 0;
	X->collide_DX[9] = 0;
	X->collide_DX[10] = 0;
	X->collide_DY[1] = 0;
	X->collide_DY[2] = 0;
	X->collide_DY[3] = 0;
	X->collide_DY[4] = 0;
	X->collide_DY[5] = 0;
	X->collide_DY[6] = 0;
	X->collide_DY[7] = 0;
	X->collide_DY[8] = 0;
	X->collide_DY[9] = 0;
	X->collide_DY[10] = 0;
	X->collide_DZ[1] = 0;
	X->collide_DZ[2] = 0;
	X->collide_DZ[3] = 0;
	X->collide_DZ[4] = 0;
	X->collide_DZ[5] = 0;
	X->collide_DZ[6] = 0;
	X->collide_DZ[7] = 0;
	X->collide_DZ[8] = 0;
	X->collide_DZ[9] = 0;
	X->collide_DZ[10] = 0;
	X->collide_AX_BEST = 0;
	X->collide_AX_BW = 0;
	X->collide_AX_BK = 0;
	X->collide_AX_BS = 1;
	X->collide_AX_EB = 0;
	X->collide_AX_EI = 0;
	X->collide_AX_EJ = 0;
	X->collide_AX_EX = 0;
	X->collide_AX_EY = 0;
	X->collide_AX_EZ = 0;
	X->collide_dt = ((double)(1) / (double)(240));
	X->collide_SNX = 0;
	X->collide_SNY = 0;
	X->collide_SNZ = 0;
	X->collide_INCORE = 0;
	X->collide_halfSector_4 = cos((double)(((double)(3.141592653589793238462643383279502884) / (double)(4))));
	X->collide_halfSector_8 = cos((double)(((double)(3.141592653589793238462643383279502884) / (double)(8))));
	X->collide_RIMC_4[1] = 1;
	X->collide_RIMC_4[2] = 0;
	X->collide_RIMC_4[3] = -1;
	X->collide_RIMC_4[4] = 0;
	X->collide_RIMS_4[1] = 0;
	X->collide_RIMS_4[2] = 1;
	X->collide_RIMS_4[3] = 0;
	X->collide_RIMS_4[4] = -1;
	X->world_epoch = 0;
	X->world_AT_ON = 0;
	X->world_RS_IN = 0.4;
	X->world_MANIFOLDS = 0;
	X->world_nRec = 0;
	X->world_ISL = 0;
	X->world_SEL = 0;
	X->world_ISLE = 0;
	X->world_DEADOK = 0;
	X->world_WARMP = 1;
	X->world_nGH = 0;
	X->world_loneFlight = 1;
}

struct R_quat_normalize { double v1; double v2; double v3; double v4; };
struct R_quat_mul { double v1; double v2; double v3; double v4; };
struct R_quat_fromAxisAngle { double v1; double v2; double v3; double v4; };
struct R_quat_toMatrix { double v1; double v2; double v3; double v4; double v5; double v6; double v7; double v8; double v9; };
struct R_piece_rodDistance { double v1; double v2; double v3; double v4; };
struct R_piece_corner { double v1; double v2; double v3; };
struct R_piece_distance_199 { double v1; double v2; double v3; double v4; };
struct R_piece_ramp { double v1; double v2; double v3; double v4; };
struct R_piece_opposite { double v1; double v2; double v3; double v4; };
struct R_piece_crownDistance { double v1; double v2; double v3; double v4; };
struct R_piece_tip { double v1; double v2; double v3; };
struct R_piece_distance_339 { double v1; double v2; double v3; double v4; };
struct R_piece_crownNearest { double v1; double v2; double v3; double v4; double v5; };
struct R_piece_nearest { double v1; double v2; double v3; double v4; double v5; };
struct R_body_invInertiaMul { double v1; double v2; double v3; };
struct R_roundcontact_arc { double v1; double v2; double v3; };
struct R_roundcontact_localXYZ { double v1; double v2; double v3; };
struct R_roundcontact_axis { double v1; double v2; double v3; };
struct R_roundcontact_separation { double v1; double v2; double v3; double v4; };
struct R_roundcontact_recover { int v1; int v2; };
struct R_roundcontact_midpoint { double v1; double v2; double v3; };
struct R_collide_pointBox { double v1; double v2; double v3; double v4; double v5; double v6; double v7; };
struct R_collide_pdir { double v1; double v2; double v3; };
struct R_collide_lpt { double v1; double v2; double v3; };
struct R_collide_suppEdge { double v1; double v2; double v3; double v4; };
struct R_collide_rimDirs { double v1; double v2; double v3; double v4; double v5; double v6; };
struct R_collide_refineRim { double v1; double v2; };
struct R_collide_deepest { double v1; double v2; double v3; double v4; double v5; double v6; double v7; };
struct R_ground_stuff { double v1; double v2; };
struct R_world_disk { double v1; double v2; };
struct R_world_groundLoad { double v1; double v2; double v3; };
struct R_world_point { double v1; double v2; };
struct R_world_stageForces { int v1; Body *v2; int v3; };
struct R_world_stagePairs { int v1; double v2; };
struct R_world_stagePrepare { int64_t v1; int v2; double v3; };

static struct R_quat_normalize quat_normalize(Ctx *restrict X, double w_, double x_, double y_, double z_);
static struct R_quat_mul quat_mul(Ctx *restrict X, double aw_, double ax_, double ay_, double az_, double bw_, double bx_, double by_, double bz_);
static struct R_quat_fromAxisAngle quat_fromAxisAngle(Ctx *restrict X, double ax_, double ay_, double az_, double angle_);
static struct R_quat_toMatrix quat_toMatrix(Ctx *restrict X, double w_, double x_, double y_, double z_);
static struct R_piece_rodDistance piece_rodDistance(Ctx *restrict X, Body *b_, double x_, double y_, double z_);
static double piece_extent(Ctx *restrict X, Body *b_, double x_, double y_, double z_);
static struct R_piece_corner piece_corner(Ctx *restrict X, Body *b_, double x_, double y_, double z_);
static struct R_piece_distance_199 piece_distance_199(Ctx *restrict X, double x_, double y_, double z_, double hx_, double hy_, double hz_, double dr_, double e_);
static struct R_piece_ramp piece_ramp(Ctx *restrict X, Crown *p_, double h_, double u_, double v_, int64_t sx_, int64_t sy_, double y_);
static struct R_piece_opposite piece_opposite(Ctx *restrict X, Crown *p_, double x_, double y_, double z_, int acrossY_);
static struct R_piece_crownDistance piece_crownDistance(Ctx *restrict X, Crown *p_, double x_, double y_, double z_, double d_, double nx_, double ny_, double nz_);
static struct R_piece_tip piece_tip(Ctx *restrict X, Crown *p_, int64_t i_, int64_t j_, double x_, double y_, double z_, int64_t sx_, int64_t sy_);
static struct R_piece_distance_339 piece_distance_339(Ctx *restrict X, Body *b_, double x_, double y_, double z_);
static double piece_nextCut(Ctx *restrict X, double x_, double u_, double c_, double lo_, double hi_);
static struct R_piece_crownNearest piece_crownNearest(Ctx *restrict X, Body *b_, double x_, double y_, double z_, double ux_, double uy_, double uz_, double lo_, double hi_);
static struct R_piece_nearest piece_nearest(Ctx *restrict X, Body *b_, double x_, double y_, double z_, double ux_, double uy_, double uz_, double lo_, double hi_, int bracketed_);
static void body_updateDerived(Ctx *restrict X, Body *b_);
static void body_freeTurn(Ctx *restrict X, Body *b_, double wx_, double wy_, double wz_, double dt_);
static struct R_body_invInertiaMul body_invInertiaMul(Ctx *restrict X, Body *b_, double x_, double y_, double z_);
static double body_lowestZ(Ctx *restrict X, Body *b_);
static int body_wouldFall(Ctx *restrict X, Body *b_, double r31_, double r32_, double r33_);
static struct R_roundcontact_arc roundcontact_arc(Ctx *restrict X, double u_, double v_, double w_, double r_, double e_, double flat_);
static void roundcontact_ground(Ctx *restrict X, Body *b_, double margin_, double *sx_, double *sy_, double *sz_);
static double roundcontact_searchLimit(Ctx *restrict X, double margin_);
static void roundcontact_candidate(Ctx *restrict X, Body *B_, double x_, double y_, double z_, double gap_, double u_, double v_, double w_, double radius_, int64_t feature_, int64_t sign_);
static void roundcontact_edge(Ctx *restrict X, int64_t i_, int64_t j_, Body *B_, double margin_, double r_, int64_t feature_, int64_t sign_, int prune_);
static void roundcontact_crown(Ctx *restrict X, Body *A_, Body *B_, double ax_, double ay_, double az_, double margin_, int64_t base_, int64_t sign_);
static void roundcontact_sample(Ctx *restrict X, Body *A_, Body *B_, double margin_, int64_t base_, int64_t sign_, double overlap_, double nx_, double ny_, double nz_, double shift_);
static struct R_roundcontact_localXYZ roundcontact_localXYZ(Ctx *restrict X, Body *b_, double x_, double y_, double z_);
static int roundcontact_wrongExit(Ctx *restrict X, Body *A_, Body *B_);
static struct R_roundcontact_axis roundcontact_axis(Ctx *restrict X, Body *b_, int64_t i_);
static struct R_roundcontact_separation roundcontact_separation(Ctx *restrict X, Body *A_, Body *B_);
static struct R_roundcontact_recover roundcontact_recover(Ctx *restrict X, Body *A_, Body *B_);
static struct R_roundcontact_midpoint roundcontact_midpoint(Ctx *restrict X, int64_t i_);
static void roundcontact_pair(Ctx *restrict X, Body *A_, Body *B_, double margin_, double overlap_, double nx_, double ny_, double nz_);
static void collide_add(Ctx *restrict X, Body *a_, Body *b_, double px_, double py_, double pz_, double nx_, double ny_, double nz_, double sep_, int64_t slot_);
static double collide_groundBox(Ctx *restrict X, Body *b_, double margin_);
static double collide_groundCapsule(Ctx *restrict X, Body *b_, double margin_, int track_);
static struct R_collide_pointBox collide_pointBox(Ctx *restrict X, Body *B_, double px_, double py_, double pz_);
static double collide_referenceAxis(Ctx *restrict X, Body *A_, Body *B_);
static void collide_cornersInto(Ctx *restrict X, Body *A_, Body *B_, double margin_, double sx__, double sy__, double sz__);
static void collide_clipFace(Ctx *restrict X, Body *I_, Body *R_, int64_t rk_, double nx_, double ny_, double nz_, double margin_);
static double collide_boxBox(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static double collide_ring(Ctx *restrict X, Body *P_);
static double collide_pext(Ctx *restrict X, Body *P_, double lx_, double ly_, double lz_);
static struct R_collide_pdir collide_pdir(Ctx *restrict X, Body *P_, int64_t k_);
static struct R_collide_lpt collide_lpt(Ctx *restrict X, Body *P_, double x_, double y_, double z_);
static int64_t collide_refFace(Ctx *restrict X, Body *P_, int64_t k_, int64_t s_);
static int64_t collide_incFace(Ctx *restrict X, Body *I_, double nx_, double ny_, double nz_);
static struct R_collide_suppEdge collide_suppEdge(Ctx *restrict X, Body *P_, int64_t k_, double wx_, double wy_, double wz_);
static double collide_pextAB(Ctx *restrict X, double lx_, double ly_, double lz_);
static int collide_prismAxis(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static void collide_swept(Ctx *restrict X, Body *G_, Body *P_, double dt_);
static double collide_clipId(Ctx *restrict X, double lab_, int64_t side_);
static void collide_prismPrism(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static void collide_groundPrism(Ctx *restrict X, Body *b_, double margin_);
static int collide_sphereBox(Ctx *restrict X, Body *A_, Body *B_, double cx_, double cy_, double cz_, double r_, double margin_);
static void collide_keepDeeper(Ctx *restrict X, int64_t mid_);
static int collide_crossesSlab(Ctx *restrict X, double p_, double u_, double half_);
static int collide_capsuleBox(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static int collide_capsuleCapsule(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static struct R_collide_rimDirs collide_rimDirs(Ctx *restrict X, Body *b_, double ux_, double uy_, double uz_, double nx_, double ny_, double nz_, Body *box_);
static double collide_rimShift(Ctx *restrict X, Body *b_, double dx_, double dy_, double dz_, double ex_, double ey_, double ez_);
static void collide_groundRim(Ctx *restrict X, Body *b_, double margin_, int track_);
static double collide_ballGap(Ctx *restrict X, Body *B_, double cx_, double cy_, double cz_, double r_);
static double collide_gapAt(Ctx *restrict X, Body *B_, double t_, double ex_, double ey_, double ez_, double rc_, double rho_, double dx_, double dy_, double dz_, double fx_, double fy_, double fz_);
static struct R_collide_refineRim collide_refineRim(Ctx *restrict X, Body *B_, double lo_, double hi_, double ex_, double ey_, double ez_, double rc_, double rho_, double dx_, double dy_, double dz_, double fx_, double fy_, double fz_);
static struct R_collide_deepest collide_deepest(Ctx *restrict X, Body *A_, Body *B_, double ex_, double ey_, double ez_, double ux_, double uy_, double uz_, double dx_, double dy_, double dz_, double fx_, double fy_, double fz_);
static void collide_diskPoint(Ctx *restrict X, Body *A_, Body *B_, double ex_, double ey_, double ez_, double nx_, double ny_, double nz_, double margin_, int64_t first_, double x_, double y_, double z_);
static void collide_flatEnd(Ctx *restrict X, Body *A_, Body *B_, double ex_, double ey_, double ez_, double nx_, double ny_, double nz_, double margin_, int64_t first_);
static void collide_grooveSupport(Ctx *restrict X, Body *A_, Body *B_, double margin_, int64_t i_);
static int collide_capsuleRim(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static void collide_rimCapsule(Ctx *restrict X, Body *R_, Body *O_, double margin_);
static int collide_chord(Ctx *restrict X, Body *R_, Body *O_, double x_, double y_, double z_, double nx_, double ny_, double nz_, double margin_, int64_t slot_, int64_t feat_);
static void collide_uniqueLip(Ctx *restrict X, int64_t first_, int64_t last_);
static void collide_rodEnd(Ctx *restrict X, Body *R_, Body *O_, int64_t a_, double margin_, int64_t first_, int64_t last_);
static int collide_capsuleCapsuleRim(Ctx *restrict X, Body *A_, Body *B_, double margin_);
static struct R_ground_stuff ground_stuff(Ctx *restrict X, View *V, double x, double y);
static double world_dustRestitution(Ctx *restrict X, double e_, double v_, double dustWork_);
static void world_wake(Ctx *restrict X, Body *b_);
static void world_rememberMotion(Ctx *restrict X, Body *b_, int64_t i_);
static void world_airDrag(Ctx *restrict X, World *w_, Body *b_, double dt_);
static void world_moveFree(Ctx *restrict X, Body *b_, double vx_, double vy_, double vz_, double h_);
static void world_aeroTurn(Ctx *restrict X, World *w_, Body *b_, double dt_);
static void world_gyro(Ctx *restrict X, Body *b_, double dt_);
static void world_flightTurn(Ctx *restrict X, World *w_, Body *b_, double dt_, double n_, int useGyro_);
static double world_pointed(Ctx *restrict X, Body *b_);
static void world_noteContact(Ctx *restrict X, World *w, Body *b, Body *other, double px, double py, double pz);
static void world_manifoldFrame(Ctx *restrict X, Body *b);
static void world_factorPatch(Ctx *restrict X, Mat *matrix_, Lu *lu_, double n_);
static void world_preparePatch(Ctx *restrict X, Rec *h_);
static double world_crossMass(Ctx *restrict X, Frame *b_, double x_, double y_, double z_, double u_, double v_, double w_);
static double world_tangentChange(Ctx *restrict X, double dm_, double dx_, double dy_);
static double world_solveManifold(Ctx *restrict X, int64_t tk_, Rec *h_);
static struct R_world_disk world_disk(Ctx *restrict X, double k1_, double k2_, double c_, double o1_, double o2_, double v1_, double v2_, double cap_);
static struct R_world_groundLoad world_groundLoad(Ctx *restrict X, Rec *r_, double lam_, double v1_, double v2_, double cross_, double l1_, double l2_);
static double world_solveDig(Ctx *restrict X, Rec *h_, Body *a_, double n_);
static struct R_world_point world_point(Ctx *restrict X, Rec *r_, double lam_, double o1_, double o2_, double v1_, double v2_);
static double world_solve(Ctx *restrict X, int64_t tk_, Rec **list_, int64_t n_);
static int64_t world_contactGroups_prepare(Ctx *restrict X, int64_t n);
static void world_contactGroups_solve(Ctx *restrict X, int64_t tk, int64_t count, int64_t least, WTune *t);
static int world_flatOn(Ctx *restrict X, Body *b_, double tol_, double a1_, double a2_, double a3_);
static int world_boxFlat(Ctx *restrict X, Body *b_, double tol_);
static int world_supported(Ctx *restrict X, Body *b_, int64_t nPair_, double slop_);
static void world_rollResist(Ctx *restrict X, Body *b_, double lever_, double impulse_);
static void world_atTouch(Ctx *restrict X, Body *A_, Body *B_, int64_t before_, double margin_, double tmargin_, double dt_);
static void world_atEnd(Ctx *restrict X, Body *A_, Body *B_, int64_t before_, double margin_, double dt_);
static int world_nearFixture(Ctx *restrict X, Body *f_, double dx_, double dy_, double dz_, double reach_);
static void world_loneRefresh(Ctx *restrict X, World *w_);
static void world_decayDig(Ctx *restrict X, Body *b_, WTune *t_, double dt_, Surf *surf_, double impulse_);
static int world_loneStep(Ctx *restrict X, World *w_, Body *b_, WTune *t_, Prof *P_);
static int world_reachesSleeper(Ctx *restrict X, Body *b_, int64_t first_, double dt_);
static double world_warmScale(Ctx *restrict X, double factor_, double dt_, double previous_, double closing_);
static void world_wakeInStep(Ctx *restrict X, Body *b_, int64_t i_, int64_t stamp_, double dt_, double g_, double cut_);
static void world_apply(Ctx *restrict X, Body *b_, int64_t i_, Tex *tex_, double rate_, double gi_, double dt_, double g_);
static void world_markSupports(Ctx *restrict X, int64_t stamp_, int64_t m_, int64_t nPair_);
static void world_loadTurf(Ctx *restrict X, Rec *h_, double stiffness_, double rs_, double dt_, int pitch_);
static struct R_world_stageForces world_stageForces(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, Body **bodies_, double cut_, double g_, int64_t nb_, Surf *surf_);
static struct R_world_stagePairs world_stagePairs(Ctx *restrict X, WTune *t_, double dt_, int64_t stamp_, Prof *P_, Body **bodies_, double cut_, double g_, int64_t nb_);
static int64_t world_stageGround(Ctx *restrict X, WTune *t_, double dt_, int64_t stamp_, View *PATCHES_, Body **bodies_, int64_t nb_, double stiffness_, Surf *surf_, double tmargin_);
static struct R_world_stagePrepare world_stagePrepare(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, View *PATCHES_, int PITCH_, int anyRim_, double biteFade_, double invDt_, int64_t nPair_, Surf *surf_);
static int64_t world_stageSolve(Ctx *restrict X, WTune *t_, int64_t stamp_, int64_t m_, int pressure_);
static void world_stageIntegrate(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, Body **bodies_, int inAir_, int64_t nb_, Body *proj_, int useGyro_);
static void world_stageRelax(Ctx *restrict X, WTune *t_, int64_t groupCount_, int64_t m_);
static void world_stageRestitution(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, int PITCH_, int64_t m_, int pressure_, double stiffness_);
static void world_stageStore(Ctx *restrict X, World *w_, WTune *t_, int64_t stamp_, Body **bodies_, int64_t m_, int64_t nPair_, int64_t nb_, int pressure_, int useGyro_);
static void world_stageSettle(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, View *PATCHES_, int PITCH_, Body **bodies_, double g_, int64_t nPair_, int64_t nb_, int pressure_, double slop_, Surf *surf_);
static void world_run_4068(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, Prof *P_, double cut_);
static double world_blockArrival(Ctx *restrict X, Body *a_, Body *b_, double h_, double margin_, double threshold_);
static double world_boundary(Ctx *restrict X, Body **bodies_, int64_t nb_, double h_, double g_, WTune *t_);
static void world_splitStep(Ctx *restrict X, World *w_, WTune *t_, double h_, double g_, Prof *P_);
static World *world_islandStep(Ctx *restrict X, World *w_, WTune *t_, Prof *P_);
static World *world_step(Ctx *restrict X, World *w_);
static int world_hasAwakeBody(Ctx *restrict X, World *w_);
static double world_timeLimit(Ctx *restrict X, World *w_);

#include "phys_hand.h"

// core/quat.lua:20 quat.normalize
static struct R_quat_normalize quat_normalize(Ctx *restrict X, double w_, double x_, double y_, double z_) {
	double n_ = sqrt(((((w_ * w_) + (x_ * x_)) + (y_ * y_)) + (z_ * z_)));
	if ((n_ < 1e-12)) {
		{
			return (struct R_quat_normalize){ 1.0, 0.0, 0.0, 0.0 };
		}
	}
	n_ = (1.0 / n_);
	{
		return (struct R_quat_normalize){ (w_ * n_), (x_ * n_), (y_ * n_), (z_ * n_) };
	}
}

// core/quat.lua:28 quat.mul
static struct R_quat_mul quat_mul(Ctx *restrict X, double aw_, double ax_, double ay_, double az_, double bw_, double bx_, double by_, double bz_) {
	{
		return (struct R_quat_mul){ ((((aw_ * bw_) - (ax_ * bx_)) - (ay_ * by_)) - (az_ * bz_)), ((((aw_ * bx_) + (ax_ * bw_)) + (ay_ * bz_)) - (az_ * by_)), ((((aw_ * by_) - (ax_ * bz_)) + (ay_ * bw_)) + (az_ * bx_)), ((((aw_ * bz_) + (ax_ * by_)) - (ay_ * bx_)) + (az_ * bw_)) };
	}
}

// core/quat.lua:40 quat.fromAxisAngle
static struct R_quat_fromAxisAngle quat_fromAxisAngle(Ctx *restrict X, double ax_, double ay_, double az_, double angle_) {
	double h_ = (angle_ * 0.5);
	double s_ = sin(h_);
	{
		return (struct R_quat_fromAxisAngle){ cos(h_), (ax_ * s_), (ay_ * s_), (az_ * s_) };
	}
}

// core/quat.lua:58 quat.toMatrix
static struct R_quat_toMatrix quat_toMatrix(Ctx *restrict X, double w_, double x_, double y_, double z_) {
	double xx_ = (x_ * x_);
	double yy_ = (y_ * y_);
	double zz_ = (z_ * z_);
	double xy_ = (x_ * y_);
	double xz_ = (x_ * z_);
	double yz_ = (y_ * z_);
	double wx_ = (w_ * x_);
	double wy_ = (w_ * y_);
	double wz_ = (w_ * z_);
	{
		return (struct R_quat_toMatrix){ (1.0 - (2.0 * ((yy_ + zz_)))), (2.0 * ((xy_ - wz_))), (2.0 * ((xz_ + wy_))), (2.0 * ((xy_ + wz_))), (1.0 - (2.0 * ((xx_ + zz_)))), (2.0 * ((yz_ - wx_))), (2.0 * ((xz_ - wy_))), (2.0 * ((yz_ + wx_))), (1.0 - (2.0 * ((xx_ + yy_)))) };
	}
}

// core/piece.lua:150 piece.rodDistance
static struct R_piece_rodDistance piece_rodDistance(Ctx *restrict X, Body *b_, double x_, double y_, double z_) {
	double ux_ = b_->r13;
	double uy_ = b_->r23;
	double uz_ = b_->r33;
	{
		double t1 = (x_ - b_->x);
		double t2 = (y_ - b_->y);
		double t3 = (z_ - b_->z);
		x_ = t1;
		y_ = t2;
		z_ = t3;
	}
	double h_ = (((x_ * ux_) + (y_ * uy_)) + (z_ * uz_));
	double px_ = (x_ - (h_ * ux_));
	double py_ = (y_ - (h_ * uy_));
	double pz_ = (z_ - (h_ * uz_));
	double r_ = sqrt((((px_ * px_) + (py_ * py_)) + (pz_ * pz_)));
	double side_ = (r_ - b_->rc);
	double endGap_ = (fabs(h_) - b_->ec);
	int64_t sign_ = ((h_ < 0.0) ? -(1) : 1);
	if (((side_ > 0.0) && (endGap_ > 0.0))) {
		double d_ = sqrt(((side_ * side_) + (endGap_ * endGap_)));
		double a_ = (side_ / ((d_ * r_)));
		double c_ = (((double)(sign_) * endGap_) / d_);
		{
			return (struct R_piece_rodDistance){ (d_ - b_->rim), ((a_ * px_) + (c_ * ux_)), ((a_ * py_) + (c_ * uy_)), ((a_ * pz_) + (c_ * uz_)) };
		}
	}
	if ((endGap_ >= side_)) {
		{
			return (struct R_piece_rodDistance){ (endGap_ - b_->rim), ((double)(sign_) * ux_), ((double)(sign_) * uy_), ((double)(sign_) * uz_) };
		}
	}
	if ((r_ < 1e-12)) {
		if ((fabs(ux_) < 0.9)) {
			double d_1 = sqrt(((uy_ * uy_) + (uz_ * uz_)));
			{
				return (struct R_piece_rodDistance){ (side_ - b_->rim), 0.0, (uz_ / d_1), (-(uy_) / d_1) };
			}
		}
		double d_2 = sqrt(((ux_ * ux_) + (uy_ * uy_)));
		{
			return (struct R_piece_rodDistance){ (side_ - b_->rim), (uy_ / d_2), (-(ux_) / d_2), 0.0 };
		}
	}
	{
		return (struct R_piece_rodDistance){ (side_ - b_->rim), (px_ / r_), (py_ / r_), (pz_ / r_) };
	}
}

// core/piece.lua:180 piece.extent
static double piece_extent(Ctx *restrict X, Body *b_, double x_, double y_, double z_) {
	double r_ = ({ double t1 = b_->sideRadius; !isnil(t1) ? t1 : 0.0; });
	double e_ = ({ double t2 = b_->endRadius; !isnil(t2) ? t2 : 0.0; });
	{
		return (((((((b_->hx - r_)) * fabs(x_)) + (((b_->hy - r_)) * fabs(y_))) + (((b_->hz - e_)) * fabs(z_))) + (((r_ - e_)) * sqrt(((x_ * x_) + (y_ * y_))))) + (e_ * sqrt((((x_ * x_) + (y_ * y_)) + (z_ * z_)))));
	}
}

// core/piece.lua:188 piece.corner
static struct R_piece_corner piece_corner(Ctx *restrict X, Body *b_, double x_, double y_, double z_) {
	if ((((fabs(x_) < 1e-12) || (fabs(y_) < 1e-12)) || (fabs(z_) < 1e-12))) {
		{
			return (struct R_piece_corner){ NIL, NIL, NIL };
		}
	}
	double r_ = b_->sideRadius;
	double e_ = b_->endRadius;
	double d_ = (e_ + (((r_ - e_)) / sqrt(((x_ * x_) + (y_ * y_)))));
	{
		return (struct R_piece_corner){ ((((x_ < 0.0) ? (r_ - b_->hx) : (b_->hx - r_))) + (x_ * d_)), ((((y_ < 0.0) ? (r_ - b_->hy) : (b_->hy - r_))) + (y_ * d_)), ((((z_ < 0.0) ? (e_ - b_->hz) : (b_->hz - e_))) + (z_ * e_)) };
	}
}

// core/piece.lua:199 piece.distance
static struct R_piece_distance_199 piece_distance_199(Ctx *restrict X, double x_, double y_, double z_, double hx_, double hy_, double hz_, double dr_, double e_) {
	double a_ = 1.0;
	double c_ = 1.0;
	int64_t s_ = 1;
	if ((x_ < 0.0)) {
		{
			double t1 = -(x_);
			int64_t t2 = -(1);
			x_ = t1;
			a_ = (double)(t2);
		}
	}
	if ((y_ < 0.0)) {
		{
			double t3 = -(y_);
			int64_t t4 = -(1);
			y_ = t3;
			c_ = (double)(t4);
		}
	}
	if ((z_ < 0.0)) {
		{
			double t5 = -(z_);
			int64_t t6 = -(1);
			z_ = t5;
			s_ = t6;
		}
	}
	double u_ = (x_ - hx_);
	double v_ = (y_ - hy_);
	double w_ = (z_ - hz_);
	double d_ = NIL;
	if (((u_ > 0.0) && (v_ > 0.0))) {
		d_ = sqrt(((u_ * u_) + (v_ * v_)));
		{
			double t7 = (a_ * ((u_ / d_)));
			double t8 = (c_ * ((v_ / d_)));
			a_ = t7;
			c_ = t8;
		}
	} else if ((u_ >= v_)) {
		{
			double t9 = u_;
			d_ = t9;
			c_ = 0.0;
		}
	} else {
		{
			double t10 = v_;
			d_ = t10;
			a_ = 0.0;
		}
	}
	d_ = (d_ - dr_);
	if (((d_ > 0.0) && (w_ > 0.0))) {
		double l_ = sqrt(((d_ * d_) + (w_ * w_)));
		{
			return (struct R_piece_distance_199){ (l_ - e_), ((a_ * d_) / l_), ((c_ * d_) / l_), (((double)(s_) * w_) / l_) };
		}
	}
	if ((w_ > d_)) {
		{
			return (struct R_piece_distance_199){ (w_ - e_), 0.0, 0.0, (double)(s_) };
		}
	}
	{
		return (struct R_piece_distance_199){ (d_ - e_), a_, c_, 0.0 };
	}
}

// core/piece.lua:226 piece.ramp
static struct R_piece_ramp piece_ramp(Ctx *restrict X, Crown *p_, double h_, double u_, double v_, int64_t sx_, int64_t sy_, double y_) {
	double s_ = p_->slope;
	double weight_ = (1.0 + (s_ * s_));
	double t_ = (((h_ + (s_ * u_))) / weight_);
	if (((s_ * dmin(t_, p_->depth)) > v_)) {
		t_ = (((h_ + (s_ * ((u_ + v_))))) / ((1.0 + ((2.0 * s_) * s_))));
	}
	double w_ = fabs(y_);
	double lip_ = (p_->a - p_->e);
	double side_ = p_->a;
	if (((w_ > lip_) && (t_ > (p_->depth - p_->e)))) {
		double lo_ = 0.0;
		double hi_ = (3.141592653589793238462643383279502884 / 2.0);
		for (int64_t __ = 1, e1 = 21; __ <= e1; __++) {
			double a_ = (((lo_ + hi_)) / 2.0);
			double sn_ = sin(a_);
			double cs_ = cos(a_);
			double slope_ = (((weight_ * ((((p_->depth - p_->e) + (p_->e * sn_)) - t_))) * cs_) + (dmax(0.0, ((w_ - lip_) - (p_->e * cs_))) * sn_));
			if ((slope_ < 0.0)) {
				lo_ = a_;
			} else {
				hi_ = a_;
			}
		}
		double a_1 = (((lo_ + hi_)) / 2.0);
		{
			double t2 = ((p_->depth - p_->e) + (p_->e * sin(a_1)));
			double t3 = (lip_ + (p_->e * cos(a_1)));
			t_ = t2;
			side_ = t3;
		}
	} else {
		t_ = dmin(t_, p_->depth);
	}
	double a_2 = ((double)(sx_) * dmax(0.0, ((s_ * t_) - u_)));
	double b_ = ((double)(sy_) * dmax(0.0, ((s_ * t_) - v_)));
	double f_ = (h_ - t_);
	if ((w_ > side_)) {
		b_ = ((y_ < 0.0) ? (side_ - w_) : (w_ - side_));
	}
	double q_ = sqrt((((a_2 * a_2) + (b_ * b_)) + (f_ * f_)));
	if ((q_ == 0.0)) {
		{
			return (struct R_piece_ramp){ 0.0, 0.0, 0.0, 1.0 };
		}
	}
	{
		return (struct R_piece_ramp){ q_, (a_2 / q_), (b_ / q_), (f_ / q_) };
	}
}

// core/piece.lua:261 piece.opposite
static struct R_piece_opposite piece_opposite(Ctx *restrict X, Crown *p_, double x_, double y_, double z_, int acrossY_) {
	if (acrossY_) {
		{
			double t1 = y_;
			double t2 = x_;
			x_ = t1;
			y_ = t2;
		}
	}
	double h_ = (z_ - p_->base);
	double u_ = (fabs(x_) - p_->groove);
	double v_ = (fabs(y_) - p_->groove);
	if ((h_ <= (p_->slope * fabs(u_)))) {
		return (struct R_piece_opposite){ NIL, NIL, NIL, NIL };
	}
	int64_t sx_ = (int64_t)((uint64_t)((((x_ < 0.0) ? -(1) : 1))) * (uint64_t)((((u_ < 0.0) ? -(1) : 1))));
	int64_t sy_ = (int64_t)((uint64_t)((((y_ < 0.0) ? -(1) : 1))) * (uint64_t)((((v_ < 0.0) ? 1 : -(1)))));
	struct R_piece_ramp t3 = piece_ramp(X, p_, h_, -(fabs(u_)), fabs(v_), sx_, sy_, y_);
	double q_ = t3.v1;
	double a_ = t3.v2;
	double b_ = t3.v3;
	double f_ = t3.v4;
	if (acrossY_) {
		{
			return (struct R_piece_opposite){ q_, b_, a_, f_ };
		}
	}
	{
		return (struct R_piece_opposite){ q_, a_, b_, f_ };
	}
}

// core/piece.lua:276 piece.crownDistance
static struct R_piece_crownDistance piece_crownDistance(Ctx *restrict X, Crown *p_, double x_, double y_, double z_, double d_, double nx_, double ny_, double nz_) {
	double c_ = p_->groove;
	double s_ = p_->slope;
	double h_ = (z_ - p_->base);
	if ((d_ >= 0.0)) {
		double g_ = (s_ * ((h_ - (d_ * nz_))));
		if (((fabs((fabs((x_ - (d_ * nx_))) - c_)) >= g_) && (fabs((fabs((y_ - (d_ * ny_))) - c_)) >= g_))) {
			{
				return (struct R_piece_crownDistance){ d_, nx_, ny_, nz_ };
			}
		}
	} else if ((h_ <= d_)) {
		{
			return (struct R_piece_crownDistance){ d_, nx_, ny_, nz_ };
		}
	}
	double u_ = fabs((fabs(x_) - c_));
	double v_ = fabs((fabs(y_) - c_));
	int swap_ = (u_ > v_);
	if (swap_) {
		{
			double t1 = y_;
			double t2 = x_;
			double t3 = v_;
			double t4 = u_;
			x_ = t1;
			y_ = t2;
			u_ = t3;
			v_ = t4;
		}
	}
	int64_t sx_ = (int64_t)((uint64_t)((((x_ < 0.0) ? -(1) : 1))) * (uint64_t)((((fabs(x_) < c_) ? 1 : -(1)))));
	int64_t sy_ = (int64_t)((uint64_t)((((y_ < 0.0) ? -(1) : 1))) * (uint64_t)((((fabs(y_) < c_) ? 1 : -(1)))));
	if (((d_ <= 0.0) && (u_ >= (s_ * h_)))) {
		double q_ = NIL;
		double a_ = NIL;
		double b_ = NIL;
		if (((h_ + (s_ * u_)) < 0.0)) {
			q_ = -(sqrt(((u_ * u_) + (h_ * h_))));
			{
				double t5 = (((double)(-(sx_)) * u_) / q_);
				double t6 = (h_ / q_);
				a_ = t5;
				b_ = t6;
			}
		} else {
			double scale_ = (1.0 / sqrt((1.0 + (s_ * s_))));
			{
				double t7 = ((((s_ * h_) - u_)) * scale_);
				double t8 = ((double)(sx_) * scale_);
				double t9 = (s_ * scale_);
				q_ = t7;
				a_ = t8;
				b_ = t9;
			}
		}
		if ((q_ <= d_)) {
			{
				return (struct R_piece_crownDistance){ d_, nx_, ny_, nz_ };
			}
		}
		if (swap_) {
			{
				return (struct R_piece_crownDistance){ q_, 0.0, a_, b_ };
			}
		}
		{
			return (struct R_piece_crownDistance){ q_, a_, 0.0, b_ };
		}
	}
	struct R_piece_ramp t10 = piece_ramp(X, p_, h_, u_, v_, sx_, sy_, y_);
	double q_1 = t10.v1;
	double a_1 = t10.v2;
	double b_1 = t10.v3;
	double f_ = t10.v4;
	if ((q_1 == 0.0)) {
		{
			return (struct R_piece_crownDistance){ d_, nx_, ny_, nz_ };
		}
	}
	if (swap_) {
		{
			return (struct R_piece_crownDistance){ q_1, b_1, a_1, f_ };
		}
	}
	{
		return (struct R_piece_crownDistance){ q_1, a_1, b_1, f_ };
	}
}

// core/piece.lua:312 piece.tip
static struct R_piece_tip piece_tip(Ctx *restrict X, Crown *p_, int64_t i_, int64_t j_, double x_, double y_, double z_, int64_t sx_, int64_t sy_) {
	int ex_ = (i_ == sx_);
	int ey_ = (j_ == sy_);
	double u_ = fabs(x_);
	double v_ = fabs(y_);
	double rise_ = (z_ - (p_->slope * ((((ex_ ? 0.0 : u_)) + ((ey_ ? 0.0 : v_))))));
	if ((rise_ <= 0.0)) {
		{
			return (struct R_piece_tip){ NIL, NIL, NIL };
		}
	}
	double a_ = (p_->a - p_->e);
	double b_ = (p_->a - p_->e);
	double h_ = p_->h;
	if ((ex_ && ey_)) {
		double l_ = sqrt(((u_ * u_) + (v_ * v_)));
		if ((l_ == 0.0)) {
			a_ = ((p_->a - p_->r) + (((p_->r - p_->e)) * sqrt(0.5)));
			b_ = a_;
		} else {
			double d_ = (p_->e + (((p_->r - p_->e)) / l_));
			{
				double t1 = ((p_->a - p_->r) + (u_ * d_));
				double t2 = ((p_->a - p_->r) + (v_ * d_));
				double t3 = ((p_->h - p_->e) + (z_ * p_->e));
				a_ = t1;
				b_ = t2;
				h_ = t3;
			}
		}
	} else if ((ex_ || ey_)) {
		double side_ = ({ double t4 = (ex_ ? u_ : NIL); !isnil(t4) ? t4 : v_; });
		double q_ = (p_->e / sqrt(((side_ * side_) + (rise_ * rise_))));
		h_ = ((p_->h - p_->e) + (q_ * rise_));
		if (ex_) {
			a_ = (a_ + (q_ * side_));
		} else {
			b_ = (b_ + (q_ * side_));
		}
	}
	double g_ = (p_->slope * ((h_ - p_->base)));
	if (!(ex_)) {
		a_ = ((({ double t5 = ((i_ == 0) ? p_->groove : NIL); !isnil(t5) ? t5 : -(p_->groove); })) - g_);
	}
	if (!(ey_)) {
		b_ = ((({ double t6 = ((j_ == 0) ? p_->groove : NIL); !isnil(t6) ? t6 : -(p_->groove); })) - g_);
	}
	{
		return (struct R_piece_tip){ ((double)(sx_) * a_), ((double)(sy_) * b_), h_ };
	}
}

// core/piece.lua:339 piece.distance
static struct R_piece_distance_339 piece_distance_339(Ctx *restrict X, Body *b_, double x_, double y_, double z_) {
	double r_ = ({ double t1 = b_->sideRadius; !isnil(t1) ? t1 : 0.0; });
	double e_ = ({ double t2 = b_->endRadius; !isnil(t2) ? t2 : 0.0; });
	if (((b_->crown) != NULL && (z_ > (b_->crown->base - b_->hx)))) {
		{
			struct R_piece_crownDistance t3 = ({ struct R_piece_distance_199 t4 = piece_distance_199(X, x_, y_, z_, (b_->hx - r_), (b_->hy - r_), (b_->hz - e_), (r_ - e_), e_); piece_crownDistance(X, b_->crown, x_, y_, z_, t4.v1, t4.v2, t4.v3, t4.v4); });
			return (struct R_piece_distance_339){ t3.v1, t3.v2, t3.v3, t3.v4 };
		}
	}
	{
		struct R_piece_distance_199 t6 = piece_distance_199(X, x_, y_, z_, (b_->hx - r_), (b_->hy - r_), (b_->hz - e_), (r_ - e_), e_);
		return (struct R_piece_distance_339){ t6.v1, t6.v2, t6.v3, t6.v4 };
	}
}

// core/piece.lua:351 piece.nextCut
static double piece_nextCut(Ctx *restrict X, double x_, double u_, double c_, double lo_, double hi_) {
	if ((u_ != 0.0)) {
		double a_ = (((-(c_) - x_)) / u_);
		double b_ = (((c_ - x_)) / u_);
		if (((a_ > lo_) && (a_ < hi_))) {
			hi_ = a_;
		}
		if (((b_ > lo_) && (b_ < hi_))) {
			hi_ = b_;
		}
	}
	{
		return hi_;
	}
}

// core/piece.lua:359 piece.crownNearest
static struct R_piece_crownNearest piece_crownNearest(Ctx *restrict X, Body *b_, double x_, double y_, double z_, double ux_, double uy_, double uz_, double lo_, double hi_) {
	double c_ = b_->crown->groove;
	double best_ = HUGE_VAL;
	double t_ = NIL;
	double a_ = NIL;
	double v_ = NIL;
	double w_ = NIL;
	for (;;) {
		double stop_ = piece_nextCut(X, x_, ux_, c_, lo_, piece_nextCut(X, y_, uy_, c_, lo_, hi_));
		double l_ = lo_;
		double r_ = stop_;
		for (int64_t i_ = 1, e3 = 20; i_ <= e3; i_++) {
			double s_ = ({ double t4 = ({ double t5 = ((i_ == 1) ? l_ : NIL); !isnil(t5) ? t5 : ((i_ == 2) ? r_ : NIL); }); !isnil(t4) ? t4 : (((l_ + r_)) / 2.0); });
			struct R_piece_distance_339 t6 = piece_distance_339(X, b_, (x_ + (s_ * ux_)), (y_ + (s_ * uy_)), (z_ + (s_ * uz_)));
			double d_ = t6.v1;
			double dx_ = t6.v2;
			double dy_ = t6.v3;
			double dz_ = t6.v4;
			if ((d_ < best_)) {
				{
					double t8 = d_;
					double t9 = s_;
					double t10 = dx_;
					double t11 = dy_;
					double t12 = dz_;
					best_ = t8;
					t_ = t9;
					a_ = t10;
					v_ = t11;
					w_ = t12;
				}
			}
			if ((i_ > 2)) {
				double slope_ = (((dx_ * ux_) + (dy_ * uy_)) + (dz_ * uz_));
				if ((slope_ == 0.0)) {
					break;
				}
				if ((slope_ < 0.0)) {
					l_ = s_;
				} else {
					r_ = s_;
				}
			}
		}
		lo_ = stop_;
		if ((lo_ >= hi_)) break;
	}
	{
		return (struct R_piece_crownNearest){ t_, best_, a_, v_, w_ };
	}
}

// core/piece.lua:387 piece.nearest
static struct R_piece_nearest piece_nearest(Ctx *restrict X, Body *b_, double x_, double y_, double z_, double ux_, double uy_, double uz_, double lo_, double hi_, int bracketed_) {
	if (((b_->crown) != NULL && (dmax((z_ + (lo_ * uz_)), (z_ + (hi_ * uz_))) > (b_->crown->base - b_->hx)))) {
		{
			struct R_piece_crownNearest t1 = piece_crownNearest(X, b_, x_, y_, z_, ux_, uy_, uz_, lo_, hi_);
			return (struct R_piece_nearest){ t1.v1, t1.v2, t1.v3, t1.v4, t1.v5 };
		}
	}
	double r_ = ({ double t3 = b_->sideRadius; !isnil(t3) ? t3 : 0.0; });
	double e_ = ({ double t4 = b_->endRadius; !isnil(t4) ? t4 : 0.0; });
	double hx_ = (b_->hx - r_);
	double hy_ = (b_->hy - r_);
	double hz_ = (b_->hz - e_);
	double dr_ = (r_ - e_);
	double d_ = NIL;
	double a_ = NIL;
	double c_ = NIL;
	double f_ = NIL;
	if (!(bracketed_)) {
		{
			struct R_piece_distance_199 t5 = piece_distance_199(X, (x_ + (lo_ * ux_)), (y_ + (lo_ * uy_)), (z_ + (lo_ * uz_)), hx_, hy_, hz_, dr_, e_);
			d_ = t5.v1;
			a_ = t5.v2;
			c_ = t5.v3;
			f_ = t5.v4;
		}
		if (((((a_ * ux_) + (c_ * uy_)) + (f_ * uz_)) >= 0.0)) {
			{
				return (struct R_piece_nearest){ lo_, d_, a_, c_, f_ };
			}
		}
		{
			struct R_piece_distance_199 t7 = piece_distance_199(X, (x_ + (hi_ * ux_)), (y_ + (hi_ * uy_)), (z_ + (hi_ * uz_)), hx_, hy_, hz_, dr_, e_);
			d_ = t7.v1;
			a_ = t7.v2;
			c_ = t7.v3;
			f_ = t7.v4;
		}
		if (((((a_ * ux_) + (c_ * uy_)) + (f_ * uz_)) <= 0.0)) {
			{
				return (struct R_piece_nearest){ hi_, d_, a_, c_, f_ };
			}
		}
	}
	for (int64_t __ = 1, e9 = 17; __ <= e9; __++) {
		double t_ = (((lo_ + hi_)) / 2.0);
		{
			struct R_piece_distance_199 t10 = piece_distance_199(X, (x_ + (t_ * ux_)), (y_ + (t_ * uy_)), (z_ + (t_ * uz_)), hx_, hy_, hz_, dr_, e_);
			d_ = t10.v1;
			a_ = t10.v2;
			c_ = t10.v3;
			f_ = t10.v4;
		}
		double slope_ = (((a_ * ux_) + (c_ * uy_)) + (f_ * uz_));
		if ((fabs(slope_) < 1e-14)) {
			{
				return (struct R_piece_nearest){ t_, d_, a_, c_, f_ };
			}
		}
		if ((slope_ < 0.0)) {
			lo_ = t_;
		} else {
			hi_ = t_;
		}
	}
	double t_1 = (((lo_ + hi_)) / 2.0);
	{
		struct R_piece_distance_199 t12 = piece_distance_199(X, (x_ + (t_1 * ux_)), (y_ + (t_1 * uy_)), (z_ + (t_1 * uz_)), hx_, hy_, hz_, dr_, e_);
		return (struct R_piece_nearest){ t_1, t12.v1, t12.v2, t12.v3, t12.v4 };
	}
}

// core/body.lua:226 body.updateDerived
static void body_updateDerived(Ctx *restrict X, Body *b_) {
	struct R_quat_toMatrix t1 = quat_toMatrix(X, b_->qw, b_->qx, b_->qy, b_->qz);
	double r11_ = t1.v1;
	double r12_ = t1.v2;
	double r13_ = t1.v3;
	double r21_ = t1.v4;
	double r22_ = t1.v5;
	double r23_ = t1.v6;
	double r31_ = t1.v7;
	double r32_ = t1.v8;
	double r33_ = t1.v9;
	{
		double t3 = r11_;
		double t4 = r12_;
		double t5 = r13_;
		double t6 = r21_;
		double t7 = r22_;
		double t8 = r23_;
		double t9 = r31_;
		double t10 = r32_;
		double t11 = r33_;
		b_->r11 = t3;
		b_->r12 = t4;
		b_->r13 = t5;
		b_->r21 = t6;
		b_->r22 = t7;
		b_->r23 = t8;
		b_->r31 = t9;
		b_->r32 = t10;
		b_->r33 = t11;
	}
	double a_ = b_->iIx;
	double c_ = b_->iIy;
	double e_ = b_->iIz;
	b_->i11 = ((((r11_ * r11_) * a_) + ((r12_ * r12_) * c_)) + ((r13_ * r13_) * e_));
	b_->i12 = ((((r11_ * r21_) * a_) + ((r12_ * r22_) * c_)) + ((r13_ * r23_) * e_));
	b_->i13 = ((((r11_ * r31_) * a_) + ((r12_ * r32_) * c_)) + ((r13_ * r33_) * e_));
	b_->i22 = ((((r21_ * r21_) * a_) + ((r22_ * r22_) * c_)) + ((r23_ * r23_) * e_));
	b_->i23 = ((((r21_ * r31_) * a_) + ((r22_ * r32_) * c_)) + ((r23_ * r33_) * e_));
	b_->i33 = ((((r31_ * r31_) * a_) + ((r32_ * r32_) * c_)) + ((r33_ * r33_) * e_));
}

// core/body.lua:254 body.freeTurn
static void body_freeTurn(Ctx *restrict X, Body *b_, double wx_, double wy_, double wz_, double dt_) {
	double ax_ = b_->r13;
	double ay_ = b_->r23;
	double az_ = b_->r33;
	double turn_ = (((1.0 - (b_->Iz / b_->Ix))) * ((((wx_ * ax_) + (wy_ * ay_)) + (wz_ * az_))));
	double x_ = (wx_ - (turn_ * ax_));
	double y_ = (wy_ - (turn_ * ay_));
	double z_ = (wz_ - (turn_ * az_));
	double rate_ = sqrt((((x_ * x_) + (y_ * y_)) + (z_ * z_)));
	if ((rate_ == 0.0)) {
		return;
	}
	struct R_quat_fromAxisAngle t1 = quat_fromAxisAngle(X, (x_ / rate_), (y_ / rate_), (z_ / rate_), (rate_ * dt_));
	double qw_ = t1.v1;
	double qx_ = t1.v2;
	double qy_ = t1.v3;
	double qz_ = t1.v4;
	{
		struct R_quat_mul t3 = quat_mul(X, qw_, qx_, qy_, qz_, b_->qw, b_->qx, b_->qy, b_->qz);
		qw_ = t3.v1;
		qx_ = t3.v2;
		qy_ = t3.v3;
		qz_ = t3.v4;
	}
	if ((turn_ != 0.0)) {
		{
			struct R_quat_mul t5 = ({ struct R_quat_fromAxisAngle t6 = quat_fromAxisAngle(X, 0.0, 0.0, 1.0, (turn_ * dt_)); quat_mul(X, qw_, qx_, qy_, qz_, t6.v1, t6.v2, t6.v3, t6.v4); });
			qw_ = t5.v1;
			qx_ = t5.v2;
			qy_ = t5.v3;
			qz_ = t5.v4;
		}
	}
	{
		struct R_quat_normalize t8 = quat_normalize(X, qw_, qx_, qy_, qz_);
		b_->qw = t8.v1;
		b_->qx = t8.v2;
		b_->qy = t8.v3;
		b_->qz = t8.v4;
	}
	body_updateDerived(X, b_);
	{
		double t11 = (x_ + (turn_ * b_->r13));
		double t12 = (y_ + (turn_ * b_->r23));
		double t13 = (z_ + (turn_ * b_->r33));
		b_->wx = t11;
		b_->wy = t12;
		b_->wz = t13;
	}
}

// core/body.lua:271 body.invInertiaMul
static struct R_body_invInertiaMul body_invInertiaMul(Ctx *restrict X, Body *b_, double x_, double y_, double z_) {
	{
		return (struct R_body_invInertiaMul){ (((b_->i11 * x_) + (b_->i12 * y_)) + (b_->i13 * z_)), (((b_->i12 * x_) + (b_->i22 * y_)) + (b_->i23 * z_)), (((b_->i13 * x_) + (b_->i23 * y_)) + (b_->i33 * z_)) };
	}
}

// core/body.lua:302 body.lowestZ
static double body_lowestZ(Ctx *restrict X, Body *b_) {
	if (!isnil(b_->sideRadius)) {
		{
			return (b_->z - piece_extent(X, b_, b_->r31, b_->r32, b_->r33));
		}
	}
	if ((b_->shape == 1)) {
		double c_ = ({ double t2 = b_->bevel; !isnil(t2) ? t2 : 0.0; });
		if ((c_ > 0.0)) {
			double a_ = fabs(b_->r31);
			double e_ = fabs(b_->r32);
			double p_ = ((b_->hx * a_) + (((b_->hy - c_)) * e_));
			double q_ = ((((b_->hx - c_)) * a_) + (b_->hy * e_));
			{
				return ((b_->z - (b_->hz * fabs(b_->r33))) - (({ double t3 = (((p_ > q_)) ? p_ : NIL); !isnil(t3) ? t3 : q_; })));
			}
		}
		{
			return (b_->z - ((((b_->hx * fabs(b_->r31)) + (b_->hy * fabs(b_->r32))) + (b_->hz * fabs(b_->r33)))));
		}
	}
	if (((({ double t4 = b_->rim; !isnil(t4) ? t4 : 0.0; })) > 0.0)) {
		double u_ = fabs(b_->r33);
		{
			return (((b_->z - (b_->ec * u_)) - (b_->rc * sqrt(dmax(0.0, (1.0 - (u_ * u_)))))) - b_->rim);
		}
	}
	{
		return ((b_->z - (b_->hl * fabs(b_->r33))) - b_->r);
	}
}

// core/body.lua:331 body.wouldFall
static int body_wouldFall(Ctx *restrict X, Body *b_, double r31_, double r32_, double r33_) {
	if (!(!isnil(r31_))) {
		{
			double t1 = b_->r31;
			double t2 = b_->r32;
			double t3 = b_->r33;
			r31_ = t1;
			r32_ = t2;
			r33_ = t3;
		}
	}
	double up_ = fabs(r33_);
	double a_ = fabs(r31_);
	double e_ = fabs(r32_);
	if (!isnil(b_->sideRadius)) {
		double r_ = b_->sideRadius;
		double f_ = b_->endRadius;
		double x_ = dmax(0.0, ((((b_->hz - f_)) * a_) - (((b_->hx - r_)) * up_)));
		double y_ = dmax(0.0, ((((b_->hz - f_)) * e_) - (((b_->hy - r_)) * up_)));
		{
			return (((x_ * x_) + (y_ * y_)) > sq(((((r_ - f_)) * up_))));
		}
	}
	if ((((({ double t4 = b_->bevel; !isnil(t4) ? t4 : 0.0; })) > 0.0) && ((b_->hz * ((a_ + e_))) > ((((b_->hx + b_->hy) - b_->bevel)) * up_)))) {
		{
			return 1;
		}
	}
	{
		return (((b_->hz * a_) > (b_->hx * up_)) || ((b_->hz * e_) > (b_->hy * up_)));
	}
}

// core/roundcontact.lua:21 roundcontact.arc
static struct R_roundcontact_arc roundcontact_arc(Ctx *restrict X, double u_, double v_, double w_, double r_, double e_, double flat_) {
	double x_ = dmax(0.0, u_);
	double y_ = dmax(0.0, v_);
	double bias_ = dmax(0.0, (flat_ - sqrt(((x_ * x_) + (y_ * y_)))));
	{
		double t1 = (x_ + bias_);
		double t2 = (y_ + bias_);
		x_ = t1;
		y_ = t2;
	}
	double inv_ = (1.0 / sqrt(((x_ * x_) + (y_ * y_))));
	{
		double t3 = (x_ * inv_);
		double t4 = (y_ * inv_);
		x_ = t3;
		y_ = t4;
	}
	double radial_ = dmax(0.0, ((u_ * x_) + (v_ * y_)));
	double axial_ = dmax(0.0, w_);
	if (((radial_ == 0.0) && (axial_ == 0.0))) {
		axial_ = 1.0;
	}
	double scale_ = (e_ / sqrt(((radial_ * radial_) + (axial_ * axial_))));
	double arm_ = ((r_ - e_) + (radial_ * scale_));
	{
		return (struct R_roundcontact_arc){ (arm_ * x_), (arm_ * y_), (scale_ * axial_) };
	}
}

// core/roundcontact.lua:37 roundcontact.ground
static void roundcontact_ground(Ctx *restrict X, Body *b_, double margin_, double *sx_, double *sy_, double *sz_) {
	double r_ = b_->sideRadius;
	double e_ = b_->endRadius;
	double hx_ = (b_->hx - r_);
	double hy_ = (b_->hy - r_);
	double hz_ = (b_->hz - e_);
	double a_ = b_->r31;
	double c_ = b_->r32;
	double xy_ = sqrt(((a_ * a_) + (c_ * c_)));
	double flat_ = (1e-6 / r_);
	double dx_ = 0.0;
	double dy_ = 0.0;
	if ((xy_ >= flat_)) {
		{
			double t1 = ((-(((r_ - e_))) * a_) / xy_);
			double t2 = ((-(((r_ - e_))) * c_) / xy_);
			dx_ = t1;
			dy_ = t2;
		}
	}
	for (int64_t k_ = 1, e3 = 8; k_ <= e3; k_++) {
		double u_ = (-(sx_[IDX(k_, CAP_small)]) * a_);
		double v_ = (-(sy_[IDX(k_, CAP_small)]) * c_);
		double w_ = (-(sz_[IDX(k_, CAP_small)]) * b_->r33);
		if (((((((b_->z - (hx_ * u_)) - (hy_ * v_)) - (hz_ * w_)) - (((r_ - e_)) * xy_)) - e_) < margin_)) {
			double x_ = ((sx_[IDX(k_, CAP_small)] * hx_) + dx_);
			double y_ = ((sy_[IDX(k_, CAP_small)] * hy_) + dy_);
			double z_ = (sz_[IDX(k_, CAP_small)] * hz_);
			double gap_ = ((((b_->z + (a_ * x_)) + (c_ * y_)) + (b_->r33 * z_)) - e_);
			if (((((xy_ < flat_) || (u_ < 0.0)) || (v_ < 0.0)) || (w_ < 0.0))) {
				struct R_roundcontact_arc t4 = roundcontact_arc(X, u_, v_, w_, r_, e_, flat_);
				double ax_ = t4.v1;
				double ay_ = t4.v2;
				double az_ = t4.v3;
				{
					double t6 = (sx_[IDX(k_, CAP_small)] * ((hx_ + ax_)));
					double t7 = (sy_[IDX(k_, CAP_small)] * ((hy_ + ay_)));
					double t8 = (sz_[IDX(k_, CAP_small)] * ((hz_ + az_)));
					x_ = t6;
					y_ = t7;
					z_ = t8;
				}
				gap_ = (((b_->z + (a_ * x_)) + (c_ * y_)) + (b_->r33 * z_));
			}
			if ((gap_ < margin_)) {
				int64_t i_ = (X->collide_n + 1);
				X->collide_n = i_;
				{
					Body *t9 = b_;
					int64_t t10 = k_;
					X->collide_A[IDX(i_, CAP_contacts)] = t9;
					X->collide_B[IDX(i_, CAP_contacts)] = NULL;
					X->collide_slot[IDX(i_, CAP_contacts)] = t10;
				}
				X->collide_px[IDX(i_, CAP_contacts)] = (((b_->x + (b_->r11 * x_)) + (b_->r12 * y_)) + (b_->r13 * z_));
				X->collide_py[IDX(i_, CAP_contacts)] = (((b_->y + (b_->r21 * x_)) + (b_->r22 * y_)) + (b_->r23 * z_));
				{
					double t11 = gap_;
					double t12 = gap_;
					X->collide_pz[IDX(i_, CAP_contacts)] = t11;
					X->collide_sep[IDX(i_, CAP_contacts)] = t12;
				}
				{
					X->collide_nx[IDX(i_, CAP_contacts)] = 0.0;
					X->collide_ny[IDX(i_, CAP_contacts)] = 0.0;
					X->collide_nz[IDX(i_, CAP_contacts)] = 1.0;
				}
			}
		}
	}
}

// core/roundcontact.lua:79 roundcontact.searchLimit
static double roundcontact_searchLimit(Ctx *restrict X, double margin_) {
	if ((X->roundcontact_count == 0)) {
		{
			return margin_;
		}
	}
	{
		return dmin(margin_, ((X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)] + (0.00015)) + 1e-6));
	}
}

// core/roundcontact.lua:83 roundcontact.candidate
static void roundcontact_candidate(Ctx *restrict X, Body *B_, double x_, double y_, double z_, double gap_, double u_, double v_, double w_, double radius_, int64_t feature_, int64_t sign_) {
	if (((X->roundcontact_count > 0) && (gap_ > (X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)] + (0.00015))))) {
		return;
	}
	double nx_ = (((B_->r11 * u_) + (B_->r12 * v_)) + (B_->r13 * w_));
	double ny_ = (((B_->r21 * u_) + (B_->r22 * v_)) + (B_->r23 * w_));
	double nz_ = (((B_->r31 * u_) + (B_->r32 * v_)) + (B_->r33 * w_));
	int64_t i_ = (X->roundcontact_count + 1);
	X->roundcontact_count = i_;
	if (((i_ == 1) || (gap_ < (X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)] - 1e-12)))) {
		X->roundcontact_deepest = i_;
	}
	double t_ = ({ double t1 = ((sign_ == 1) ? radius_ : NIL); !isnil(t1) ? t1 : (radius_ + gap_); });
	X->roundcontact_PX[IDX(i_, CAP_cand)] = ((((B_->x + (B_->r11 * x_)) + (B_->r12 * y_)) + (B_->r13 * z_)) - (t_ * nx_));
	X->roundcontact_PY[IDX(i_, CAP_cand)] = ((((B_->y + (B_->r21 * x_)) + (B_->r22 * y_)) + (B_->r23 * z_)) - (t_ * ny_));
	X->roundcontact_PZ[IDX(i_, CAP_cand)] = ((((B_->z + (B_->r31 * x_)) + (B_->r32 * y_)) + (B_->r33 * z_)) - (t_ * nz_));
	{
		double t2 = ((double)(sign_) * nx_);
		double t3 = ((double)(sign_) * ny_);
		double t4 = ((double)(sign_) * nz_);
		double t5 = gap_;
		int64_t t6 = feature_;
		X->roundcontact_NX[IDX(i_, CAP_cand)] = t2;
		X->roundcontact_NY[IDX(i_, CAP_cand)] = t3;
		X->roundcontact_NZ[IDX(i_, CAP_cand)] = t4;
		X->roundcontact_G[IDX(i_, CAP_cand)] = t5;
		X->roundcontact_F[IDX(i_, CAP_cand)] = t6;
	}
}

// core/roundcontact.lua:102 roundcontact.edge
static void roundcontact_edge(Ctx *restrict X, int64_t i_, int64_t j_, Body *B_, double margin_, double r_, int64_t feature_, int64_t sign_, int prune_) {
	double x_ = X->roundcontact_X[IDX(i_, CAP_cand)];
	double y_ = X->roundcontact_Y[IDX(i_, CAP_cand)];
	double z_ = X->roundcontact_Z[IDX(i_, CAP_cand)];
	double u_ = (X->roundcontact_X[IDX(j_, CAP_cand)] - x_);
	double v_ = (X->roundcontact_Y[IDX(j_, CAP_cand)] - y_);
	double w_ = (X->roundcontact_Z[IDX(j_, CAP_cand)] - z_);
	int bracketed_ = 0;
	if ((!((B_->crown) != NULL) || (dmax(z_, X->roundcontact_Z[IDX(j_, CAP_cand)]) <= (B_->crown->base - B_->hx)))) {
		double a_ = (((u_ * X->roundcontact_U[IDX(i_, CAP_cand)]) + (v_ * X->roundcontact_V[IDX(i_, CAP_cand)])) + (w_ * X->roundcontact_W[IDX(i_, CAP_cand)]));
		if (((a_ >= -(1e-12)) || ((X->roundcontact_D[IDX(i_, CAP_cand)] + a_) >= margin_))) {
			return;
		}
		double b_ = (((u_ * X->roundcontact_U[IDX(j_, CAP_cand)]) + (v_ * X->roundcontact_V[IDX(j_, CAP_cand)])) + (w_ * X->roundcontact_W[IDX(j_, CAP_cand)]));
		if (((b_ <= 1e-12) || ((X->roundcontact_D[IDX(j_, CAP_cand)] - b_) >= margin_))) {
			return;
		}
		if (prune_) {
			margin_ = roundcontact_searchLimit(X, margin_);
			if ((((b_ * ((X->roundcontact_D[IDX(i_, CAP_cand)] - margin_))) - (a_ * (((X->roundcontact_D[IDX(j_, CAP_cand)] - b_) - margin_)))) > (1e-6 * ((b_ - a_))))) {
				return;
			}
			bracketed_ = ((((x_ + u_) == X->roundcontact_X[IDX(j_, CAP_cand)]) && ((y_ + v_) == X->roundcontact_Y[IDX(j_, CAP_cand)])) && ((z_ + w_) == X->roundcontact_Z[IDX(j_, CAP_cand)]));
		}
	}
	struct R_piece_nearest t2 = piece_nearest(X, B_, x_, y_, z_, u_, v_, w_, 0.0, 1.0, bracketed_);
	double t_ = t2.v1;
	double d_ = t2.v2;
	double nx_ = t2.v3;
	double ny_ = t2.v4;
	double nz_ = t2.v5;
	{
		double t4 = (x_ + (t_ * u_));
		double t5 = (y_ + (t_ * v_));
		double t6 = (z_ + (t_ * w_));
		x_ = t4;
		y_ = t5;
		z_ = t6;
	}
	if (((d_ - r_) < margin_)) {
		roundcontact_candidate(X, B_, x_, y_, z_, (d_ - r_), nx_, ny_, nz_, r_, feature_, sign_);
	}
}

// core/roundcontact.lua:129 roundcontact.crown
static void roundcontact_crown(Ctx *restrict X, Body *A_, Body *B_, double ax_, double ay_, double az_, double margin_, int64_t base_, int64_t sign_) {
	double x_ = A_->r13;
	double y_ = A_->r23;
	double z_ = A_->r33;
	double reach_ = piece_extent(X, B_, (((x_ * B_->r11) + (y_ * B_->r21)) + (z_ * B_->r31)), (((x_ * B_->r12) + (y_ * B_->r22)) + (z_ * B_->r32)), (((x_ * B_->r13) + (y_ * B_->r23)) + (z_ * B_->r33)));
	if ((((((ax_ * x_) + (ay_ * y_)) + (az_ * z_)) + A_->crown->base) > (reach_ + margin_))) {
		return;
	}
	Row *lines_ = A_->crown->edges;
	for (int64_t i_ = 1, e2 = (int64_t)(lines_)[0].v[0]; i_ <= e2; i_++) {
		Row *s_ = (&lines_[i_]);
		double dx_ = (((ax_ + (A_->r11 * s_->v[1])) + (A_->r12 * s_->v[2])) + (A_->r13 * s_->v[3]));
		double dy_ = (((ay_ + (A_->r21 * s_->v[1])) + (A_->r22 * s_->v[2])) + (A_->r23 * s_->v[3]));
		double dz_ = (((az_ + (A_->r31 * s_->v[1])) + (A_->r32 * s_->v[2])) + (A_->r33 * s_->v[3]));
		double a_ = (s_->v[4] - s_->v[1]);
		double b_ = (s_->v[5] - s_->v[2]);
		double c_ = (s_->v[6] - s_->v[3]);
		double u_ = (((A_->r11 * a_) + (A_->r12 * b_)) + (A_->r13 * c_));
		double v_ = (((A_->r21 * a_) + (A_->r22 * b_)) + (A_->r23 * c_));
		double w_ = (((A_->r31 * a_) + (A_->r32 * b_)) + (A_->r33 * c_));
		double px_ = (((B_->r11 * dx_) + (B_->r21 * dy_)) + (B_->r31 * dz_));
		double py_ = (((B_->r12 * dx_) + (B_->r22 * dy_)) + (B_->r32 * dz_));
		double pz_ = (((B_->r13 * dx_) + (B_->r23 * dy_)) + (B_->r33 * dz_));
		double vx_ = (((B_->r11 * u_) + (B_->r21 * v_)) + (B_->r31 * w_));
		double vy_ = (((B_->r12 * u_) + (B_->r22 * v_)) + (B_->r32 * w_));
		double vz_ = (((B_->r13 * u_) + (B_->r23 * v_)) + (B_->r33 * w_));
		double limit_ = roundcontact_searchLimit(X, margin_);
		if ((((fabs((px_ + (vx_ / 2.0))) <= ((B_->hx + limit_) + (fabs(vx_) / 2.0))) && (fabs((py_ + (vy_ / 2.0))) <= ((B_->hy + limit_) + (fabs(vy_) / 2.0)))) && (fabs((pz_ + (vz_ / 2.0))) <= ((B_->hz + limit_) + (fabs(vz_) / 2.0))))) {
			struct R_piece_nearest t4 = piece_nearest(X, B_, px_, py_, pz_, vx_, vy_, vz_, 0.0, 1.0, 0);
			double t_ = t4.v1;
			double d_ = t4.v2;
			double nx_ = t4.v3;
			double ny_ = t4.v4;
			double nz_ = t4.v5;
			if ((d_ < margin_)) {
				roundcontact_candidate(X, B_, (px_ + (t_ * vx_)), (py_ + (t_ * vy_)), (pz_ + (t_ * vz_)), d_, nx_, ny_, nz_, 0.0, (base_ + i_), sign_);
			}
		}
	}
}

// core/roundcontact.lua:153 roundcontact.sample
static void roundcontact_sample(Ctx *restrict X, Body *A_, Body *B_, double margin_, int64_t base_, int64_t sign_, double overlap_, double nx_, double ny_, double nz_, double shift_) {
	Row *ring_ = A_->ring;
	double r_ = ({ double t1 = A_->endRadius; !isnil(t1) ? t1 : 0.0; });
	int64_t n_ = ((ring_) != NULL ? (int64_t)(ring_)[0].v[0] : 4);
	double h_ = (A_->hz - r_);
	double ax_ = (A_->x - B_->x);
	double ay_ = (A_->y - B_->y);
	double az_ = (A_->z - B_->z);
	if (!isnil(shift_)) {
		{
			double t2 = (ax_ + (shift_ * nx_));
			double t3 = (ay_ + (shift_ * ny_));
			double t4 = (az_ + (shift_ * nz_));
			ax_ = t2;
			ay_ = t3;
			az_ = t4;
		}
	}
	int prune_ = (!isnil(((ring_) != NULL ? overlap_ : NIL)) && (n_ <= 32));
	int64_t low_ = 0;
	int64_t high_ = 0;
	if (prune_) {
		double u_ = ((double)(sign_) * ((((A_->r11 * nx_) + (A_->r21 * ny_)) + (A_->r31 * nz_))));
		double v_ = ((double)(sign_) * ((((A_->r12 * nx_) + (A_->r22 * ny_)) + (A_->r32 * nz_))));
		double w_ = ((double)(sign_) * ((((A_->r13 * nx_) + (A_->r23 * ny_)) + (A_->r33 * nz_))));
		double limit_ = ((((((overlap_ + roundcontact_searchLimit(X, margin_)) + r_) + 1e-6) - (A_->hx * fabs(u_))) - (A_->hy * fabs(v_))) - (A_->hz * fabs(w_)));
		double mid_ = (h_ * w_);
		for (int64_t i_ = 1, e6 = n_; i_ <= e6; i_++) {
			Row *p_ = (&ring_[i_]);
			double d_ = (((p_->v[1] * u_) + (p_->v[2] * v_)) - limit_);
			int64_t bit_ = (int64_t)((uint64_t)(1) << (((i_ - 1))));
			if ((d_ <= mid_)) {
				low_ = (low_ | bit_);
			}
			if ((d_ <= -(mid_))) {
				high_ = (high_ | bit_);
			}
		}
	}
	int64_t vertical_ = (low_ | high_);
	int64_t bottom_ = ((low_ | ((int64_t)((uint64_t)(low_) >> (1)))) | ((int64_t)((uint64_t)(((low_ & 1))) << (((n_ - 1))))));
	int64_t top_ = ((high_ | ((int64_t)((uint64_t)(high_) >> (1)))) | ((int64_t)((uint64_t)(((high_ & 1))) << (((n_ - 1))))));
	int64_t lower_ = (((vertical_ | bottom_) | ((int64_t)((uint64_t)(bottom_) << (1)))) | ((((int64_t)((uint64_t)(bottom_) >> (((n_ - 1))))) & 1)));
	int64_t upper_ = (((vertical_ | top_) | ((int64_t)((uint64_t)(top_) << (1)))) | ((((int64_t)((uint64_t)(top_) >> (((n_ - 1))))) & 1)));
	int64_t points_ = (lower_ | upper_);
	double br_ = ({ double t7 = B_->sideRadius; !isnil(t7) ? t7 : 0.0; });
	double be_ = ({ double t8 = B_->endRadius; !isnil(t8) ? t8 : 0.0; });
	double hx_ = (B_->hx - br_);
	double hy_ = (B_->hy - br_);
	double hz_ = (B_->hz - be_);
	double dr_ = (br_ - be_);
	double a11_ = A_->r11;
	double a12_ = A_->r12;
	double a13_ = A_->r13;
	double a21_ = A_->r21;
	double a22_ = A_->r22;
	double a23_ = A_->r23;
	double a31_ = A_->r31;
	double a32_ = A_->r32;
	double a33_ = A_->r33;
	double b11_ = B_->r11;
	double b12_ = B_->r12;
	double b13_ = B_->r13;
	double b21_ = B_->r21;
	double b22_ = B_->r22;
	double b23_ = B_->r23;
	double b31_ = B_->r31;
	double b32_ = B_->r32;
	double b33_ = B_->r33;
	for (int64_t i_1 = 1, e9 = n_; i_1 <= e9; i_1++) {
		int64_t bit_1 = (int64_t)((uint64_t)(1) << (((i_1 - 1))));
		if ((prune_ && ((points_ & bit_1) == 0))) {
			goto skip_1;
		}
		int lo_ = (!(prune_) || ((lower_ & bit_1) != 0));
		int hi_ = (!(prune_) || ((upper_ & bit_1) != 0));
		double x_ = ({ double t10 = ((ring_) != NULL ? (&ring_[i_1])->v[1] : NIL); !isnil(t10) ? t10 : (({ double t11 = ((i_1 < 3) ? A_->hx : NIL); !isnil(t11) ? t11 : -(A_->hx); })); });
		double y_ = ({ double t12 = ((ring_) != NULL ? (&ring_[i_1])->v[2] : NIL); !isnil(t12) ? t12 : (({ double t13 = ((((i_1 == 2) || (i_1 == 3))) ? A_->hy : NIL); !isnil(t13) ? t13 : -(A_->hy); })); });
		double px_ = ((ax_ + (a11_ * x_)) + (a12_ * y_));
		double py_ = ((ay_ + (a21_ * x_)) + (a22_ * y_));
		double pz_ = ((az_ + (a31_ * x_)) + (a32_ * y_));
		for (int64_t j_ = (lo_ ? i_1 : (i_1 + n_)), e14 = (hi_ ? (i_1 + n_) : i_1); j_ <= e14; j_ += n_) {
			double z_ = ((j_ == i_1) ? -(h_) : h_);
			double dx_ = (px_ + (a13_ * z_));
			double dy_ = (py_ + (a23_ * z_));
			double dz_ = (pz_ + (a33_ * z_));
			double u_1 = (((b11_ * dx_) + (b21_ * dy_)) + (b31_ * dz_));
			double v_1 = (((b12_ * dx_) + (b22_ * dy_)) + (b32_ * dz_));
			double w_1 = (((b13_ * dx_) + (b23_ * dy_)) + (b33_ * dz_));
			double d_1 = NIL;
			double nx_1 = NIL;
			double ny_1 = NIL;
			double nz_1 = NIL;
			if ((B_->crown) != NULL) {
				{
					struct R_piece_distance_339 t15 = piece_distance_339(X, B_, u_1, v_1, w_1);
					d_1 = t15.v1;
					nx_1 = t15.v2;
					ny_1 = t15.v3;
					nz_1 = t15.v4;
				}
			} else {
				{
					struct R_piece_distance_199 t17 = piece_distance_199(X, u_1, v_1, w_1, hx_, hy_, hz_, dr_, be_);
					d_1 = t17.v1;
					nx_1 = t17.v2;
					ny_1 = t17.v3;
					nz_1 = t17.v4;
				}
			}
			{
				double t19 = u_1;
				double t20 = v_1;
				double t21 = w_1;
				double t22 = (d_1 - r_);
				double t23 = nx_1;
				double t24 = ny_1;
				double t25 = nz_1;
				X->roundcontact_X[IDX(j_, CAP_cand)] = t19;
				X->roundcontact_Y[IDX(j_, CAP_cand)] = t20;
				X->roundcontact_Z[IDX(j_, CAP_cand)] = t21;
				X->roundcontact_D[IDX(j_, CAP_cand)] = t22;
				X->roundcontact_U[IDX(j_, CAP_cand)] = t23;
				X->roundcontact_V[IDX(j_, CAP_cand)] = t24;
				X->roundcontact_W[IDX(j_, CAP_cand)] = t25;
			}
			if (((d_1 - r_) < margin_)) {
				roundcontact_candidate(X, B_, u_1, v_1, w_1, (d_1 - r_), nx_1, ny_1, nz_1, r_, (base_ + j_), sign_);
			}
		}
		skip_1: ;
	}
	if (prune_) {
		margin_ = roundcontact_searchLimit(X, margin_);
	}
	for (int64_t i_2 = 1, e28 = n_; i_2 <= e28; i_2++) {
		int64_t j_1 = ((i_2 == n_) ? 1 : (i_2 + 1));
		int64_t bit_2 = (int64_t)((uint64_t)(1) << (((i_2 - 1))));
		if ((!(prune_) || ((vertical_ & bit_2) != 0))) {
			roundcontact_edge(X, i_2, (i_2 + n_), B_, margin_, r_, ((base_ + (int64_t)((uint64_t)(2) * (uint64_t)(n_))) + i_2), sign_, prune_);
		}
		if ((!(prune_) || ((bottom_ & bit_2) != 0))) {
			roundcontact_edge(X, i_2, j_1, B_, margin_, r_, ((base_ + (int64_t)((uint64_t)(3) * (uint64_t)(n_))) + i_2), sign_, prune_);
		}
		if ((((!((A_->crown) != NULL) || (imod(i_2, (((6) + 1))) != 0))) && ((!(prune_) || ((top_ & bit_2) != 0))))) {
			roundcontact_edge(X, (i_2 + n_), (j_1 + n_), B_, margin_, r_, ((base_ + (int64_t)((uint64_t)(4) * (uint64_t)(n_))) + i_2), sign_, prune_);
		}
	}
	if ((A_->crown) != NULL) {
		roundcontact_crown(X, A_, B_, ax_, ay_, az_, margin_, (base_ + (int64_t)((uint64_t)(5) * (uint64_t)(n_))), sign_);
	}
}

// core/roundcontact.lua:234 roundcontact.localXYZ
static struct R_roundcontact_localXYZ roundcontact_localXYZ(Ctx *restrict X, Body *b_, double x_, double y_, double z_) {
	{
		return (struct R_roundcontact_localXYZ){ (((b_->r11 * x_) + (b_->r21 * y_)) + (b_->r31 * z_)), (((b_->r12 * x_) + (b_->r22 * y_)) + (b_->r32 * z_)), (((b_->r13 * x_) + (b_->r23 * y_)) + (b_->r33 * z_)) };
	}
}

// core/roundcontact.lua:241 roundcontact.wrongExit
static int roundcontact_wrongExit(Ctx *restrict X, Body *A_, Body *B_) {
	double cutoff_ = (X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)] + (0.00015));
	for (int64_t i_ = 1, e1 = X->roundcontact_count; i_ <= e1; i_++) {
		double g_ = X->roundcontact_G[IDX(i_, CAP_cand)];
		if ((g_ <= cutoff_)) {
			double x_ = X->roundcontact_PX[IDX(i_, CAP_cand)];
			double y_ = X->roundcontact_PY[IDX(i_, CAP_cand)];
			double z_ = X->roundcontact_PZ[IDX(i_, CAP_cand)];
			if (((({ struct R_roundcontact_localXYZ t2 = roundcontact_localXYZ(X, A_, (x_ - A_->x), (y_ - A_->y), (z_ - A_->z)); piece_distance_339(X, A_, t2.v1, t2.v2, t2.v3); }).v1 < -((0.00015))) || (({ struct R_roundcontact_localXYZ t4 = roundcontact_localXYZ(X, B_, ((x_ - (g_ * X->roundcontact_NX[IDX(i_, CAP_cand)])) - B_->x), ((y_ - (g_ * X->roundcontact_NY[IDX(i_, CAP_cand)])) - B_->y), ((z_ - (g_ * X->roundcontact_NZ[IDX(i_, CAP_cand)])) - B_->z)); piece_distance_339(X, B_, t4.v1, t4.v2, t4.v3); }).v1 < -((0.00015))))) {
				{
					return 1;
				}
			}
		}
	}
	{
		return 0;
	}
}

// core/roundcontact.lua:256 roundcontact.axis
static struct R_roundcontact_axis roundcontact_axis(Ctx *restrict X, Body *b_, int64_t i_) {
	if ((i_ == 1)) {
		{
			return (struct R_roundcontact_axis){ b_->r11, b_->r21, b_->r31 };
		}
	}
	if ((i_ == 2)) {
		{
			return (struct R_roundcontact_axis){ b_->r12, b_->r22, b_->r32 };
		}
	}
	{
		return (struct R_roundcontact_axis){ b_->r13, b_->r23, b_->r33 };
	}
}

// core/roundcontact.lua:265 roundcontact.separation
static struct R_roundcontact_separation roundcontact_separation(Ctx *restrict X, Body *A_, Body *B_) {
	double dx_ = (A_->x - B_->x);
	double dy_ = (A_->y - B_->y);
	double dz_ = (A_->z - B_->z);
	double best_ = HUGE_VAL;
	double nx_ = NIL;
	double ny_ = NIL;
	double nz_ = NIL;
	for (int64_t i_ = 0, e1 = 14; i_ <= e1; i_++) {
		double x_ = NIL;
		double y_ = NIL;
		double z_ = NIL;
		if ((i_ < 6)) {
			{
				struct R_roundcontact_axis t2 = roundcontact_axis(X, ({ Body *t4 = ((i_ < 3) ? A_ : NULL); (t4) != NULL ? t4 : B_; }), (imod(i_, 3) + 1));
				x_ = t2.v1;
				y_ = t2.v2;
				z_ = t2.v3;
			}
		} else {
			struct R_roundcontact_axis t5 = roundcontact_axis(X, A_, (idiv(((i_ - 6)), 3) + 1));
			double u_ = t5.v1;
			double v_ = t5.v2;
			double w_ = t5.v3;
			struct R_roundcontact_axis t7 = roundcontact_axis(X, B_, (imod(i_, 3) + 1));
			double a_ = t7.v1;
			double b_ = t7.v2;
			double c_ = t7.v3;
			{
				double t9 = ((v_ * c_) - (w_ * b_));
				double t10 = ((w_ * a_) - (u_ * c_));
				double t11 = ((u_ * b_) - (v_ * a_));
				x_ = t9;
				y_ = t10;
				z_ = t11;
			}
			double l_ = sqrt((((x_ * x_) + (y_ * y_)) + (z_ * z_)));
			if ((l_ < 1e-9)) {
				goto parallel_1;
			}
			{
				double t12 = (x_ / l_);
				double t13 = (y_ / l_);
				double t14 = (z_ / l_);
				x_ = t12;
				y_ = t13;
				z_ = t14;
			}
		}
		double d_ = (((x_ * dx_) + (y_ * dy_)) + (z_ * dz_));
		double depth_ = ((({ struct R_roundcontact_localXYZ t15 = roundcontact_localXYZ(X, A_, x_, y_, z_); piece_extent(X, A_, t15.v1, t15.v2, t15.v3); }) + ({ struct R_roundcontact_localXYZ t17 = roundcontact_localXYZ(X, B_, x_, y_, z_); piece_extent(X, B_, t17.v1, t17.v2, t17.v3); })) - fabs(d_));
		if ((depth_ <= 0.0)) {
			{
				return (struct R_roundcontact_separation){ 0.0, NIL, NIL, NIL };
			}
		}
		if ((depth_ < best_)) {
			if ((d_ < 0.0)) {
				{
					double t19 = -(x_);
					double t20 = -(y_);
					double t21 = -(z_);
					x_ = t19;
					y_ = t20;
					z_ = t21;
				}
			}
			{
				double t22 = depth_;
				double t23 = x_;
				double t24 = y_;
				double t25 = z_;
				best_ = t22;
				nx_ = t23;
				ny_ = t24;
				nz_ = t25;
			}
		}
		parallel_1: ;
	}
	{
		return (struct R_roundcontact_separation){ best_, nx_, ny_, nz_ };
	}
}

// core/roundcontact.lua:298 roundcontact.recover
static struct R_roundcontact_recover roundcontact_recover(Ctx *restrict X, Body *A_, Body *B_) {
	int flip_ = (A_->index > B_->index);
	if ((A_->index == B_->index)) {
		flip_ = ((A_->x > B_->x) || ((same(A_->x, B_->x) && (((A_->y > B_->y) || ((same(A_->y, B_->y) && (A_->z > B_->z))))))));
	}
	if (flip_) {
		{
			Body *t1 = B_;
			Body *t2 = A_;
			A_ = t1;
			B_ = t2;
		}
	}
	struct R_roundcontact_separation t3 = roundcontact_separation(X, A_, B_);
	double shift_ = t3.v1;
	double nx_ = t3.v2;
	double ny_ = t3.v3;
	double nz_ = t3.v4;
	if ((shift_ <= dmax(({ double t5 = A_->sideRadius; !isnil(t5) ? t5 : 0.0; }), ({ double t6 = B_->sideRadius; !isnil(t6) ? t6 : 0.0; })))) {
		{
			return (struct R_roundcontact_recover){ 1, 0 };
		}
	}
	X->roundcontact_count = 0;
	roundcontact_sample(X, A_, B_, shift_, 0, 1, NIL, nx_, ny_, nz_, shift_);
	int64_t forward_ = X->roundcontact_count;
	roundcontact_sample(X, B_, A_, shift_, 512, -(1), NIL, nx_, ny_, nz_, -(shift_));
	if ((X->roundcontact_count == 0)) {
		{
			return (struct R_roundcontact_recover){ 0, 0 };
		}
	}
	double qx_ = (shift_ * nx_);
	double qy_ = (shift_ * ny_);
	double qz_ = (shift_ * nz_);
	double cutoff_ = (X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)] + (0.00015));
	for (int64_t i_ = 1, e9 = X->roundcontact_count; i_ <= e9; i_++) {
		double g_ = X->roundcontact_G[IDX(i_, CAP_cand)];
		if ((g_ <= cutoff_)) {
			if ((i_ <= forward_)) {
				{
					double t10 = (X->roundcontact_PX[IDX(i_, CAP_cand)] - qx_);
					double t11 = (X->roundcontact_PY[IDX(i_, CAP_cand)] - qy_);
					double t12 = (X->roundcontact_PZ[IDX(i_, CAP_cand)] - qz_);
					X->roundcontact_PX[IDX(i_, CAP_cand)] = t10;
					X->roundcontact_PY[IDX(i_, CAP_cand)] = t11;
					X->roundcontact_PZ[IDX(i_, CAP_cand)] = t12;
				}
			}
			double x_ = (qx_ - (g_ * X->roundcontact_NX[IDX(i_, CAP_cand)]));
			double y_ = (qy_ - (g_ * X->roundcontact_NY[IDX(i_, CAP_cand)]));
			double z_ = (qz_ - (g_ * X->roundcontact_NZ[IDX(i_, CAP_cand)]));
			double depth_ = sqrt((((x_ * x_) + (y_ * y_)) + (z_ * z_)));
			if (!((((depth_ > 1e-12) && (depth_ < HUGE_VAL))))) {
				{
					return (struct R_roundcontact_recover){ 0, 0 };
				}
			}
			{
				double t13 = (x_ / depth_);
				double t14 = (y_ / depth_);
				double t15 = (z_ / depth_);
				double t16 = -(depth_);
				X->roundcontact_NX[IDX(i_, CAP_cand)] = t13;
				X->roundcontact_NY[IDX(i_, CAP_cand)] = t14;
				X->roundcontact_NZ[IDX(i_, CAP_cand)] = t15;
				X->roundcontact_G[IDX(i_, CAP_cand)] = t16;
			}
			if ((X->roundcontact_G[IDX(i_, CAP_cand)] < X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)])) {
				X->roundcontact_deepest = i_;
			}
		} else {
			X->roundcontact_G[IDX(i_, CAP_cand)] = HUGE_VAL;
		}
	}
	{
		return (struct R_roundcontact_recover){ 1, flip_ };
	}
}

// core/roundcontact.lua:340 roundcontact.midpoint
static struct R_roundcontact_midpoint roundcontact_midpoint(Ctx *restrict X, int64_t i_) {
	double h_ = (0.5 * X->roundcontact_G[IDX(i_, CAP_cand)]);
	{
		return (struct R_roundcontact_midpoint){ (X->roundcontact_PX[IDX(i_, CAP_cand)] - (h_ * X->roundcontact_NX[IDX(i_, CAP_cand)])), (X->roundcontact_PY[IDX(i_, CAP_cand)] - (h_ * X->roundcontact_NY[IDX(i_, CAP_cand)])), (X->roundcontact_PZ[IDX(i_, CAP_cand)] - (h_ * X->roundcontact_NZ[IDX(i_, CAP_cand)])) };
	}
}

// core/roundcontact.lua:345 roundcontact.pair
static void roundcontact_pair(Ctx *restrict X, Body *A_, Body *B_, double margin_, double overlap_, double nx_, double ny_, double nz_) {
	X->roundcontact_count = 0;
	roundcontact_sample(X, A_, B_, margin_, 0, 1, overlap_, nx_, ny_, nz_, NIL);
	roundcontact_sample(X, B_, A_, margin_, 512, -(1), overlap_, nx_, ny_, nz_, NIL);
	if ((X->roundcontact_count == 0)) {
		return;
	}
	int flip_ = 0;
	if (((((&X->body_tune)->recoverContact > 0.0) && (X->roundcontact_G[IDX(X->roundcontact_deepest, CAP_cand)] < -(dmax(({ double t3 = A_->endRadius; !isnil(t3) ? t3 : 0.0; }), ({ double t4 = B_->endRadius; !isnil(t4) ? t4 : 0.0; }))))) && roundcontact_wrongExit(X, A_, B_))) {
		int usable_ = 0;
		{
			struct R_roundcontact_recover t6 = roundcontact_recover(X, A_, B_);
			usable_ = t6.v1;
			flip_ = t6.v2;
		}
		if (!(usable_)) {
			X->roundcontact_count = 0;
			roundcontact_sample(X, A_, B_, margin_, 0, 1, overlap_, nx_, ny_, nz_, NIL);
			roundcontact_sample(X, B_, A_, margin_, 512, -(1), overlap_, nx_, ny_, nz_, NIL);
			if ((X->roundcontact_count == 0)) {
				return;
			}
		}
	}
	int64_t j_ = X->roundcontact_deepest;
	double cutoff_ = (X->roundcontact_G[IDX(j_, CAP_cand)] + (0.00015));
	if ((((!isnil((!isnil(((X->roundcontact_count > 1) ? A_->sideRadius : NIL)) ? B_->sideRadius : NIL)) && !((A_->crown) != NULL)) && !((B_->crown) != NULL)) && (X->roundcontact_G[IDX(j_, CAP_cand)] >= -(dmin(A_->endRadius, B_->endRadius))))) {
		double dx_ = (A_->x - B_->x);
		double dy_ = (A_->y - B_->y);
		double dz_ = (A_->z - B_->z);
		for (int64_t i_ = 1, e10 = X->roundcontact_count; i_ <= e10; i_++) {
			if (((i_ != j_) && (X->roundcontact_G[IDX(i_, CAP_cand)] <= cutoff_))) {
				double x_ = X->roundcontact_NX[IDX(i_, CAP_cand)];
				double y_ = X->roundcontact_NY[IDX(i_, CAP_cand)];
				double z_ = X->roundcontact_NZ[IDX(i_, CAP_cand)];
				double plane_ = (((((dx_ * x_) + (dy_ * y_)) + (dz_ * z_)) - ({ struct R_roundcontact_localXYZ t11 = roundcontact_localXYZ(X, A_, x_, y_, z_); piece_extent(X, A_, t11.v1, t11.v2, t11.v3); })) - ({ struct R_roundcontact_localXYZ t13 = roundcontact_localXYZ(X, B_, x_, y_, z_); piece_extent(X, B_, t13.v1, t13.v2, t13.v3); }));
				if (((X->roundcontact_G[IDX(i_, CAP_cand)] - plane_) > (0.00015))) {
					X->roundcontact_G[IDX(i_, CAP_cand)] = HUGE_VAL;
				}
			}
		}
	}
	for (int64_t pass_ = 1, e15 = 4; pass_ <= e15; pass_++) {
		int64_t k_ = (X->collide_n + 1);
		X->collide_n = k_;
		{
			Body *t16 = A_;
			Body *t17 = B_;
			int64_t t18 = X->roundcontact_F[IDX(j_, CAP_cand)];
			X->collide_A[IDX(k_, CAP_contacts)] = t16;
			X->collide_B[IDX(k_, CAP_contacts)] = t17;
			X->collide_slot[IDX(k_, CAP_contacts)] = 0;
			X->collide_feat[IDX(k_, CAP_contacts)] = t18;
		}
		{
			double t19 = X->roundcontact_PX[IDX(j_, CAP_cand)];
			double t20 = X->roundcontact_PY[IDX(j_, CAP_cand)];
			double t21 = X->roundcontact_PZ[IDX(j_, CAP_cand)];
			X->collide_px[IDX(k_, CAP_contacts)] = t19;
			X->collide_py[IDX(k_, CAP_contacts)] = t20;
			X->collide_pz[IDX(k_, CAP_contacts)] = t21;
		}
		{
			double t22 = X->roundcontact_NX[IDX(j_, CAP_cand)];
			double t23 = X->roundcontact_NY[IDX(j_, CAP_cand)];
			double t24 = X->roundcontact_NZ[IDX(j_, CAP_cand)];
			double t25 = X->roundcontact_G[IDX(j_, CAP_cand)];
			X->collide_nx[IDX(k_, CAP_contacts)] = t22;
			X->collide_ny[IDX(k_, CAP_contacts)] = t23;
			X->collide_nz[IDX(k_, CAP_contacts)] = t24;
			X->collide_sep[IDX(k_, CAP_contacts)] = t25;
		}
		if (flip_) {
			X->collide_feat[IDX(k_, CAP_contacts)] = (X->roundcontact_F[IDX(j_, CAP_cand)] ^ 512);
			{
				double t26 = (X->roundcontact_PX[IDX(j_, CAP_cand)] - (X->roundcontact_G[IDX(j_, CAP_cand)] * X->roundcontact_NX[IDX(j_, CAP_cand)]));
				double t27 = (X->roundcontact_PY[IDX(j_, CAP_cand)] - (X->roundcontact_G[IDX(j_, CAP_cand)] * X->roundcontact_NY[IDX(j_, CAP_cand)]));
				double t28 = (X->roundcontact_PZ[IDX(j_, CAP_cand)] - (X->roundcontact_G[IDX(j_, CAP_cand)] * X->roundcontact_NZ[IDX(j_, CAP_cand)]));
				X->collide_px[IDX(k_, CAP_contacts)] = t26;
				X->collide_py[IDX(k_, CAP_contacts)] = t27;
				X->collide_pz[IDX(k_, CAP_contacts)] = t28;
			}
			{
				double t29 = -(X->roundcontact_NX[IDX(j_, CAP_cand)]);
				double t30 = -(X->roundcontact_NY[IDX(j_, CAP_cand)]);
				double t31 = -(X->roundcontact_NZ[IDX(j_, CAP_cand)]);
				X->collide_nx[IDX(k_, CAP_contacts)] = t29;
				X->collide_ny[IDX(k_, CAP_contacts)] = t30;
				X->collide_nz[IDX(k_, CAP_contacts)] = t31;
			}
		}
		if ((pass_ == 4)) {
			return;
		}
		int64_t nextIndex_ = NILI;
		double best_ = (1e-8);
		struct R_roundcontact_midpoint t32 = roundcontact_midpoint(X, j_);
		double ax_ = t32.v1;
		double ay_ = t32.v2;
		double az_ = t32.v3;
		for (int64_t i_1 = 1, e34 = X->roundcontact_count; i_1 <= e34; i_1++) {
			if ((X->roundcontact_G[IDX(i_1, CAP_cand)] <= cutoff_)) {
				struct R_roundcontact_midpoint t35 = roundcontact_midpoint(X, i_1);
				double x_1 = t35.v1;
				double y_1 = t35.v2;
				double z_1 = t35.v3;
				{
					double t37 = (x_1 - ax_);
					double t38 = (y_1 - ay_);
					double t39 = (z_1 - az_);
					x_1 = t37;
					y_1 = t38;
					z_1 = t39;
				}
				double d_ = (((x_1 * x_1) + (y_1 * y_1)) + (z_1 * z_1));
				if (((pass_ == 1) || (d_ < X->roundcontact_spread[IDX(i_1, CAP_cand)]))) {
					X->roundcontact_spread[IDX(i_1, CAP_cand)] = d_;
				}
				if ((X->roundcontact_spread[IDX(i_1, CAP_cand)] > (best_ + 1e-15))) {
					{
						double t40 = X->roundcontact_spread[IDX(i_1, CAP_cand)];
						int64_t t41 = i_1;
						best_ = t40;
						nextIndex_ = t41;
					}
				}
			}
		}
		if (!((nextIndex_) != NILI)) {
			return;
		}
		struct R_roundcontact_midpoint t42 = roundcontact_midpoint(X, nextIndex_);
		double x_2 = t42.v1;
		double y_2 = t42.v2;
		double z_2 = t42.v3;
		for (int64_t i_2 = 1, e44 = X->roundcontact_count; i_2 <= e44; i_2++) {
			double delta_ = (X->roundcontact_G[IDX(i_2, CAP_cand)] - X->roundcontact_G[IDX(nextIndex_, CAP_cand)]);
			if ((((X->roundcontact_G[IDX(i_2, CAP_cand)] <= cutoff_) && (X->roundcontact_spread[IDX(i_2, CAP_cand)] > (1e-8))) && (((delta_ < -(1e-12)) || (((i_2 < nextIndex_) && (delta_ <= 1e-12))))))) {
				struct R_roundcontact_midpoint t45 = roundcontact_midpoint(X, i_2);
				double u_ = t45.v1;
				double v_ = t45.v2;
				double w_ = t45.v3;
				{
					double t47 = (u_ - x_2);
					double t48 = (v_ - y_2);
					double t49 = (w_ - z_2);
					u_ = t47;
					v_ = t48;
					w_ = t49;
				}
				if (((((u_ * u_) + (v_ * v_)) + (w_ * w_)) <= (1e-8))) {
					nextIndex_ = i_2;
				}
			}
		}
		j_ = nextIndex_;
	}
}

// core/collide.lua:54 collide.add
static void collide_add(Ctx *restrict X, Body *a_, Body *b_, double px_, double py_, double pz_, double nx_, double ny_, double nz_, double sep_, int64_t slot_) {
	int64_t i_ = (X->collide_n + 1);
	X->collide_n = i_;
	{
		Body *t1 = a_;
		Body *t2 = b_;
		int64_t t3 = slot_;
		X->collide_A[IDX(i_, CAP_contacts)] = t1;
		X->collide_B[IDX(i_, CAP_contacts)] = t2;
		X->collide_slot[IDX(i_, CAP_contacts)] = t3;
	}
	X->collide_feat[IDX(i_, CAP_contacts)] = (int64_t)(X->collide_FEAT);
	{
		double t4 = px_;
		double t5 = py_;
		double t6 = pz_;
		X->collide_px[IDX(i_, CAP_contacts)] = t4;
		X->collide_py[IDX(i_, CAP_contacts)] = t5;
		X->collide_pz[IDX(i_, CAP_contacts)] = t6;
	}
	{
		double t7 = nx_;
		double t8 = ny_;
		double t9 = nz_;
		X->collide_nx[IDX(i_, CAP_contacts)] = t7;
		X->collide_ny[IDX(i_, CAP_contacts)] = t8;
		X->collide_nz[IDX(i_, CAP_contacts)] = t9;
	}
	X->collide_sep[IDX(i_, CAP_contacts)] = sep_;
}

// core/collide.lua:78 collide.groundBox
static double collide_groundBox(Ctx *restrict X, Body *b_, double margin_) {
	if (!isnil(b_->sideRadius)) {
		roundcontact_ground(X, b_, margin_, X->collide_SX, X->collide_SY, X->collide_SZ);
		return NIL;
	}
	if ((b_->bevel > 0.0)) {
		collide_groundPrism(X, b_, margin_);
		return NIL;
	}
	double hx_ = b_->hx;
	double hy_ = b_->hy;
	double hz_ = b_->hz;
	double r31_ = b_->r31;
	double r32_ = b_->r32;
	double r33_ = b_->r33;
	double z0_ = b_->z;
	double x0_ = b_->x;
	double y0_ = b_->y;
	double az_ = (r31_ * hx_);
	double bz_ = (r32_ * hy_);
	double cz_ = (r33_ * hz_);
	double aaz_ = az_;
	double abz_ = bz_;
	double acz_ = cz_;
	if ((aaz_ < 0.0)) {
		aaz_ = -(aaz_);
	}
	if ((abz_ < 0.0)) {
		abz_ = -(abz_);
	}
	if ((acz_ < 0.0)) {
		acz_ = -(acz_);
	}
	if (((z0_ - (((aaz_ + abz_) + acz_))) >= margin_)) {
		return NIL;
	}
	double ax_ = (b_->r11 * hx_);
	double ay_ = (b_->r21 * hx_);
	double bx_ = (b_->r12 * hy_);
	double by_ = (b_->r22 * hy_);
	double cx_ = (b_->r13 * hz_);
	double cy_ = (b_->r23 * hz_);
	int64_t i_ = X->collide_n;
	for (int64_t k_ = 1, e3 = 8; k_ <= e3; k_++) {
		double sx_ = X->collide_SX[IDX(k_, CAP_small)];
		double sy_ = X->collide_SY[IDX(k_, CAP_small)];
		double sz_ = X->collide_SZ[IDX(k_, CAP_small)];
		double pz_ = (((z0_ + (sx_ * az_)) + (sy_ * bz_)) + (sz_ * cz_));
		if ((pz_ < margin_)) {
			i_ = (i_ + 1);
			{
				Body *t4 = b_;
				int64_t t5 = k_;
				X->collide_A[IDX(i_, CAP_contacts)] = t4;
				X->collide_B[IDX(i_, CAP_contacts)] = NULL;
				X->collide_slot[IDX(i_, CAP_contacts)] = t5;
			}
			{
				double t6 = (((x0_ + (sx_ * ax_)) + (sy_ * bx_)) + (sz_ * cx_));
				double t7 = (((y0_ + (sx_ * ay_)) + (sy_ * by_)) + (sz_ * cy_));
				double t8 = pz_;
				X->collide_px[IDX(i_, CAP_contacts)] = t6;
				X->collide_py[IDX(i_, CAP_contacts)] = t7;
				X->collide_pz[IDX(i_, CAP_contacts)] = t8;
			}
			{
				X->collide_nx[IDX(i_, CAP_contacts)] = 0.0;
				X->collide_ny[IDX(i_, CAP_contacts)] = 0.0;
				X->collide_nz[IDX(i_, CAP_contacts)] = 1.0;
			}
			X->collide_sep[IDX(i_, CAP_contacts)] = pz_;
		}
	}
	X->collide_n = i_;
	return NIL;
}

// core/collide.lua:113 collide.groundCapsule
static double collide_groundCapsule(Ctx *restrict X, Body *b_, double margin_, int track_) {
	if (((({ double t1 = b_->rim; !isnil(t1) ? t1 : 0.0; })) > 0.0)) {
		collide_groundRim(X, b_, margin_, track_);
		return NIL;
	}
	double hl_ = b_->hl;
	double r_ = b_->r;
	double ax_ = (b_->r13 * hl_);
	double ay_ = (b_->r23 * hl_);
	double az_ = (b_->r33 * hl_);
	double z1_ = ((b_->z - az_) - r_);
	double z2_ = ((b_->z + az_) - r_);
	if ((z1_ < margin_)) {
		collide_add(X, b_, NULL, (b_->x - ax_), (b_->y - ay_), z1_, 0.0, 0.0, 1.0, z1_, 1);
	}
	if ((z2_ < margin_)) {
		collide_add(X, b_, NULL, (b_->x + ax_), (b_->y + ay_), z2_, 0.0, 0.0, 1.0, z2_, 2);
	}
	return NIL;
}

// core/collide.lua:126 collide.pointBox
static struct R_collide_pointBox collide_pointBox(Ctx *restrict X, Body *B_, double px_, double py_, double pz_) {
	if (!isnil(B_->sideRadius)) {
		double x_ = (px_ - B_->x);
		double y_ = (py_ - B_->y);
		double z_ = (pz_ - B_->z);
		struct R_piece_distance_339 t1 = piece_distance_339(X, B_, (((B_->r11 * x_) + (B_->r21 * y_)) + (B_->r31 * z_)), (((B_->r12 * x_) + (B_->r22 * y_)) + (B_->r32 * z_)), (((B_->r13 * x_) + (B_->r23 * y_)) + (B_->r33 * z_)));
		double d_ = t1.v1;
		double u_ = t1.v2;
		double v_ = t1.v3;
		double w_ = t1.v4;
		double nx_ = (((B_->r11 * u_) + (B_->r12 * v_)) + (B_->r13 * w_));
		double ny_ = (((B_->r21 * u_) + (B_->r22 * v_)) + (B_->r23 * w_));
		double nz_ = (((B_->r31 * u_) + (B_->r32 * v_)) + (B_->r33 * w_));
		{
			return (struct R_collide_pointBox){ d_, nx_, ny_, nz_, (px_ - (d_ * nx_)), (py_ - (d_ * ny_)), (pz_ - (d_ * nz_)) };
		}
	}
	double dx_ = (px_ - B_->x);
	double dy_ = (py_ - B_->y);
	double dz_ = (pz_ - B_->z);
	double r11_ = B_->r11;
	double r12_ = B_->r12;
	double r13_ = B_->r13;
	double r21_ = B_->r21;
	double r22_ = B_->r22;
	double r23_ = B_->r23;
	double r31_ = B_->r31;
	double r32_ = B_->r32;
	double r33_ = B_->r33;
	double lx_ = (((r11_ * dx_) + (r21_ * dy_)) + (r31_ * dz_));
	double ly_ = (((r12_ * dx_) + (r22_ * dy_)) + (r32_ * dz_));
	double lz_ = (((r13_ * dx_) + (r23_ * dy_)) + (r33_ * dz_));
	double hx_ = B_->hx;
	double hy_ = B_->hy;
	double hz_ = B_->hz;
	double qx_ = ({ double t3 = ((lx_ > hx_) ? hx_ : NIL); !isnil(t3) ? t3 : (((lx_ < -(hx_)) ? -(hx_) : lx_)); });
	double qy_ = ({ double t4 = ((ly_ > hy_) ? hy_ : NIL); !isnil(t4) ? t4 : (((ly_ < -(hy_)) ? -(hy_) : ly_)); });
	double qz_ = ({ double t5 = ((lz_ > hz_) ? hz_ : NIL); !isnil(t5) ? t5 : (((lz_ < -(hz_)) ? -(hz_) : lz_)); });
	double ex_ = (lx_ - qx_);
	double ey_ = (ly_ - qy_);
	double ez_ = (lz_ - qz_);
	double d2_ = (((ex_ * ex_) + (ey_ * ey_)) + (ez_ * ez_));
	double nx_1 = NIL;
	double ny_1 = NIL;
	double nz_1 = NIL;
	double dist_ = NIL;
	if ((d2_ > 1e-14)) {
		dist_ = sqrt(d2_);
		{
			double t6 = (ex_ / dist_);
			double t7 = (ey_ / dist_);
			double t8 = (ez_ / dist_);
			nx_1 = t6;
			ny_1 = t7;
			nz_1 = t8;
		}
	} else {
		double px__ = (hx_ - fabs(lx_));
		double py__ = (hy_ - fabs(ly_));
		double pz__ = (hz_ - fabs(lz_));
		if (((px__ <= py__) && (px__ <= pz__))) {
			{
				int64_t t9 = (((lx_ >= 0.0)) ? 1 : -(1));
				double t10 = -(px__);
				nx_1 = (double)(t9);
				ny_1 = 0.0;
				nz_1 = 0.0;
				dist_ = t10;
			}
			qx_ = (nx_1 * hx_);
		} else if ((py__ <= pz__)) {
			{
				int64_t t11 = (((ly_ >= 0.0)) ? 1 : -(1));
				double t12 = -(py__);
				nx_1 = 0.0;
				ny_1 = (double)(t11);
				nz_1 = 0.0;
				dist_ = t12;
			}
			qy_ = (ny_1 * hy_);
		} else {
			{
				int64_t t13 = (((lz_ >= 0.0)) ? 1 : -(1));
				double t14 = -(pz__);
				nx_1 = 0.0;
				ny_1 = 0.0;
				nz_1 = (double)(t13);
				dist_ = t14;
			}
			qz_ = (nz_1 * hz_);
		}
	}
	{
		return (struct R_collide_pointBox){ dist_, (((r11_ * nx_1) + (r12_ * ny_1)) + (r13_ * nz_1)), (((r21_ * nx_1) + (r22_ * ny_1)) + (r23_ * nz_1)), (((r31_ * nx_1) + (r32_ * ny_1)) + (r33_ * nz_1)), (((B_->x + (r11_ * qx_)) + (r12_ * qy_)) + (r13_ * qz_)), (((B_->y + (r21_ * qx_)) + (r22_ * qy_)) + (r23_ * qz_)), (((B_->z + (r31_ * qx_)) + (r32_ * qy_)) + (r33_ * qz_)) };
	}
}

// core/collide.lua:190 collide.referenceAxis
static double collide_referenceAxis(Ctx *restrict X, Body *A_, Body *B_) {
	double dx_ = (A_->x - B_->x);
	double dy_ = (A_->y - B_->y);
	double dz_ = (A_->z - B_->z);
	double a11_ = A_->r11;
	double a12_ = A_->r12;
	double a13_ = A_->r13;
	double a21_ = A_->r21;
	double a22_ = A_->r22;
	double a23_ = A_->r23;
	double a31_ = A_->r31;
	double a32_ = A_->r32;
	double a33_ = A_->r33;
	double b11_ = B_->r11;
	double b12_ = B_->r12;
	double b13_ = B_->r13;
	double b21_ = B_->r21;
	double b22_ = B_->r22;
	double b23_ = B_->r23;
	double b31_ = B_->r31;
	double b32_ = B_->r32;
	double b33_ = B_->r33;
	double ahx_ = A_->hx;
	double ahy_ = A_->hy;
	double ahz_ = A_->hz;
	double bhx_ = B_->hx;
	double bhy_ = B_->hy;
	double bhz_ = B_->hz;
	double best_ = HUGE_VAL;
	for (int64_t k_ = 1, e1 = 6; k_ <= e1; k_++) {
		double lx_ = NIL;
		double ly_ = NIL;
		double lz_ = NIL;
		if ((k_ == 1)) {
			{
				double t2 = a11_;
				double t3 = a21_;
				double t4 = a31_;
				lx_ = t2;
				ly_ = t3;
				lz_ = t4;
			}
		} else if ((k_ == 2)) {
			{
				double t5 = a12_;
				double t6 = a22_;
				double t7 = a32_;
				lx_ = t5;
				ly_ = t6;
				lz_ = t7;
			}
		} else if ((k_ == 3)) {
			{
				double t8 = a13_;
				double t9 = a23_;
				double t10 = a33_;
				lx_ = t8;
				ly_ = t9;
				lz_ = t10;
			}
		} else if ((k_ == 4)) {
			{
				double t11 = b11_;
				double t12 = b21_;
				double t13 = b31_;
				lx_ = t11;
				ly_ = t12;
				lz_ = t13;
			}
		} else if ((k_ == 5)) {
			{
				double t14 = b12_;
				double t15 = b22_;
				double t16 = b32_;
				lx_ = t14;
				ly_ = t15;
				lz_ = t16;
			}
		} else {
			{
				double t17 = b13_;
				double t18 = b23_;
				double t19 = b33_;
				lx_ = t17;
				ly_ = t18;
				lz_ = t19;
			}
		}
		double d_ = (((dx_ * lx_) + (dy_ * ly_)) + (dz_ * lz_));
		double e1_ = (((a11_ * lx_) + (a21_ * ly_)) + (a31_ * lz_));
		double e2_ = (((a12_ * lx_) + (a22_ * ly_)) + (a32_ * lz_));
		double e3_ = (((a13_ * lx_) + (a23_ * ly_)) + (a33_ * lz_));
		if ((e1_ < 0.0)) {
			e1_ = -(e1_);
		}
		if ((e2_ < 0.0)) {
			e2_ = -(e2_);
		}
		if ((e3_ < 0.0)) {
			e3_ = -(e3_);
		}
		double f1_ = (((b11_ * lx_) + (b21_ * ly_)) + (b31_ * lz_));
		double f2_ = (((b12_ * lx_) + (b22_ * ly_)) + (b32_ * lz_));
		double f3_ = (((b13_ * lx_) + (b23_ * ly_)) + (b33_ * lz_));
		if ((f1_ < 0.0)) {
			f1_ = -(f1_);
		}
		if ((f2_ < 0.0)) {
			f2_ = -(f2_);
		}
		if ((f3_ < 0.0)) {
			f3_ = -(f3_);
		}
		double ad_ = d_;
		if ((ad_ < 0.0)) {
			ad_ = -(ad_);
		}
		double o_ = ((((((ahx_ * e1_) + (ahy_ * e2_)) + (ahz_ * e3_))) + ((((bhx_ * f1_) + (bhy_ * f2_)) + (bhz_ * f3_)))) - ad_);
		if ((o_ < best_)) {
			best_ = o_;
			if ((d_ < 0.0)) {
				{
					double t20 = -(lx_);
					double t21 = -(ly_);
					double t22 = -(lz_);
					lx_ = t20;
					ly_ = t21;
					lz_ = t22;
				}
			}
			{
				double t23 = lx_;
				double t24 = ly_;
				double t25 = lz_;
				int64_t t26 = k_;
				X->collide_refX = t23;
				X->collide_refY = t24;
				X->collide_refZ = t25;
				X->collide_refK = t26;
			}
		}
	}
	{
		return best_;
	}
}

// core/collide.lua:233 collide.cornersInto
static void collide_cornersInto(Ctx *restrict X, Body *A_, Body *B_, double margin_, double sx__, double sy__, double sz__) {
	double hx_ = A_->hx;
	double hy_ = A_->hy;
	double hz_ = A_->hz;
	double ax_ = (A_->r11 * hx_);
	double ay_ = (A_->r21 * hx_);
	double az_ = (A_->r31 * hx_);
	double bx_ = (A_->r12 * hy_);
	double by_ = (A_->r22 * hy_);
	double bz_ = (A_->r32 * hy_);
	double cx_ = (A_->r13 * hz_);
	double cy_ = (A_->r23 * hz_);
	double cz_ = (A_->r33 * hz_);
	double Ax_ = A_->x;
	double Ay_ = A_->y;
	double Az_ = A_->z;
	double Bx_ = B_->x;
	double By_ = B_->y;
	double Bz_ = B_->z;
	double reach_ = (B_->radius + margin_);
	double reach2_ = (reach_ * reach_);
	double r11_ = NIL;
	double r12_ = NIL;
	double r13_ = NIL;
	double r21_ = NIL;
	double r22_ = NIL;
	double r23_ = NIL;
	double r31_ = NIL;
	double r32_ = NIL;
	double r33_ = NIL;
	double Bhx_ = NIL;
	double Bhy_ = NIL;
	double Bhz_ = NIL;
	double plane_ = NIL;
	int64_t i_ = X->collide_n;
	for (int64_t k_ = 1, e1 = 8; k_ <= e1; k_++) {
		double sx_ = X->collide_SX[IDX(k_, CAP_small)];
		double sy_ = X->collide_SY[IDX(k_, CAP_small)];
		double sz_ = X->collide_SZ[IDX(k_, CAP_small)];
		double px_ = (((Ax_ + (sx_ * ax_)) + (sy_ * bx_)) + (sz_ * cx_));
		double py_ = (((Ay_ + (sx_ * ay_)) + (sy_ * by_)) + (sz_ * cy_));
		double pz_ = (((Az_ + (sx_ * az_)) + (sy_ * bz_)) + (sz_ * cz_));
		double ddx_ = (px_ - Bx_);
		double ddy_ = (py_ - By_);
		double ddz_ = (pz_ - Bz_);
		if (((((ddx_ * ddx_) + (ddy_ * ddy_)) + (ddz_ * ddz_)) < reach2_)) {
			if (!(!isnil(r11_))) {
				{
					double t2 = B_->r11;
					double t3 = B_->r12;
					double t4 = B_->r13;
					double t5 = B_->r21;
					double t6 = B_->r22;
					double t7 = B_->r23;
					double t8 = B_->r31;
					double t9 = B_->r32;
					double t10 = B_->r33;
					r11_ = t2;
					r12_ = t3;
					r13_ = t4;
					r21_ = t5;
					r22_ = t6;
					r23_ = t7;
					r31_ = t8;
					r32_ = t9;
					r33_ = t10;
				}
				{
					double t11 = B_->hx;
					double t12 = B_->hy;
					double t13 = B_->hz;
					Bhx_ = t11;
					Bhy_ = t12;
					Bhz_ = t13;
				}
			}
			double lx_ = (((r11_ * ddx_) + (r21_ * ddy_)) + (r31_ * ddz_));
			double ly_ = (((r12_ * ddx_) + (r22_ * ddy_)) + (r32_ * ddz_));
			double lz_ = (((r13_ * ddx_) + (r23_ * ddy_)) + (r33_ * ddz_));
			double qx_ = ({ double t14 = ((lx_ > Bhx_) ? Bhx_ : NIL); !isnil(t14) ? t14 : (((lx_ < -(Bhx_)) ? -(Bhx_) : lx_)); });
			double qy_ = ({ double t15 = ((ly_ > Bhy_) ? Bhy_ : NIL); !isnil(t15) ? t15 : (((ly_ < -(Bhy_)) ? -(Bhy_) : ly_)); });
			double qz_ = ({ double t16 = ((lz_ > Bhz_) ? Bhz_ : NIL); !isnil(t16) ? t16 : (((lz_ < -(Bhz_)) ? -(Bhz_) : lz_)); });
			double ex_ = (lx_ - qx_);
			double ey_ = (ly_ - qy_);
			double ez_ = (lz_ - qz_);
			double d2_ = (((ex_ * ex_) + (ey_ * ey_)) + (ez_ * ez_));
			double lnx_ = NIL;
			double lny_ = NIL;
			double lnz_ = NIL;
			double d_ = NIL;
			if ((d2_ > 1e-14)) {
				d_ = sqrt(d2_);
				{
					double t17 = (ex_ / d_);
					double t18 = (ey_ / d_);
					double t19 = (ez_ / d_);
					lnx_ = t17;
					lny_ = t18;
					lnz_ = t19;
				}
			} else {
				double alx_ = lx_;
				double aly_ = ly_;
				double alz_ = lz_;
				if ((alx_ < 0.0)) {
					alx_ = -(alx_);
				}
				if ((aly_ < 0.0)) {
					aly_ = -(aly_);
				}
				if ((alz_ < 0.0)) {
					alz_ = -(alz_);
				}
				double px__ = (Bhx_ - alx_);
				double py__ = (Bhy_ - aly_);
				double pz__ = (Bhz_ - alz_);
				if (((px__ <= py__) && (px__ <= pz__))) {
					{
						int64_t t20 = (((lx_ >= 0.0)) ? 1 : -(1));
						double t21 = -(px__);
						lnx_ = (double)(t20);
						lny_ = 0.0;
						lnz_ = 0.0;
						d_ = t21;
					}
				} else if ((py__ <= pz__)) {
					{
						int64_t t22 = (((ly_ >= 0.0)) ? 1 : -(1));
						double t23 = -(py__);
						lnx_ = 0.0;
						lny_ = (double)(t22);
						lnz_ = 0.0;
						d_ = t23;
					}
				} else {
					{
						int64_t t24 = (((lz_ >= 0.0)) ? 1 : -(1));
						double t25 = -(pz__);
						lnx_ = 0.0;
						lny_ = 0.0;
						lnz_ = (double)(t24);
						d_ = t25;
					}
				}
			}
			if ((d_ < margin_)) {
				double nx_ = (((r11_ * lnx_) + (r12_ * lny_)) + (r13_ * lnz_));
				double ny_ = (((r21_ * lnx_) + (r22_ * lny_)) + (r23_ * lnz_));
				double nz_ = (((r31_ * lnx_) + (r32_ * lny_)) + (r33_ * lnz_));
				if (((d_ <= 0.0) || ((((nx_ * sx__) + (ny_ * sy__)) + (nz_ * sz__)) < X->collide_REF_COS))) {
					if (!(!isnil(plane_))) {
						double e1_ = (((r11_ * sx__) + (r21_ * sy__)) + (r31_ * sz__));
						double e2_ = (((r12_ * sx__) + (r22_ * sy__)) + (r32_ * sz__));
						double e3_ = (((r13_ * sx__) + (r23_ * sy__)) + (r33_ * sz__));
						if ((e1_ < 0.0)) {
							e1_ = -(e1_);
						}
						if ((e2_ < 0.0)) {
							e2_ = -(e2_);
						}
						if ((e3_ < 0.0)) {
							e3_ = -(e3_);
						}
						plane_ = ((((Bx_ * sx__) + (By_ * sy__)) + (Bz_ * sz__)) + ((((Bhx_ * e1_) + (Bhy_ * e2_)) + (Bhz_ * e3_))));
					}
					double dp_ = ((((px_ * sx__) + (py_ * sy__)) + (pz_ * sz__)) - plane_);
					if (((d_ <= 0.0) && (dp_ > 0.0))) {
						dp_ = 0.0;
					}
					if (((d_ > 0.0) && (dp_ < 0.0))) {
						dp_ = 0.0;
					}
					d_ = dp_;
					{
						double t26 = sx__;
						double t27 = sy__;
						double t28 = sz__;
						nx_ = t26;
						ny_ = t27;
						nz_ = t28;
					}
				}
				if ((d_ < margin_)) {
					i_ = (i_ + 1);
					{
						Body *t29 = A_;
						Body *t30 = B_;
						X->collide_A[IDX(i_, CAP_contacts)] = t29;
						X->collide_B[IDX(i_, CAP_contacts)] = t30;
						X->collide_slot[IDX(i_, CAP_contacts)] = 0;
					}
					X->collide_feat[IDX(i_, CAP_contacts)] = (100 + k_);
					{
						double t31 = px_;
						double t32 = py_;
						double t33 = pz_;
						X->collide_px[IDX(i_, CAP_contacts)] = t31;
						X->collide_py[IDX(i_, CAP_contacts)] = t32;
						X->collide_pz[IDX(i_, CAP_contacts)] = t33;
					}
					{
						double t34 = nx_;
						double t35 = ny_;
						double t36 = nz_;
						X->collide_nx[IDX(i_, CAP_contacts)] = t34;
						X->collide_ny[IDX(i_, CAP_contacts)] = t35;
						X->collide_nz[IDX(i_, CAP_contacts)] = t36;
					}
					X->collide_sep[IDX(i_, CAP_contacts)] = d_;
				}
			}
		}
	}
	X->collide_n = i_;
}

// core/collide.lua:358 collide.clipFace
static void collide_clipFace(Ctx *restrict X, Body *I_, Body *R_, int64_t rk_, double nx_, double ny_, double nz_, double margin_) {
	double ux_ = NIL;
	double uy_ = NIL;
	double uz_ = NIL;
	double vx_ = NIL;
	double vy_ = NIL;
	double vz_ = NIL;
	double hu_ = NIL;
	double hv_ = NIL;
	double hw_ = NIL;
	if ((rk_ == 1)) {
		{
			double t1 = R_->r12;
			double t2 = R_->r22;
			double t3 = R_->r32;
			double t4 = R_->r13;
			double t5 = R_->r23;
			double t6 = R_->r33;
			ux_ = t1;
			uy_ = t2;
			uz_ = t3;
			vx_ = t4;
			vy_ = t5;
			vz_ = t6;
		}
		{
			double t7 = R_->hy;
			double t8 = R_->hz;
			double t9 = R_->hx;
			hu_ = t7;
			hv_ = t8;
			hw_ = t9;
		}
	} else if ((rk_ == 2)) {
		{
			double t10 = R_->r11;
			double t11 = R_->r21;
			double t12 = R_->r31;
			double t13 = R_->r13;
			double t14 = R_->r23;
			double t15 = R_->r33;
			ux_ = t10;
			uy_ = t11;
			uz_ = t12;
			vx_ = t13;
			vy_ = t14;
			vz_ = t15;
		}
		{
			double t16 = R_->hx;
			double t17 = R_->hz;
			double t18 = R_->hy;
			hu_ = t16;
			hv_ = t17;
			hw_ = t18;
		}
	} else {
		{
			double t19 = R_->r11;
			double t20 = R_->r21;
			double t21 = R_->r31;
			double t22 = R_->r12;
			double t23 = R_->r22;
			double t24 = R_->r32;
			ux_ = t19;
			uy_ = t20;
			uz_ = t21;
			vx_ = t22;
			vy_ = t23;
			vz_ = t24;
		}
		{
			double t25 = R_->hx;
			double t26 = R_->hy;
			double t27 = R_->hz;
			hu_ = t25;
			hv_ = t26;
			hw_ = t27;
		}
	}
	double i11_ = I_->r11;
	double i12_ = I_->r12;
	double i13_ = I_->r13;
	double i21_ = I_->r21;
	double i22_ = I_->r22;
	double i23_ = I_->r23;
	double i31_ = I_->r31;
	double i32_ = I_->r32;
	double i33_ = I_->r33;
	double d1_ = (((i11_ * nx_) + (i21_ * ny_)) + (i31_ * nz_));
	double d2_ = (((i12_ * nx_) + (i22_ * ny_)) + (i32_ * nz_));
	double d3_ = (((i13_ * nx_) + (i23_ * ny_)) + (i33_ * nz_));
	double a1_ = d1_;
	double a2_ = d2_;
	double a3_ = d3_;
	if ((a1_ < 0.0)) {
		a1_ = -(a1_);
	}
	if ((a2_ < 0.0)) {
		a2_ = -(a2_);
	}
	if ((a3_ < 0.0)) {
		a3_ = -(a3_);
	}
	double fx_ = NIL;
	double fy_ = NIL;
	double fz_ = NIL;
	double ex_ = NIL;
	double ey_ = NIL;
	double ez_ = NIL;
	double gx_ = NIL;
	double gy_ = NIL;
	double gz_ = NIL;
	if (((a1_ >= a2_) && (a1_ >= a3_))) {
		double s_ = (((d1_ > 0.0)) ? -(I_->hx) : I_->hx);
		{
			double t28 = (i11_ * s_);
			double t29 = (i21_ * s_);
			double t30 = (i31_ * s_);
			fx_ = t28;
			fy_ = t29;
			fz_ = t30;
		}
		{
			double t31 = (i12_ * I_->hy);
			double t32 = (i22_ * I_->hy);
			double t33 = (i32_ * I_->hy);
			ex_ = t31;
			ey_ = t32;
			ez_ = t33;
		}
		{
			double t34 = (i13_ * I_->hz);
			double t35 = (i23_ * I_->hz);
			double t36 = (i33_ * I_->hz);
			gx_ = t34;
			gy_ = t35;
			gz_ = t36;
		}
	} else if ((a2_ >= a3_)) {
		double s_1 = (((d2_ > 0.0)) ? -(I_->hy) : I_->hy);
		{
			double t37 = (i12_ * s_1);
			double t38 = (i22_ * s_1);
			double t39 = (i32_ * s_1);
			fx_ = t37;
			fy_ = t38;
			fz_ = t39;
		}
		{
			double t40 = (i11_ * I_->hx);
			double t41 = (i21_ * I_->hx);
			double t42 = (i31_ * I_->hx);
			ex_ = t40;
			ey_ = t41;
			ez_ = t42;
		}
		{
			double t43 = (i13_ * I_->hz);
			double t44 = (i23_ * I_->hz);
			double t45 = (i33_ * I_->hz);
			gx_ = t43;
			gy_ = t44;
			gz_ = t45;
		}
	} else {
		double s_2 = (((d3_ > 0.0)) ? -(I_->hz) : I_->hz);
		{
			double t46 = (i13_ * s_2);
			double t47 = (i23_ * s_2);
			double t48 = (i33_ * s_2);
			fx_ = t46;
			fy_ = t47;
			fz_ = t48;
		}
		{
			double t49 = (i11_ * I_->hx);
			double t50 = (i21_ * I_->hx);
			double t51 = (i31_ * I_->hx);
			ex_ = t49;
			ey_ = t50;
			ez_ = t51;
		}
		{
			double t52 = (i12_ * I_->hy);
			double t53 = (i22_ * I_->hy);
			double t54 = (i32_ * I_->hy);
			gx_ = t52;
			gy_ = t53;
			gz_ = t54;
		}
	}
	double cx_ = ((I_->x + fx_) - R_->x);
	double cy_ = ((I_->y + fy_) - R_->y);
	double cz_ = ((I_->z + fz_) - R_->z);
	double cu_ = (((cx_ * ux_) + (cy_ * uy_)) + (cz_ * uz_));
	double cv_ = (((cx_ * vx_) + (cy_ * vy_)) + (cz_ * vz_));
	double cw_ = ((((cx_ * nx_) + (cy_ * ny_)) + (cz_ * nz_)) - hw_);
	double eu_ = (((ex_ * ux_) + (ey_ * uy_)) + (ez_ * uz_));
	double ev_ = (((ex_ * vx_) + (ey_ * vy_)) + (ez_ * vz_));
	double ew_ = (((ex_ * nx_) + (ey_ * ny_)) + (ez_ * nz_));
	double gu_ = (((gx_ * ux_) + (gy_ * uy_)) + (gz_ * uz_));
	double gv_ = (((gx_ * vx_) + (gy_ * vy_)) + (gz_ * vz_));
	double gw_ = (((gx_ * nx_) + (gy_ * ny_)) + (gz_ * nz_));
	double aew_ = ew_;
	double agw_ = gw_;
	if ((aew_ < 0.0)) {
		aew_ = -(aew_);
	}
	if ((agw_ < 0.0)) {
		agw_ = -(agw_);
	}
	if ((((cw_ - aew_) - agw_) >= margin_)) {
		return;
	}
	double aeu_ = eu_;
	double agu_ = gu_;
	double aev_ = ev_;
	double agv_ = gv_;
	if ((aeu_ < 0.0)) {
		aeu_ = -(aeu_);
	}
	if ((agu_ < 0.0)) {
		agu_ = -(agu_);
	}
	if ((aev_ < 0.0)) {
		aev_ = -(aev_);
	}
	if ((agv_ < 0.0)) {
		agv_ = -(agv_);
	}
	double au_ = cu_;
	double av_ = cv_;
	if ((au_ < 0.0)) {
		au_ = -(au_);
	}
	if ((av_ < 0.0)) {
		av_ = -(av_);
	}
	if (((((au_ + aeu_) + agu_) <= (hu_ + (0.001))) && (((av_ + aev_) + agv_) <= (hv_ + (0.001))))) {
		return;
	}
	int64_t i_ = X->collide_n;
	for (int64_t k_ = 1, e55 = 4; k_ <= e55; k_++) {
		double pu_ = NIL;
		double pv_ = NIL;
		double pw_ = NIL;
		double qu_ = NIL;
		double qv_ = NIL;
		double qw_ = NIL;
		if ((k_ == 1)) {
			{
				double t56 = ((cu_ + eu_) + gu_);
				double t57 = ((cv_ + ev_) + gv_);
				double t58 = ((cw_ + ew_) + gw_);
				pu_ = t56;
				pv_ = t57;
				pw_ = t58;
			}
			{
				double t59 = ((cu_ - eu_) + gu_);
				double t60 = ((cv_ - ev_) + gv_);
				double t61 = ((cw_ - ew_) + gw_);
				qu_ = t59;
				qv_ = t60;
				qw_ = t61;
			}
		} else if ((k_ == 2)) {
			{
				double t62 = ((cu_ - eu_) + gu_);
				double t63 = ((cv_ - ev_) + gv_);
				double t64 = ((cw_ - ew_) + gw_);
				pu_ = t62;
				pv_ = t63;
				pw_ = t64;
			}
			{
				double t65 = ((cu_ - eu_) - gu_);
				double t66 = ((cv_ - ev_) - gv_);
				double t67 = ((cw_ - ew_) - gw_);
				qu_ = t65;
				qv_ = t66;
				qw_ = t67;
			}
		} else if ((k_ == 3)) {
			{
				double t68 = ((cu_ - eu_) - gu_);
				double t69 = ((cv_ - ev_) - gv_);
				double t70 = ((cw_ - ew_) - gw_);
				pu_ = t68;
				pv_ = t69;
				pw_ = t70;
			}
			{
				double t71 = ((cu_ + eu_) - gu_);
				double t72 = ((cv_ + ev_) - gv_);
				double t73 = ((cw_ + ew_) - gw_);
				qu_ = t71;
				qv_ = t72;
				qw_ = t73;
			}
		} else {
			{
				double t74 = ((cu_ + eu_) - gu_);
				double t75 = ((cv_ + ev_) - gv_);
				double t76 = ((cw_ + ew_) - gw_);
				pu_ = t74;
				pv_ = t75;
				pw_ = t76;
			}
			{
				double t77 = ((cu_ + eu_) + gu_);
				double t78 = ((cv_ + ev_) + gv_);
				double t79 = ((cw_ + ew_) + gw_);
				qu_ = t77;
				qv_ = t78;
				qw_ = t79;
			}
		}
		if (((pw_ < margin_) || (qw_ < margin_))) {
			for (int64_t side_ = 1, e80 = 4; side_ <= e80; side_++) {
				double ps_ = NIL;
				double qs_ = NIL;
				double h_ = NIL;
				if ((side_ == 1)) {
					{
						double t81 = pu_;
						double t82 = qu_;
						double t83 = hu_;
						ps_ = t81;
						qs_ = t82;
						h_ = t83;
					}
				} else if ((side_ == 2)) {
					{
						double t84 = -(pu_);
						double t85 = -(qu_);
						double t86 = hu_;
						ps_ = t84;
						qs_ = t85;
						h_ = t86;
					}
				} else if ((side_ == 3)) {
					{
						double t87 = pv_;
						double t88 = qv_;
						double t89 = hv_;
						ps_ = t87;
						qs_ = t88;
						h_ = t89;
					}
				} else {
					{
						double t90 = -(pv_);
						double t91 = -(qv_);
						double t92 = hv_;
						ps_ = t90;
						qs_ = t91;
						h_ = t92;
					}
				}
				double pin_ = (h_ - ps_);
				double qin_ = (h_ - qs_);
				if (((((pin_ > (0.001)) && (qin_ < -((0.001))))) || (((pin_ < -((0.001))) && (qin_ > (0.001)))))) {
					double t_ = (pin_ / ((pin_ - qin_)));
					double w_ = (pw_ + (t_ * ((qw_ - pw_))));
					if ((w_ < margin_)) {
						double u_ = (pu_ + (t_ * ((qu_ - pu_))));
						double v_ = (pv_ + (t_ * ((qv_ - pv_))));
						double o_ = NIL;
						double ho_ = NIL;
						if ((side_ <= 2)) {
							{
								double t93 = v_;
								double t94 = hv_;
								o_ = t93;
								ho_ = t94;
							}
						} else {
							{
								double t95 = u_;
								double t96 = hu_;
								o_ = t95;
								ho_ = t96;
							}
						}
						if ((o_ < 0.0)) {
							o_ = -(o_);
						}
						if ((o_ < (ho_ - (0.001)))) {
							double hn_ = (hw_ + w_);
							i_ = (i_ + 1);
							{
								Body *t97 = I_;
								Body *t98 = R_;
								X->collide_A[IDX(i_, CAP_contacts)] = t97;
								X->collide_B[IDX(i_, CAP_contacts)] = t98;
								X->collide_slot[IDX(i_, CAP_contacts)] = 0;
							}
							X->collide_feat[IDX(i_, CAP_contacts)] = ((200 + (int64_t)((uint64_t)(4) * (uint64_t)(k_))) + side_);
							X->collide_px[IDX(i_, CAP_contacts)] = (((R_->x + (u_ * ux_)) + (v_ * vx_)) + (hn_ * nx_));
							X->collide_py[IDX(i_, CAP_contacts)] = (((R_->y + (u_ * uy_)) + (v_ * vy_)) + (hn_ * ny_));
							X->collide_pz[IDX(i_, CAP_contacts)] = (((R_->z + (u_ * uz_)) + (v_ * vz_)) + (hn_ * nz_));
							{
								double t99 = nx_;
								double t100 = ny_;
								double t101 = nz_;
								X->collide_nx[IDX(i_, CAP_contacts)] = t99;
								X->collide_ny[IDX(i_, CAP_contacts)] = t100;
								X->collide_nz[IDX(i_, CAP_contacts)] = t101;
							}
							X->collide_sep[IDX(i_, CAP_contacts)] = w_;
						}
					}
				}
			}
		}
	}
	X->collide_n = i_;
}

// core/collide.lua:473 collide.boxBox
static double collide_boxBox(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	if (!isnil(({ double t1 = A_->sideRadius; !isnil(t1) ? t1 : B_->sideRadius; }))) {
		double overlap_ = collide_referenceAxis(X, A_, B_);
		if ((overlap_ <= -(margin_))) {
			return NIL;
		}
		roundcontact_pair(X, A_, B_, margin_, overlap_, X->collide_refX, X->collide_refY, X->collide_refZ);
		return NIL;
	}
	if (((A_->bevel > 0.0) || (B_->bevel > 0.0))) {
		collide_prismPrism(X, A_, B_, margin_);
		return NIL;
	}
	double best_ = collide_referenceAxis(X, A_, B_);
	if ((best_ <= -(margin_))) {
		return NIL;
	}
	double nx_ = X->collide_refX;
	double ny_ = X->collide_refY;
	double nz_ = X->collide_refZ;
	int64_t rk_ = X->collide_refK;
	double a11_ = A_->r11;
	double a12_ = A_->r12;
	double a13_ = A_->r13;
	double a21_ = A_->r21;
	double a22_ = A_->r22;
	double a23_ = A_->r23;
	double a31_ = A_->r31;
	double a32_ = A_->r32;
	double a33_ = A_->r33;
	double b11_ = B_->r11;
	double b12_ = B_->r12;
	double b13_ = B_->r13;
	double b21_ = B_->r21;
	double b22_ = B_->r22;
	double b23_ = B_->r23;
	double b31_ = B_->r31;
	double b32_ = B_->r32;
	double b33_ = B_->r33;
	int edge_ = 0;
	double exx_ = NIL;
	double eyy_ = NIL;
	double ezz_ = NIL;
	int64_t ei_ = NILI;
	int64_t ej_ = NILI;
	int square_ = 1;
	for (int64_t i_ = 1, e6 = 3; i_ <= e6; i_++) {
		double ax_ = NIL;
		double ay_ = NIL;
		double az_ = NIL;
		if ((i_ == 1)) {
			{
				double t7 = a11_;
				double t8 = a21_;
				double t9 = a31_;
				ax_ = t7;
				ay_ = t8;
				az_ = t9;
			}
		} else if ((i_ == 2)) {
			{
				double t10 = a12_;
				double t11 = a22_;
				double t12 = a32_;
				ax_ = t10;
				ay_ = t11;
				az_ = t12;
			}
		} else {
			{
				double t13 = a13_;
				double t14 = a23_;
				double t15 = a33_;
				ax_ = t13;
				ay_ = t14;
				az_ = t15;
			}
		}
		double c1_ = (((ax_ * b11_) + (ay_ * b21_)) + (az_ * b31_));
		double c2_ = (((ax_ * b12_) + (ay_ * b22_)) + (az_ * b32_));
		double c3_ = (((ax_ * b13_) + (ay_ * b23_)) + (az_ * b33_));
		if ((c1_ < 0.0)) {
			c1_ = -(c1_);
		}
		if ((c2_ < 0.0)) {
			c2_ = -(c2_);
		}
		if ((c3_ < 0.0)) {
			c3_ = -(c3_);
		}
		if ((((c1_ < (0.9995)) && (c2_ < (0.9995))) && (c3_ < (0.9995)))) {
			square_ = 0;
			break;
		}
	}
	if (!(square_)) {
		double dx_ = (A_->x - B_->x);
		double dy_ = (A_->y - B_->y);
		double dz_ = (A_->z - B_->z);
		double ahx_ = A_->hx;
		double ahy_ = A_->hy;
		double ahz_ = A_->hz;
		double bhx_ = B_->hx;
		double bhy_ = B_->hy;
		double bhz_ = B_->hz;
		double eBest_ = (best_ - (0.0005));
		for (int64_t i_1 = 1, e16 = 3; i_1 <= e16; i_1++) {
			double ax_1 = NIL;
			double ay_1 = NIL;
			double az_1 = NIL;
			if ((i_1 == 1)) {
				{
					double t17 = a11_;
					double t18 = a21_;
					double t19 = a31_;
					ax_1 = t17;
					ay_1 = t18;
					az_1 = t19;
				}
			} else if ((i_1 == 2)) {
				{
					double t20 = a12_;
					double t21 = a22_;
					double t22 = a32_;
					ax_1 = t20;
					ay_1 = t21;
					az_1 = t22;
				}
			} else {
				{
					double t23 = a13_;
					double t24 = a23_;
					double t25 = a33_;
					ax_1 = t23;
					ay_1 = t24;
					az_1 = t25;
				}
			}
			for (int64_t j_ = 1, e26 = 3; j_ <= e26; j_++) {
				double bx_ = NIL;
				double by_ = NIL;
				double bz_ = NIL;
				if ((j_ == 1)) {
					{
						double t27 = b11_;
						double t28 = b21_;
						double t29 = b31_;
						bx_ = t27;
						by_ = t28;
						bz_ = t29;
					}
				} else if ((j_ == 2)) {
					{
						double t30 = b12_;
						double t31 = b22_;
						double t32 = b32_;
						bx_ = t30;
						by_ = t31;
						bz_ = t32;
					}
				} else {
					{
						double t33 = b13_;
						double t34 = b23_;
						double t35 = b33_;
						bx_ = t33;
						by_ = t34;
						bz_ = t35;
					}
				}
				double lx_ = ((ay_1 * bz_) - (az_1 * by_));
				double ly_ = ((az_1 * bx_) - (ax_1 * bz_));
				double lz_ = ((ax_1 * by_) - (ay_1 * bx_));
				double l2_ = (((lx_ * lx_) + (ly_ * ly_)) + (lz_ * lz_));
				if ((l2_ > 1e-6)) {
					double e1_ = (((a11_ * lx_) + (a21_ * ly_)) + (a31_ * lz_));
					double e2_ = (((a12_ * lx_) + (a22_ * ly_)) + (a32_ * lz_));
					double e3_ = (((a13_ * lx_) + (a23_ * ly_)) + (a33_ * lz_));
					if ((e1_ < 0.0)) {
						e1_ = -(e1_);
					}
					if ((e2_ < 0.0)) {
						e2_ = -(e2_);
					}
					if ((e3_ < 0.0)) {
						e3_ = -(e3_);
					}
					double f1_ = (((b11_ * lx_) + (b21_ * ly_)) + (b31_ * lz_));
					double f2_ = (((b12_ * lx_) + (b22_ * ly_)) + (b32_ * lz_));
					double f3_ = (((b13_ * lx_) + (b23_ * ly_)) + (b33_ * lz_));
					if ((f1_ < 0.0)) {
						f1_ = -(f1_);
					}
					if ((f2_ < 0.0)) {
						f2_ = -(f2_);
					}
					if ((f3_ < 0.0)) {
						f3_ = -(f3_);
					}
					double d_ = (((dx_ * lx_) + (dy_ * ly_)) + (dz_ * lz_));
					double ad_ = d_;
					if ((ad_ < 0.0)) {
						ad_ = -(ad_);
					}
					double o_ = ((((((ahx_ * e1_) + (ahy_ * e2_)) + (ahz_ * e3_))) + ((((bhx_ * f1_) + (bhy_ * f2_)) + (bhz_ * f3_)))) - ad_);
					if (((o_ < 0.0) || (o_ < eBest_))) {
						double il_ = (1.0 / sqrt(l2_));
						o_ = (o_ * il_);
						if ((o_ <= -(margin_))) {
							return NIL;
						}
						if ((o_ < eBest_)) {
							eBest_ = o_;
							if ((d_ < 0.0)) {
								il_ = -(il_);
							}
							{
								double t36 = (lx_ * il_);
								double t37 = (ly_ * il_);
								double t38 = (lz_ * il_);
								int64_t t39 = i_1;
								int64_t t40 = j_;
								exx_ = t36;
								eyy_ = t37;
								ezz_ = t38;
								ei_ = t39;
								ej_ = t40;
							}
							edge_ = 1;
						}
					}
				}
			}
		}
	}
	collide_cornersInto(X, A_, B_, margin_, nx_, ny_, nz_);
	collide_cornersInto(X, B_, A_, margin_, -(nx_), -(ny_), -(nz_));
	if (edge_) {
		double lx_1 = exx_;
		double ly_1 = eyy_;
		double lz_1 = ezz_;
		{
			double t43 = a11_;
			double t44 = a21_;
			double t45 = a31_;
			X->collide_ABX[1] = t43;
			X->collide_ABY[1] = t44;
			X->collide_ABZ[1] = t45;
		}
		{
			double t46 = a12_;
			double t47 = a22_;
			double t48 = a32_;
			X->collide_ABX[2] = t46;
			X->collide_ABY[2] = t47;
			X->collide_ABZ[2] = t48;
		}
		{
			double t49 = a13_;
			double t50 = a23_;
			double t51 = a33_;
			X->collide_ABX[3] = t49;
			X->collide_ABY[3] = t50;
			X->collide_ABZ[3] = t51;
		}
		double pax_ = A_->x;
		double pay_ = A_->y;
		double paz_ = A_->z;
		double h1_ = A_->hx;
		double h2_ = A_->hy;
		double h3_ = A_->hz;
		for (int64_t k_ = 1, e52 = 3; k_ <= e52; k_++) {
			if ((k_ != ei_)) {
				double ax_2 = X->collide_ABX[IDX(k_, CAP_small)];
				double ay_2 = X->collide_ABY[IDX(k_, CAP_small)];
				double az_2 = X->collide_ABZ[IDX(k_, CAP_small)];
				double h_ = ({ double t53 = (((k_ == 1)) ? h1_ : NIL); !isnil(t53) ? t53 : (({ double t54 = (((k_ == 2)) ? h2_ : NIL); !isnil(t54) ? t54 : h3_; })); });
				if (((((ax_2 * lx_1) + (ay_2 * ly_1)) + (az_2 * lz_1)) > 0.0)) {
					h_ = -(h_);
				}
				{
					double t55 = (pax_ + (ax_2 * h_));
					double t56 = (pay_ + (ay_2 * h_));
					double t57 = (paz_ + (az_2 * h_));
					pax_ = t55;
					pay_ = t56;
					paz_ = t57;
				}
			}
		}
		double dax_ = X->collide_ABX[IDX(ei_, CAP_small)];
		double day_ = X->collide_ABY[IDX(ei_, CAP_small)];
		double daz_ = X->collide_ABZ[IDX(ei_, CAP_small)];
		double ha_ = ({ double t58 = (((ei_ == 1)) ? h1_ : NIL); !isnil(t58) ? t58 : (({ double t59 = (((ei_ == 2)) ? h2_ : NIL); !isnil(t59) ? t59 : h3_; })); });
		{
			double t60 = b11_;
			double t61 = b21_;
			double t62 = b31_;
			X->collide_ABX[1] = t60;
			X->collide_ABY[1] = t61;
			X->collide_ABZ[1] = t62;
		}
		{
			double t63 = b12_;
			double t64 = b22_;
			double t65 = b32_;
			X->collide_ABX[2] = t63;
			X->collide_ABY[2] = t64;
			X->collide_ABZ[2] = t65;
		}
		{
			double t66 = b13_;
			double t67 = b23_;
			double t68 = b33_;
			X->collide_ABX[3] = t66;
			X->collide_ABY[3] = t67;
			X->collide_ABZ[3] = t68;
		}
		double pbx_ = B_->x;
		double pby_ = B_->y;
		double pbz_ = B_->z;
		{
			double t69 = B_->hx;
			double t70 = B_->hy;
			double t71 = B_->hz;
			h1_ = t69;
			h2_ = t70;
			h3_ = t71;
		}
		for (int64_t k_1 = 1, e72 = 3; k_1 <= e72; k_1++) {
			if ((k_1 != ej_)) {
				double bx_1 = X->collide_ABX[IDX(k_1, CAP_small)];
				double by_1 = X->collide_ABY[IDX(k_1, CAP_small)];
				double bz_1 = X->collide_ABZ[IDX(k_1, CAP_small)];
				double h_1 = ({ double t73 = (((k_1 == 1)) ? h1_ : NIL); !isnil(t73) ? t73 : (({ double t74 = (((k_1 == 2)) ? h2_ : NIL); !isnil(t74) ? t74 : h3_; })); });
				if (((((bx_1 * lx_1) + (by_1 * ly_1)) + (bz_1 * lz_1)) < 0.0)) {
					h_1 = -(h_1);
				}
				{
					double t75 = (pbx_ + (bx_1 * h_1));
					double t76 = (pby_ + (by_1 * h_1));
					double t77 = (pbz_ + (bz_1 * h_1));
					pbx_ = t75;
					pby_ = t76;
					pbz_ = t77;
				}
			}
		}
		double dbx_ = X->collide_ABX[IDX(ej_, CAP_small)];
		double dby_ = X->collide_ABY[IDX(ej_, CAP_small)];
		double dbz_ = X->collide_ABZ[IDX(ej_, CAP_small)];
		double hb_ = ({ double t78 = (((ej_ == 1)) ? h1_ : NIL); !isnil(t78) ? t78 : (({ double t79 = (((ej_ == 2)) ? h2_ : NIL); !isnil(t79) ? t79 : h3_; })); });
		double rx_ = (pax_ - pbx_);
		double ry_ = (pay_ - pby_);
		double rz_ = (paz_ - pbz_);
		double b_ = (((dax_ * dbx_) + (day_ * dby_)) + (daz_ * dbz_));
		double c_ = (((dax_ * rx_) + (day_ * ry_)) + (daz_ * rz_));
		double f_ = (((dbx_ * rx_) + (dby_ * ry_)) + (dbz_ * rz_));
		double s_ = ((((b_ * f_) - c_)) / ((1.0 - (b_ * b_))));
		if ((s_ < -(ha_))) {
			s_ = -(ha_);
		} else if ((s_ > ha_)) {
			s_ = ha_;
		}
		double t_ = (f_ + (s_ * b_));
		if ((t_ < -(hb_))) {
			t_ = -(hb_);
		} else if ((t_ > hb_)) {
			t_ = hb_;
		}
		s_ = ((t_ * b_) - c_);
		if ((s_ < -(ha_))) {
			s_ = -(ha_);
		} else if ((s_ > ha_)) {
			s_ = ha_;
		}
		double px_ = (pax_ + (dax_ * s_));
		double py_ = (pay_ + (day_ * s_));
		double pz_ = (paz_ + (daz_ * s_));
		double sep_ = ((((((px_ - pbx_) - (dbx_ * t_))) * lx_1) + ((((py_ - pby_) - (dby_ * t_))) * ly_1)) + ((((pz_ - pbz_) - (dbz_ * t_))) * lz_1));
		X->collide_FEAT = (double)(((300 + (int64_t)((uint64_t)(3) * (uint64_t)(ei_))) + ej_));
		if ((sep_ < margin_)) {
			collide_add(X, A_, B_, px_, py_, pz_, lx_1, ly_1, lz_1, sep_, 0);
		}
	} else if ((rk_ <= 3)) {
		collide_clipFace(X, B_, A_, rk_, -(nx_), -(ny_), -(nz_), margin_);
	} else {
		collide_clipFace(X, A_, B_, (rk_ - 3), nx_, ny_, nz_, margin_);
	}
	return NIL;
}

// core/collide.lua:645 collide.ring
static double collide_ring(Ctx *restrict X, Body *P_) {
	double hx_ = P_->hx;
	double hy_ = P_->hy;
	double c_ = P_->bevel;
	if ((c_ < (1e-5))) {
		c_ = (1e-5);
	}
	{
		double t1 = hx_;
		double t2 = (hy_ - c_);
		X->collide_RLX[1] = t1;
		X->collide_RLY[1] = t2;
	}
	{
		double t3 = (hx_ - c_);
		double t4 = hy_;
		X->collide_RLX[2] = t3;
		X->collide_RLY[2] = t4;
	}
	{
		double t5 = (-(hx_) + c_);
		double t6 = hy_;
		X->collide_RLX[3] = t5;
		X->collide_RLY[3] = t6;
	}
	{
		double t7 = -(hx_);
		double t8 = (hy_ - c_);
		X->collide_RLX[4] = t7;
		X->collide_RLY[4] = t8;
	}
	{
		double t9 = -(hx_);
		double t10 = (-(hy_) + c_);
		X->collide_RLX[5] = t9;
		X->collide_RLY[5] = t10;
	}
	{
		double t11 = (-(hx_) + c_);
		double t12 = -(hy_);
		X->collide_RLX[6] = t11;
		X->collide_RLY[6] = t12;
	}
	{
		double t13 = (hx_ - c_);
		double t14 = -(hy_);
		X->collide_RLX[7] = t13;
		X->collide_RLY[7] = t14;
	}
	{
		double t15 = hx_;
		double t16 = (-(hy_) + c_);
		X->collide_RLX[8] = t15;
		X->collide_RLY[8] = t16;
	}
	{
		return c_;
	}
}

// core/collide.lua:661 collide.pext
static double collide_pext(Ctx *restrict X, Body *P_, double lx_, double ly_, double lz_) {
	double c_ = P_->bevel;
	if ((c_ < (1e-5))) {
		c_ = (1e-5);
	}
	double a_ = (((P_->r11 * lx_) + (P_->r21 * ly_)) + (P_->r31 * lz_));
	double b_ = (((P_->r12 * lx_) + (P_->r22 * ly_)) + (P_->r32 * lz_));
	double z_ = (((P_->r13 * lx_) + (P_->r23 * ly_)) + (P_->r33 * lz_));
	if ((a_ < 0.0)) {
		a_ = -(a_);
	}
	if ((b_ < 0.0)) {
		b_ = -(b_);
	}
	if ((z_ < 0.0)) {
		z_ = -(z_);
	}
	double e1_ = ((P_->hx * a_) + (((P_->hy - c_)) * b_));
	double e2_ = ((((P_->hx - c_)) * a_) + (P_->hy * b_));
	{
		return ((P_->hz * z_) + (({ double t1 = (((e1_ > e2_)) ? e1_ : NIL); !isnil(t1) ? t1 : e2_; })));
	}
}

// core/collide.lua:675 collide.pdir
static struct R_collide_pdir collide_pdir(Ctx *restrict X, Body *P_, int64_t k_) {
	if ((k_ == 1)) {
		{
			return (struct R_collide_pdir){ P_->r11, P_->r21, P_->r31 };
		}
	}
	if ((k_ == 2)) {
		{
			return (struct R_collide_pdir){ P_->r12, P_->r22, P_->r32 };
		}
	}
	if ((k_ == 3)) {
		{
			return (struct R_collide_pdir){ P_->r13, P_->r23, P_->r33 };
		}
	}
	if ((k_ == 4)) {
		{
			return (struct R_collide_pdir){ ((sqrt((double)(0.5))) * ((P_->r11 + P_->r12))), ((sqrt((double)(0.5))) * ((P_->r21 + P_->r22))), ((sqrt((double)(0.5))) * ((P_->r31 + P_->r32))) };
		}
	}
	{
		return (struct R_collide_pdir){ ((sqrt((double)(0.5))) * ((P_->r11 - P_->r12))), ((sqrt((double)(0.5))) * ((P_->r21 - P_->r22))), ((sqrt((double)(0.5))) * ((P_->r31 - P_->r32))) };
	}
}

// core/collide.lua:683 collide.lpt
static struct R_collide_lpt collide_lpt(Ctx *restrict X, Body *P_, double x_, double y_, double z_) {
	{
		return (struct R_collide_lpt){ (((P_->x + (P_->r11 * x_)) + (P_->r12 * y_)) + (P_->r13 * z_)), (((P_->y + (P_->r21 * x_)) + (P_->r22 * y_)) + (P_->r23 * z_)), (((P_->z + (P_->r31 * x_)) + (P_->r32 * y_)) + (P_->r33 * z_)) };
	}
}

// core/collide.lua:690 collide.refFace
static int64_t collide_refFace(Ctx *restrict X, Body *P_, int64_t k_, int64_t s_) {
	double c_ = collide_ring(X, P_);
	double hz_ = P_->hz;
	if ((k_ == 3)) {
		for (int64_t v_ = 1, e2 = 8; v_ <= e2; v_++) {
			int64_t j_ = (((s_ > 0)) ? v_ : ((9 - v_)));
			{
				struct R_collide_lpt t3 = collide_lpt(X, P_, X->collide_RLX[IDX(j_, CAP_small)], X->collide_RLY[IDX(j_, CAP_small)], ((double)(s_) * hz_));
				X->collide_RFX[IDX(v_, CAP_small)] = t3.v1;
				X->collide_RFY[IDX(v_, CAP_small)] = t3.v2;
				X->collide_RFZ[IDX(v_, CAP_small)] = t3.v3;
			}
		}
		{
			return 8;
		}
	}
	int64_t f_ = (((k_ == 1)) ? 8 : ((((k_ == 2)) ? 2 : ((((k_ == 4)) ? 1 : 7)))));
	if ((s_ < 0)) {
		f_ = (imod(((f_ + 3)), 8) + 1);
	}
	int64_t g_ = (imod(f_, 8) + 1);
	{
		struct R_collide_lpt t5 = collide_lpt(X, P_, X->collide_RLX[IDX(f_, CAP_small)], X->collide_RLY[IDX(f_, CAP_small)], -(hz_));
		X->collide_RFX[1] = t5.v1;
		X->collide_RFY[1] = t5.v2;
		X->collide_RFZ[1] = t5.v3;
	}
	{
		struct R_collide_lpt t7 = collide_lpt(X, P_, X->collide_RLX[IDX(g_, CAP_small)], X->collide_RLY[IDX(g_, CAP_small)], -(hz_));
		X->collide_RFX[2] = t7.v1;
		X->collide_RFY[2] = t7.v2;
		X->collide_RFZ[2] = t7.v3;
	}
	{
		struct R_collide_lpt t9 = collide_lpt(X, P_, X->collide_RLX[IDX(g_, CAP_small)], X->collide_RLY[IDX(g_, CAP_small)], hz_);
		X->collide_RFX[3] = t9.v1;
		X->collide_RFY[3] = t9.v2;
		X->collide_RFZ[3] = t9.v3;
	}
	{
		struct R_collide_lpt t11 = collide_lpt(X, P_, X->collide_RLX[IDX(f_, CAP_small)], X->collide_RLY[IDX(f_, CAP_small)], hz_);
		X->collide_RFX[4] = t11.v1;
		X->collide_RFY[4] = t11.v2;
		X->collide_RFZ[4] = t11.v3;
	}
	{
		return 4;
	}
}

// core/collide.lua:714 collide.incFace
static int64_t collide_incFace(Ctx *restrict X, Body *I_, double nx_, double ny_, double nz_) {
	collide_ring(X, I_);
	double lx_ = (((I_->r11 * nx_) + (I_->r21 * ny_)) + (I_->r31 * nz_));
	double ly_ = (((I_->r12 * nx_) + (I_->r22 * ny_)) + (I_->r32 * nz_));
	double lz_ = (((I_->r13 * nx_) + (I_->r23 * ny_)) + (I_->r33 * nz_));
	double best_ = lz_;
	int64_t bf_ = -(1);
	if ((-(lz_) < best_)) {
		{
			double t2 = -(lz_);
			int64_t t3 = -(2);
			best_ = t2;
			bf_ = t3;
		}
	}
	for (int64_t f_ = 1, e4 = 8; f_ <= e4; f_++) {
		double d_ = ((X->collide_SNXL[IDX(f_, CAP_small)] * lx_) + (X->collide_SNYL[IDX(f_, CAP_small)] * ly_));
		if ((d_ < best_)) {
			{
				double t5 = d_;
				int64_t t6 = f_;
				best_ = t5;
				bf_ = t6;
			}
		}
	}
	double hz_ = I_->hz;
	X->collide_INCF = bf_;
	if ((bf_ < 0)) {
		double z_ = ({ double t7 = (((bf_ == -(1))) ? hz_ : NIL); !isnil(t7) ? t7 : -(hz_); });
		for (int64_t v_ = 1, e8 = 8; v_ <= e8; v_++) {
			{
				struct R_collide_lpt t9 = collide_lpt(X, I_, X->collide_RLX[IDX(v_, CAP_small)], X->collide_RLY[IDX(v_, CAP_small)], z_);
				X->collide_P1X[IDX(v_, CAP_small)] = t9.v1;
				X->collide_P1Y[IDX(v_, CAP_small)] = t9.v2;
				X->collide_P1Z[IDX(v_, CAP_small)] = t9.v3;
			}
		}
		{
			return 8;
		}
	}
	int64_t g_ = (imod(bf_, 8) + 1);
	{
		struct R_collide_lpt t11 = collide_lpt(X, I_, X->collide_RLX[IDX(bf_, CAP_small)], X->collide_RLY[IDX(bf_, CAP_small)], -(hz_));
		X->collide_P1X[1] = t11.v1;
		X->collide_P1Y[1] = t11.v2;
		X->collide_P1Z[1] = t11.v3;
	}
	{
		struct R_collide_lpt t13 = collide_lpt(X, I_, X->collide_RLX[IDX(g_, CAP_small)], X->collide_RLY[IDX(g_, CAP_small)], -(hz_));
		X->collide_P1X[2] = t13.v1;
		X->collide_P1Y[2] = t13.v2;
		X->collide_P1Z[2] = t13.v3;
	}
	{
		struct R_collide_lpt t15 = collide_lpt(X, I_, X->collide_RLX[IDX(g_, CAP_small)], X->collide_RLY[IDX(g_, CAP_small)], hz_);
		X->collide_P1X[3] = t15.v1;
		X->collide_P1Y[3] = t15.v2;
		X->collide_P1Z[3] = t15.v3;
	}
	{
		struct R_collide_lpt t17 = collide_lpt(X, I_, X->collide_RLX[IDX(bf_, CAP_small)], X->collide_RLY[IDX(bf_, CAP_small)], hz_);
		X->collide_P1X[4] = t17.v1;
		X->collide_P1Y[4] = t17.v2;
		X->collide_P1Z[4] = t17.v3;
	}
	{
		return 4;
	}
}

// core/collide.lua:742 collide.suppEdge
static struct R_collide_suppEdge collide_suppEdge(Ctx *restrict X, Body *P_, int64_t k_, double wx_, double wy_, double wz_) {
	double c_ = collide_ring(X, P_);
	double lx_ = (((P_->r11 * wx_) + (P_->r21 * wy_)) + (P_->r31 * wz_));
	double ly_ = (((P_->r12 * wx_) + (P_->r22 * wy_)) + (P_->r32 * wz_));
	double lz_ = (((P_->r13 * wx_) + (P_->r23 * wy_)) + (P_->r33 * wz_));
	double hx_ = P_->hx;
	double hy_ = P_->hy;
	double hz_ = P_->hz;
	double z_ = ({ double t2 = (((lz_ >= 0.0)) ? hz_ : NIL); !isnil(t2) ? t2 : -(hz_); });
	if ((k_ == 3)) {
		double best_ = -(HUGE_VAL);
		int64_t bv_ = 1;
		for (int64_t v_ = 1, e3 = 8; v_ <= e3; v_++) {
			double d_ = ((X->collide_RLX[IDX(v_, CAP_small)] * lx_) + (X->collide_RLY[IDX(v_, CAP_small)] * ly_));
			if ((d_ > best_)) {
				{
					double t4 = d_;
					int64_t t5 = v_;
					best_ = t4;
					bv_ = t5;
				}
			}
		}
		struct R_collide_lpt t6 = collide_lpt(X, P_, X->collide_RLX[IDX(bv_, CAP_small)], X->collide_RLY[IDX(bv_, CAP_small)], 0.0);
		double x_ = t6.v1;
		double y_ = t6.v2;
		double zz_ = t6.v3;
		{
			return (struct R_collide_suppEdge){ x_, y_, zz_, hz_ };
		}
	} else if ((k_ == 1)) {
		struct R_collide_lpt t8 = collide_lpt(X, P_, 0.0, ({ double t10 = (((ly_ >= 0.0)) ? hy_ : NIL); !isnil(t10) ? t10 : -(hy_); }), z_);
		double x_1 = t8.v1;
		double y_1 = t8.v2;
		double zz_1 = t8.v3;
		{
			return (struct R_collide_suppEdge){ x_1, y_1, zz_1, (hx_ - c_) };
		}
	} else if ((k_ == 2)) {
		struct R_collide_lpt t11 = collide_lpt(X, P_, ({ double t13 = (((lx_ >= 0.0)) ? hx_ : NIL); !isnil(t13) ? t13 : -(hx_); }), 0.0, z_);
		double x_2 = t11.v1;
		double y_2 = t11.v2;
		double zz_2 = t11.v3;
		{
			return (struct R_collide_suppEdge){ x_2, y_2, zz_2, (hy_ - c_) };
		}
	} else if ((k_ == 4)) {
		double mx_ = (hx_ - (0.5 * c_));
		double my_ = (-(hy_) + (0.5 * c_));
		if ((((-(mx_) * lx_) - (my_ * ly_)) > ((mx_ * lx_) + (my_ * ly_)))) {
			{
				double t14 = -(mx_);
				double t15 = -(my_);
				mx_ = t14;
				my_ = t15;
			}
		}
		struct R_collide_lpt t16 = collide_lpt(X, P_, mx_, my_, z_);
		double x_3 = t16.v1;
		double y_3 = t16.v2;
		double zz_3 = t16.v3;
		{
			return (struct R_collide_suppEdge){ x_3, y_3, zz_3, ((sqrt((double)(0.5))) * c_) };
		}
	}
	double mx_1 = (hx_ - (0.5 * c_));
	double my_1 = (hy_ - (0.5 * c_));
	if ((((-(mx_1) * lx_) - (my_1 * ly_)) > ((mx_1 * lx_) + (my_1 * ly_)))) {
		{
			double t18 = -(mx_1);
			double t19 = -(my_1);
			mx_1 = t18;
			my_1 = t19;
		}
	}
	struct R_collide_lpt t20 = collide_lpt(X, P_, mx_1, my_1, z_);
	double x_4 = t20.v1;
	double y_4 = t20.v2;
	double zz_4 = t20.v3;
	{
		return (struct R_collide_suppEdge){ x_4, y_4, zz_4, ((sqrt((double)(0.5))) * c_) };
	}
}

// core/collide.lua:794 collide.pextAB
static double collide_pextAB(Ctx *restrict X, double lx_, double ly_, double lz_) {
	double a_ = (((X->collide_a11 * lx_) + (X->collide_a21 * ly_)) + (X->collide_a31 * lz_));
	double b_ = (((X->collide_a12 * lx_) + (X->collide_a22 * ly_)) + (X->collide_a32 * lz_));
	double z_ = (((X->collide_a13 * lx_) + (X->collide_a23 * ly_)) + (X->collide_a33 * lz_));
	if ((a_ < 0.0)) {
		a_ = -(a_);
	}
	if ((b_ < 0.0)) {
		b_ = -(b_);
	}
	if ((z_ < 0.0)) {
		z_ = -(z_);
	}
	double e1_ = ((X->collide_ahx * a_) + (X->collide_ahyc * b_));
	double e2_ = ((X->collide_ahxc * a_) + (X->collide_ahy * b_));
	double ea_ = ((X->collide_ahz * z_) + (({ double t1 = (((e1_ > e2_)) ? e1_ : NIL); !isnil(t1) ? t1 : e2_; })));
	a_ = (((X->collide_b11 * lx_) + (X->collide_b21 * ly_)) + (X->collide_b31 * lz_));
	b_ = (((X->collide_b12 * lx_) + (X->collide_b22 * ly_)) + (X->collide_b32 * lz_));
	z_ = (((X->collide_b13 * lx_) + (X->collide_b23 * ly_)) + (X->collide_b33 * lz_));
	if ((a_ < 0.0)) {
		a_ = -(a_);
	}
	if ((b_ < 0.0)) {
		b_ = -(b_);
	}
	if ((z_ < 0.0)) {
		z_ = -(z_);
	}
	{
		double t2 = ((X->collide_bhx * a_) + (X->collide_bhyc * b_));
		double t3 = ((X->collide_bhxc * a_) + (X->collide_bhy * b_));
		e1_ = t2;
		e2_ = t3;
	}
	{
		return (ea_ + (((X->collide_bhz * z_) + (({ double t4 = (((e1_ > e2_)) ? e1_ : NIL); !isnil(t4) ? t4 : e2_; })))));
	}
}

// core/collide.lua:812 collide.prismAxis
static int collide_prismAxis(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	double dx_ = (A_->x - B_->x);
	double dy_ = (A_->y - B_->y);
	double dz_ = (A_->z - B_->z);
	{
		double t1 = A_->r11;
		double t2 = A_->r12;
		double t3 = A_->r13;
		double t4 = A_->r21;
		double t5 = A_->r22;
		double t6 = A_->r23;
		double t7 = A_->r31;
		double t8 = A_->r32;
		double t9 = A_->r33;
		X->collide_a11 = t1;
		X->collide_a12 = t2;
		X->collide_a13 = t3;
		X->collide_a21 = t4;
		X->collide_a22 = t5;
		X->collide_a23 = t6;
		X->collide_a31 = t7;
		X->collide_a32 = t8;
		X->collide_a33 = t9;
	}
	{
		double t10 = B_->r11;
		double t11 = B_->r12;
		double t12 = B_->r13;
		double t13 = B_->r21;
		double t14 = B_->r22;
		double t15 = B_->r23;
		double t16 = B_->r31;
		double t17 = B_->r32;
		double t18 = B_->r33;
		X->collide_b11 = t10;
		X->collide_b12 = t11;
		X->collide_b13 = t12;
		X->collide_b21 = t13;
		X->collide_b22 = t14;
		X->collide_b23 = t15;
		X->collide_b31 = t16;
		X->collide_b32 = t17;
		X->collide_b33 = t18;
	}
	double c_ = A_->bevel;
	if ((c_ < (1e-5))) {
		c_ = (1e-5);
	}
	{
		double t19 = A_->hx;
		double t20 = A_->hy;
		double t21 = A_->hz;
		X->collide_ahx = t19;
		X->collide_ahy = t20;
		X->collide_ahz = t21;
	}
	{
		double t22 = (X->collide_ahy - c_);
		double t23 = (X->collide_ahx - c_);
		X->collide_ahyc = t22;
		X->collide_ahxc = t23;
	}
	c_ = B_->bevel;
	if ((c_ < (1e-5))) {
		c_ = (1e-5);
	}
	{
		double t24 = B_->hx;
		double t25 = B_->hy;
		double t26 = B_->hz;
		X->collide_bhx = t24;
		X->collide_bhy = t25;
		X->collide_bhz = t26;
	}
	{
		double t27 = (X->collide_bhy - c_);
		double t28 = (X->collide_bhx - c_);
		X->collide_bhyc = t27;
		X->collide_bhxc = t28;
	}
	{
		double t29 = X->collide_a11;
		double t30 = X->collide_a21;
		double t31 = X->collide_a31;
		X->collide_DX[1] = t29;
		X->collide_DY[1] = t30;
		X->collide_DZ[1] = t31;
	}
	{
		double t32 = X->collide_a12;
		double t33 = X->collide_a22;
		double t34 = X->collide_a32;
		X->collide_DX[2] = t32;
		X->collide_DY[2] = t33;
		X->collide_DZ[2] = t34;
	}
	{
		double t35 = X->collide_a13;
		double t36 = X->collide_a23;
		double t37 = X->collide_a33;
		X->collide_DX[3] = t35;
		X->collide_DY[3] = t36;
		X->collide_DZ[3] = t37;
	}
	{
		double t38 = ((sqrt((double)(0.5))) * ((X->collide_a11 + X->collide_a12)));
		double t39 = ((sqrt((double)(0.5))) * ((X->collide_a21 + X->collide_a22)));
		double t40 = ((sqrt((double)(0.5))) * ((X->collide_a31 + X->collide_a32)));
		X->collide_DX[4] = t38;
		X->collide_DY[4] = t39;
		X->collide_DZ[4] = t40;
	}
	{
		double t41 = ((sqrt((double)(0.5))) * ((X->collide_a11 - X->collide_a12)));
		double t42 = ((sqrt((double)(0.5))) * ((X->collide_a21 - X->collide_a22)));
		double t43 = ((sqrt((double)(0.5))) * ((X->collide_a31 - X->collide_a32)));
		X->collide_DX[5] = t41;
		X->collide_DY[5] = t42;
		X->collide_DZ[5] = t43;
	}
	{
		double t44 = X->collide_b11;
		double t45 = X->collide_b21;
		double t46 = X->collide_b31;
		X->collide_DX[6] = t44;
		X->collide_DY[6] = t45;
		X->collide_DZ[6] = t46;
	}
	{
		double t47 = X->collide_b12;
		double t48 = X->collide_b22;
		double t49 = X->collide_b32;
		X->collide_DX[7] = t47;
		X->collide_DY[7] = t48;
		X->collide_DZ[7] = t49;
	}
	{
		double t50 = X->collide_b13;
		double t51 = X->collide_b23;
		double t52 = X->collide_b33;
		X->collide_DX[8] = t50;
		X->collide_DY[8] = t51;
		X->collide_DZ[8] = t52;
	}
	{
		double t53 = ((sqrt((double)(0.5))) * ((X->collide_b11 + X->collide_b12)));
		double t54 = ((sqrt((double)(0.5))) * ((X->collide_b21 + X->collide_b22)));
		double t55 = ((sqrt((double)(0.5))) * ((X->collide_b31 + X->collide_b32)));
		X->collide_DX[9] = t53;
		X->collide_DY[9] = t54;
		X->collide_DZ[9] = t55;
	}
	{
		double t56 = ((sqrt((double)(0.5))) * ((X->collide_b11 - X->collide_b12)));
		double t57 = ((sqrt((double)(0.5))) * ((X->collide_b21 - X->collide_b22)));
		double t58 = ((sqrt((double)(0.5))) * ((X->collide_b31 - X->collide_b32)));
		X->collide_DX[10] = t56;
		X->collide_DY[10] = t57;
		X->collide_DZ[10] = t58;
	}
	double best_ = HUGE_VAL;
	int64_t bw_ = 0;
	int64_t bk_ = 0;
	int64_t bs_ = 1;
	for (int64_t q_ = 1, e59 = 10; q_ <= e59; q_++) {
		double lx_ = X->collide_DX[IDX(q_, CAP_small)];
		double ly_ = X->collide_DY[IDX(q_, CAP_small)];
		double lz_ = X->collide_DZ[IDX(q_, CAP_small)];
		double d_ = (((dx_ * lx_) + (dy_ * ly_)) + (dz_ * lz_));
		double o_ = (collide_pextAB(X, lx_, ly_, lz_) - ((((d_ < 0.0)) ? -(d_) : d_)));
		if ((o_ <= -(margin_))) {
			{
				return 0;
			}
		}
		if ((q_ <= 5)) {
			if ((o_ < best_)) {
				{
					double t61 = o_;
					int64_t t62 = q_;
					best_ = t61;
					bw_ = 1;
					bk_ = t62;
				}
				bs_ = (((d_ < 0.0)) ? 1 : -(1));
			}
		} else if ((o_ < (best_ - (0.0005)))) {
			{
				double t63 = o_;
				int64_t t64 = (q_ - 5);
				best_ = t63;
				bw_ = 2;
				bk_ = t64;
			}
			bs_ = (((d_ > 0.0)) ? 1 : -(1));
		}
	}
	double eb_ = (best_ - (0.0005));
	int64_t ei_ = 0;
	int64_t ej_ = 0;
	double ex_ = 0.0;
	double ey_ = 0.0;
	double ez_ = 0.0;
	for (int64_t i_ = 1, e65 = 5; i_ <= e65; i_++) {
		double ax_ = X->collide_DX[IDX(i_, CAP_small)];
		double ay_ = X->collide_DY[IDX(i_, CAP_small)];
		double az_ = X->collide_DZ[IDX(i_, CAP_small)];
		for (int64_t j_ = 1, e66 = 5; j_ <= e66; j_++) {
			double bx_ = X->collide_DX[IDX((5 + j_), CAP_small)];
			double by_ = X->collide_DY[IDX((5 + j_), CAP_small)];
			double bz_ = X->collide_DZ[IDX((5 + j_), CAP_small)];
			double lx_1 = ((ay_ * bz_) - (az_ * by_));
			double ly_1 = ((az_ * bx_) - (ax_ * bz_));
			double lz_1 = ((ax_ * by_) - (ay_ * bx_));
			double l2_ = (((lx_1 * lx_1) + (ly_1 * ly_1)) + (lz_1 * lz_1));
			if ((l2_ > 1e-6)) {
				double il_ = (1.0 / sqrt(l2_));
				{
					double t67 = (lx_1 * il_);
					double t68 = (ly_1 * il_);
					double t69 = (lz_1 * il_);
					lx_1 = t67;
					ly_1 = t68;
					lz_1 = t69;
				}
				double d_1 = (((dx_ * lx_1) + (dy_ * ly_1)) + (dz_ * lz_1));
				if ((d_1 < 0.0)) {
					{
						double t70 = -(lx_1);
						double t71 = -(ly_1);
						double t72 = -(lz_1);
						double t73 = -(d_1);
						lx_1 = t70;
						ly_1 = t71;
						lz_1 = t72;
						d_1 = t73;
					}
				}
				double o_1 = (collide_pextAB(X, lx_1, ly_1, lz_1) - d_1);
				if ((o_1 <= -(margin_))) {
					{
						return 0;
					}
				}
				if ((o_1 < eb_)) {
					{
						double t75 = o_1;
						int64_t t76 = i_;
						int64_t t77 = j_;
						double t78 = lx_1;
						double t79 = ly_1;
						double t80 = lz_1;
						eb_ = t75;
						ei_ = t76;
						ej_ = t77;
						ex_ = t78;
						ey_ = t79;
						ez_ = t80;
					}
				}
			}
		}
	}
	{
		double t81 = best_;
		int64_t t82 = bw_;
		int64_t t83 = bk_;
		int64_t t84 = bs_;
		X->collide_AX_BEST = t81;
		X->collide_AX_BW = t82;
		X->collide_AX_BK = t83;
		X->collide_AX_BS = t84;
	}
	{
		double t85 = eb_;
		int64_t t86 = ei_;
		int64_t t87 = ej_;
		double t88 = ex_;
		double t89 = ey_;
		double t90 = ez_;
		X->collide_AX_EB = t85;
		X->collide_AX_EI = t86;
		X->collide_AX_EJ = t87;
		X->collide_AX_EX = t88;
		X->collide_AX_EY = t89;
		X->collide_AX_EZ = t90;
	}
	{
		return 1;
	}
}

// core/collide.lua:883 collide.swept
static void collide_swept(Ctx *restrict X, Body *G_, Body *P_, double dt_) {
	{
		double t1 = (P_->x + (P_->vx * dt_));
		double t2 = (P_->y + (P_->vy * dt_));
		double t3 = (P_->z + (P_->vz * dt_));
		G_->x = t1;
		G_->y = t2;
		G_->z = t3;
	}
	{
		double t4 = P_->hx;
		double t5 = P_->hy;
		double t6 = P_->hz;
		double t7 = P_->bevel;
		G_->hx = t4;
		G_->hy = t5;
		G_->hz = t6;
		G_->bevel = t7;
	}
	double wx_ = P_->wx;
	double wy_ = P_->wy;
	double wz_ = P_->wz;
	double w_ = sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_)));
	double a_ = (w_ * dt_);
	if ((a_ < 1e-9)) {
		{
			double t8 = P_->r11;
			double t9 = P_->r12;
			double t10 = P_->r13;
			double t11 = P_->r21;
			double t12 = P_->r22;
			double t13 = P_->r23;
			double t14 = P_->r31;
			double t15 = P_->r32;
			double t16 = P_->r33;
			G_->r11 = t8;
			G_->r12 = t9;
			G_->r13 = t10;
			G_->r21 = t11;
			G_->r22 = t12;
			G_->r23 = t13;
			G_->r31 = t14;
			G_->r32 = t15;
			G_->r33 = t16;
		}
		return;
	}
	double kx_ = (wx_ / w_);
	double ky_ = (wy_ / w_);
	double kz_ = (wz_ / w_);
	double c_ = cos(a_);
	double s_ = sin(a_);
	double q_ = (1.0 - c_);
	double vx_ = P_->r11;
	double vy_ = P_->r21;
	double vz_ = P_->r31;
	double kv_ = (((kx_ * vx_) + (ky_ * vy_)) + (kz_ * vz_));
	G_->r11 = (((vx_ * c_) + ((((ky_ * vz_) - (kz_ * vy_))) * s_)) + ((kx_ * kv_) * q_));
	G_->r21 = (((vy_ * c_) + ((((kz_ * vx_) - (kx_ * vz_))) * s_)) + ((ky_ * kv_) * q_));
	G_->r31 = (((vz_ * c_) + ((((kx_ * vy_) - (ky_ * vx_))) * s_)) + ((kz_ * kv_) * q_));
	{
		double t17 = P_->r12;
		double t18 = P_->r22;
		double t19 = P_->r32;
		vx_ = t17;
		vy_ = t18;
		vz_ = t19;
	}
	kv_ = (((kx_ * vx_) + (ky_ * vy_)) + (kz_ * vz_));
	G_->r12 = (((vx_ * c_) + ((((ky_ * vz_) - (kz_ * vy_))) * s_)) + ((kx_ * kv_) * q_));
	G_->r22 = (((vy_ * c_) + ((((kz_ * vx_) - (kx_ * vz_))) * s_)) + ((ky_ * kv_) * q_));
	G_->r32 = (((vz_ * c_) + ((((kx_ * vy_) - (ky_ * vx_))) * s_)) + ((kz_ * kv_) * q_));
	{
		double t20 = P_->r13;
		double t21 = P_->r23;
		double t22 = P_->r33;
		vx_ = t20;
		vy_ = t21;
		vz_ = t22;
	}
	kv_ = (((kx_ * vx_) + (ky_ * vy_)) + (kz_ * vz_));
	G_->r13 = (((vx_ * c_) + ((((ky_ * vz_) - (kz_ * vy_))) * s_)) + ((kx_ * kv_) * q_));
	G_->r23 = (((vy_ * c_) + ((((kz_ * vx_) - (kx_ * vz_))) * s_)) + ((ky_ * kv_) * q_));
	G_->r33 = (((vz_ * c_) + ((((kx_ * vy_) - (ky_ * vx_))) * s_)) + ((kz_ * kv_) * q_));
}

// core/collide.lua:919 collide.clipId
static double collide_clipId(Ctx *restrict X, double lab_, int64_t side_) {
	if ((lab_ < 100.0)) {
		{
			return ((double)((20 + (int64_t)((uint64_t)(10) * (uint64_t)(side_)))) + lab_);
		}
	}
	double s2_ = (lab_ - 100.0);
	if ((s2_ < (double)(side_))) {
		{
			return ((200.0 + (10.0 * s2_)) + (double)(side_));
		}
	}
	{
		return ((double)((200 + (int64_t)((uint64_t)(10) * (uint64_t)(side_)))) + s2_);
	}
}

// core/collide.lua:926 collide.prismPrism
static void collide_prismPrism(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	if (!(collide_prismAxis(X, A_, B_, margin_))) {
		return;
	}
	double best_ = X->collide_AX_BEST;
	int64_t bw_ = X->collide_AX_BW;
	int64_t bk_ = X->collide_AX_BK;
	int64_t bs_ = X->collide_AX_BS;
	int64_t ei_ = X->collide_AX_EI;
	int64_t ej_ = X->collide_AX_EJ;
	double ex_ = X->collide_AX_EX;
	double ey_ = X->collide_AX_EY;
	double ez_ = X->collide_AX_EZ;
	if ((((&X->collide_tune)->prismSweep > 0.0) && ((({ double t2 = (((ei_ > 0)) ? X->collide_AX_EB : NIL); !isnil(t2) ? t2 : best_; })) < 0.0))) {
		double dt_ = X->collide_dt;
		collide_swept(X, (&X->collide_GA), A_, dt_);
		collide_swept(X, (&X->collide_GB), B_, dt_);
		if (!(collide_prismAxis(X, (&X->collide_GA), (&X->collide_GB), margin_))) {
			return;
		}
		int endEdge_ = (X->collide_AX_EI > 0);
		if ((((({ double t6 = ((endEdge_ ? X->collide_AX_EB : NIL)); !isnil(t6) ? t6 : X->collide_AX_BEST; })) < 0.0) && ((((X->collide_AX_EI != ei_) || (X->collide_AX_EJ != ej_)) || ((!(endEdge_) && (((X->collide_AX_BW != bw_) || (X->collide_AX_BK != bk_))))))))) {
			double dx_ = (A_->x - B_->x);
			double dy_ = (A_->y - B_->y);
			double dz_ = (A_->z - B_->z);
			if (endEdge_) {
				{
					int64_t t7 = X->collide_AX_EI;
					int64_t t8 = X->collide_AX_EJ;
					ei_ = t7;
					ej_ = t8;
				}
				struct R_collide_pdir t9 = collide_pdir(X, A_, ei_);
				double ax_ = t9.v1;
				double ay_ = t9.v2;
				double az_ = t9.v3;
				struct R_collide_pdir t11 = collide_pdir(X, B_, ej_);
				double bx_ = t11.v1;
				double by_ = t11.v2;
				double bz_ = t11.v3;
				double lx_ = ((ay_ * bz_) - (az_ * by_));
				double ly_ = ((az_ * bx_) - (ax_ * bz_));
				double lz_ = ((ax_ * by_) - (ay_ * bx_));
				double l2_ = (((lx_ * lx_) + (ly_ * ly_)) + (lz_ * lz_));
				if ((l2_ <= 1e-12)) {
					return;
				}
				double il_ = (1.0 / sqrt(l2_));
				{
					double t13 = (lx_ * il_);
					double t14 = (ly_ * il_);
					double t15 = (lz_ * il_);
					lx_ = t13;
					ly_ = t14;
					lz_ = t15;
				}
				double d_ = (((dx_ * lx_) + (dy_ * ly_)) + (dz_ * lz_));
				if ((d_ < 0.0)) {
					{
						double t16 = -(lx_);
						double t17 = -(ly_);
						double t18 = -(lz_);
						double t19 = -(d_);
						lx_ = t16;
						ly_ = t17;
						lz_ = t18;
						d_ = t19;
					}
				}
				if ((((collide_pext(X, A_, lx_, ly_, lz_) + collide_pext(X, B_, lx_, ly_, lz_)) - d_) <= -(margin_))) {
					return;
				}
				{
					double t22 = lx_;
					double t23 = ly_;
					double t24 = lz_;
					ex_ = t22;
					ey_ = t23;
					ez_ = t24;
				}
			} else {
				{
					int64_t t25 = X->collide_AX_BW;
					int64_t t26 = X->collide_AX_BK;
					ei_ = 0;
					bw_ = t25;
					bk_ = t26;
				}
				Body *P_ = ({ Body *t27 = (((bw_ == 1)) ? A_ : NULL); (t27) != NULL ? t27 : B_; });
				struct R_collide_pdir t28 = collide_pdir(X, P_, bk_);
				double lx_1 = t28.v1;
				double ly_1 = t28.v2;
				double lz_1 = t28.v3;
				double d_1 = (((dx_ * lx_1) + (dy_ * ly_1)) + (dz_ * lz_1));
				if ((((collide_pext(X, A_, lx_1, ly_1, lz_1) + collide_pext(X, B_, lx_1, ly_1, lz_1)) - ((((d_1 < 0.0)) ? -(d_1) : d_1))) <= -(margin_))) {
					return;
				}
				if ((bw_ == 1)) {
					bs_ = (((d_1 < 0.0)) ? 1 : -(1));
				} else {
					bs_ = (((d_1 > 0.0)) ? 1 : -(1));
				}
			}
		}
	}
	if ((ei_ > 0)) {
		struct R_collide_suppEdge t32 = collide_suppEdge(X, A_, ei_, -(ex_), -(ey_), -(ez_));
		double pax_ = t32.v1;
		double pay_ = t32.v2;
		double paz_ = t32.v3;
		double ha_ = t32.v4;
		struct R_collide_suppEdge t34 = collide_suppEdge(X, B_, ej_, ex_, ey_, ez_);
		double pbx_ = t34.v1;
		double pby_ = t34.v2;
		double pbz_ = t34.v3;
		double hb_ = t34.v4;
		struct R_collide_pdir t36 = collide_pdir(X, A_, ei_);
		double dax_ = t36.v1;
		double day_ = t36.v2;
		double daz_ = t36.v3;
		struct R_collide_pdir t38 = collide_pdir(X, B_, ej_);
		double dbx_ = t38.v1;
		double dby_ = t38.v2;
		double dbz_ = t38.v3;
		double rx_ = (pax_ - pbx_);
		double ry_ = (pay_ - pby_);
		double rz_ = (paz_ - pbz_);
		double b_ = (((dax_ * dbx_) + (day_ * dby_)) + (daz_ * dbz_));
		double c_ = (((dax_ * rx_) + (day_ * ry_)) + (daz_ * rz_));
		double f_ = (((dbx_ * rx_) + (dby_ * ry_)) + (dbz_ * rz_));
		double den_ = (1.0 - (b_ * b_));
		double s_ = (((den_ > 1e-12)) ? (((((b_ * f_) - c_)) / den_)) : 0.0);
		if ((s_ < -(ha_))) {
			s_ = -(ha_);
		} else if ((s_ > ha_)) {
			s_ = ha_;
		}
		double t_ = (f_ + (s_ * b_));
		if ((t_ < -(hb_))) {
			t_ = -(hb_);
		} else if ((t_ > hb_)) {
			t_ = hb_;
		}
		s_ = ((t_ * b_) - c_);
		if ((s_ < -(ha_))) {
			s_ = -(ha_);
		} else if ((s_ > ha_)) {
			s_ = ha_;
		}
		double px_ = (pax_ + (dax_ * s_));
		double py_ = (pay_ + (day_ * s_));
		double pz_ = (paz_ + (daz_ * s_));
		double sep_ = ((((((px_ - pbx_) - (dbx_ * t_))) * ex_) + ((((py_ - pby_) - (dby_ * t_))) * ey_)) + ((((pz_ - pbz_) - (dbz_ * t_))) * ez_));
		X->collide_FEAT = (double)(((400 + (int64_t)((uint64_t)(5) * (uint64_t)(ei_))) + ej_));
		if ((sep_ < margin_)) {
			collide_add(X, A_, B_, px_, py_, pz_, ex_, ey_, ez_, sep_, 0);
		}
		return;
	}
	Body *R_ = A_;
	Body *I_ = B_;
	if ((bw_ == 2)) {
		{
			Body *t41 = B_;
			Body *t42 = A_;
			R_ = t41;
			I_ = t42;
		}
	}
	struct R_collide_pdir t43 = collide_pdir(X, R_, bk_);
	double nx_ = t43.v1;
	double ny_ = t43.v2;
	double nz_ = t43.v3;
	{
		double t45 = ((double)(bs_) * nx_);
		double t46 = ((double)(bs_) * ny_);
		double t47 = ((double)(bs_) * nz_);
		nx_ = t45;
		ny_ = t46;
		nz_ = t47;
	}
	int64_t nr_ = collide_refFace(X, R_, bk_, bs_);
	int64_t ni_ = collide_incFace(X, I_, nx_, ny_, nz_);
	int64_t fbase_ = (10000 + (int64_t)((uint64_t)(((((int64_t)((uint64_t)((((int64_t)((uint64_t)(2) * (uint64_t)(bk_)) + ((((bs_ > 0)) ? 1 : 0))))) * (uint64_t)(16)) + X->collide_INCF) + 2))) * (uint64_t)(1000)));
	double plane_ = (((X->collide_RFX[1] * nx_) + (X->collide_RFY[1] * ny_)) + (X->collide_RFZ[1] * nz_));
	double cx_ = 0.0;
	double cy_ = 0.0;
	double cz_ = 0.0;
	for (int64_t v_ = 1, e50 = nr_; v_ <= e50; v_++) {
		{
			double t51 = (cx_ + X->collide_RFX[IDX(v_, CAP_small)]);
			double t52 = (cy_ + X->collide_RFY[IDX(v_, CAP_small)]);
			double t53 = (cz_ + X->collide_RFZ[IDX(v_, CAP_small)]);
			cx_ = t51;
			cy_ = t52;
			cz_ = t53;
		}
	}
	{
		double t54 = (cx_ / (double)(nr_));
		double t55 = (cy_ / (double)(nr_));
		double t56 = (cz_ / (double)(nr_));
		cx_ = t54;
		cy_ = t55;
		cz_ = t56;
	}
	double *inX_ = X->collide_P1X;
	double *inY_ = X->collide_P1Y;
	double *inZ_ = X->collide_P1Z;
	double *outX_ = X->collide_P2X;
	double *outY_ = X->collide_P2Y;
	double *outZ_ = X->collide_P2Z;
	double *inI_ = X->collide_ID1;
	double *inL_ = X->collide_LB1;
	double *outI_ = X->collide_ID2;
	double *outL_ = X->collide_LB2;
	int64_t n_ = ni_;
	for (int64_t q_ = 1, e57 = n_; q_ <= e57; q_++) {
		{
			int64_t t58 = q_;
			int64_t t59 = q_;
			inI_[IDX(q_, CAP_small)] = (double)(t58);
			inL_[IDX(q_, CAP_small)] = (double)(t59);
		}
	}
	for (int64_t v_1 = 1, e60 = nr_; v_1 <= e60; v_1++) {
		double w_ = (double)((imod(v_1, nr_) + 1));
		double ux_ = (X->collide_RFX[IDX((int64_t)(w_), CAP_small)] - X->collide_RFX[IDX(v_1, CAP_small)]);
		double uy_ = (X->collide_RFY[IDX((int64_t)(w_), CAP_small)] - X->collide_RFY[IDX(v_1, CAP_small)]);
		double uz_ = (X->collide_RFZ[IDX((int64_t)(w_), CAP_small)] - X->collide_RFZ[IDX(v_1, CAP_small)]);
		double mx_ = ((uy_ * nz_) - (uz_ * ny_));
		double my_ = ((uz_ * nx_) - (ux_ * nz_));
		double mz_ = ((ux_ * ny_) - (uy_ * nx_));
		if (((((((cx_ - X->collide_RFX[IDX(v_1, CAP_small)])) * mx_) + (((cy_ - X->collide_RFY[IDX(v_1, CAP_small)])) * my_)) + (((cz_ - X->collide_RFZ[IDX(v_1, CAP_small)])) * mz_)) > 0.0)) {
			{
				double t61 = -(mx_);
				double t62 = -(my_);
				double t63 = -(mz_);
				mx_ = t61;
				my_ = t62;
				mz_ = t63;
			}
		}
		double off_ = (((X->collide_RFX[IDX(v_1, CAP_small)] * mx_) + (X->collide_RFY[IDX(v_1, CAP_small)] * my_)) + (X->collide_RFZ[IDX(v_1, CAP_small)] * mz_));
		int64_t m_ = 0;
		for (int64_t q_1 = 1, e64 = n_; q_1 <= e64; q_1++) {
			double r_ = (double)((imod(q_1, n_) + 1));
			double da_ = ((((inX_[IDX(q_1, CAP_small)] * mx_) + (inY_[IDX(q_1, CAP_small)] * my_)) + (inZ_[IDX(q_1, CAP_small)] * mz_)) - off_);
			double db_ = ((((inX_[IDX((int64_t)(r_), CAP_small)] * mx_) + (inY_[IDX((int64_t)(r_), CAP_small)] * my_)) + (inZ_[IDX((int64_t)(r_), CAP_small)] * mz_)) - off_);
			if ((da_ <= 0.0)) {
				m_ = (m_ + 1);
				{
					double t65 = inX_[IDX(q_1, CAP_small)];
					double t66 = inY_[IDX(q_1, CAP_small)];
					double t67 = inZ_[IDX(q_1, CAP_small)];
					outX_[IDX(m_, CAP_small)] = t65;
					outY_[IDX(m_, CAP_small)] = t66;
					outZ_[IDX(m_, CAP_small)] = t67;
				}
				{
					double t68 = inI_[IDX(q_1, CAP_small)];
					double t69 = inL_[IDX(q_1, CAP_small)];
					outI_[IDX(m_, CAP_small)] = t68;
					outL_[IDX(m_, CAP_small)] = t69;
				}
			}
			if (((((da_ < 0.0) && (db_ > 0.0))) || (((da_ > 0.0) && (db_ < 0.0))))) {
				double t_1 = (da_ / ((da_ - db_)));
				m_ = (m_ + 1);
				{
					double t70 = (inX_[IDX(q_1, CAP_small)] + (t_1 * ((inX_[IDX((int64_t)(r_), CAP_small)] - inX_[IDX(q_1, CAP_small)]))));
					double t71 = (inY_[IDX(q_1, CAP_small)] + (t_1 * ((inY_[IDX((int64_t)(r_), CAP_small)] - inY_[IDX(q_1, CAP_small)]))));
					double t72 = (inZ_[IDX(q_1, CAP_small)] + (t_1 * ((inZ_[IDX((int64_t)(r_), CAP_small)] - inZ_[IDX(q_1, CAP_small)]))));
					outX_[IDX(m_, CAP_small)] = t70;
					outY_[IDX(m_, CAP_small)] = t71;
					outZ_[IDX(m_, CAP_small)] = t72;
				}
				{
					double t74 = collide_clipId(X, inL_[IDX(q_1, CAP_small)], v_1);
					double t75 = (((da_ < 0.0)) ? (double)(((100 + v_1))) : inL_[IDX(q_1, CAP_small)]);
					outI_[IDX(m_, CAP_small)] = t74;
					outL_[IDX(m_, CAP_small)] = t75;
				}
			}
		}
		{
			double *t76 = outX_;
			double *t77 = outY_;
			double *t78 = outZ_;
			double *t79 = inX_;
			double *t80 = inY_;
			double *t81 = inZ_;
			inX_ = t76;
			inY_ = t77;
			inZ_ = t78;
			outX_ = t79;
			outY_ = t80;
			outZ_ = t81;
		}
		{
			double *t82 = outI_;
			double *t83 = outL_;
			double *t84 = inI_;
			double *t85 = inL_;
			inI_ = t82;
			inL_ = t83;
			outI_ = t84;
			outL_ = t85;
		}
		n_ = m_;
		if ((n_ == 0)) {
			return;
		}
	}
	for (int64_t q_2 = 1, e86 = n_; q_2 <= e86; q_2++) {
		int64_t r_1 = (((q_2 == 1)) ? n_ : ((q_2 - 1)));
		double ddx_ = (inX_[IDX(q_2, CAP_small)] - inX_[IDX(r_1, CAP_small)]);
		double ddy_ = (inY_[IDX(q_2, CAP_small)] - inY_[IDX(r_1, CAP_small)]);
		double ddz_ = (inZ_[IDX(q_2, CAP_small)] - inZ_[IDX(r_1, CAP_small)]);
		if (((n_ == 1) || ((((ddx_ * ddx_) + (ddy_ * ddy_)) + (ddz_ * ddz_)) > 1e-12))) {
			double sep_1 = ((((inX_[IDX(q_2, CAP_small)] * nx_) + (inY_[IDX(q_2, CAP_small)] * ny_)) + (inZ_[IDX(q_2, CAP_small)] * nz_)) - plane_);
			X->collide_FEAT = ((double)(fbase_) + inI_[IDX(q_2, CAP_small)]);
			if ((sep_1 < margin_)) {
				collide_add(X, I_, R_, inX_[IDX(q_2, CAP_small)], inY_[IDX(q_2, CAP_small)], inZ_[IDX(q_2, CAP_small)], nx_, ny_, nz_, sep_1, 0);
			}
		}
	}
}

// core/collide.lua:1059 collide.groundPrism
static void collide_groundPrism(Ctx *restrict X, Body *b_, double margin_) {
	collide_ring(X, b_);
	double hz_ = b_->hz;
	double r31_ = b_->r31;
	double r32_ = b_->r32;
	double r33_ = b_->r33;
	int64_t i_ = X->collide_n;
	for (int64_t e_ = 0, e2 = 1; e_ <= e2; e_++) {
		double z_ = (((e_ == 0)) ? -(hz_) : hz_);
		for (int64_t v_ = 1, e3 = 8; v_ <= e3; v_++) {
			double x_ = X->collide_RLX[IDX(v_, CAP_small)];
			double y_ = X->collide_RLY[IDX(v_, CAP_small)];
			double pz_ = (((b_->z + (r31_ * x_)) + (r32_ * y_)) + (r33_ * z_));
			if ((pz_ < margin_)) {
				i_ = (i_ + 1);
				{
					Body *t4 = b_;
					int64_t t5 = ((int64_t)((uint64_t)(e_) * (uint64_t)(8)) + v_);
					X->collide_A[IDX(i_, CAP_contacts)] = t4;
					X->collide_B[IDX(i_, CAP_contacts)] = NULL;
					X->collide_slot[IDX(i_, CAP_contacts)] = t5;
				}
				X->collide_px[IDX(i_, CAP_contacts)] = (((b_->x + (b_->r11 * x_)) + (b_->r12 * y_)) + (b_->r13 * z_));
				X->collide_py[IDX(i_, CAP_contacts)] = (((b_->y + (b_->r21 * x_)) + (b_->r22 * y_)) + (b_->r23 * z_));
				X->collide_pz[IDX(i_, CAP_contacts)] = pz_;
				{
					X->collide_nx[IDX(i_, CAP_contacts)] = 0.0;
					X->collide_ny[IDX(i_, CAP_contacts)] = 0.0;
					X->collide_nz[IDX(i_, CAP_contacts)] = 1.0;
				}
				X->collide_sep[IDX(i_, CAP_contacts)] = pz_;
			}
		}
	}
	X->collide_n = i_;
}

// core/collide.lua:1114 collide.sphereBox
static int collide_sphereBox(Ctx *restrict X, Body *A_, Body *B_, double cx_, double cy_, double cz_, double r_, double margin_) {
	if (!isnil(B_->sideRadius)) {
		double x_ = (cx_ - B_->x);
		double y_ = (cy_ - B_->y);
		double z_ = (cz_ - B_->z);
		double d_ = NIL;
		{
			struct R_piece_distance_339 t1 = piece_distance_339(X, B_, (((B_->r11 * x_) + (B_->r21 * y_)) + (B_->r31 * z_)), (((B_->r12 * x_) + (B_->r22 * y_)) + (B_->r32 * z_)), (((B_->r13 * x_) + (B_->r23 * y_)) + (B_->r33 * z_)));
			d_ = t1.v1;
			X->collide_SNX = t1.v2;
			X->collide_SNY = t1.v3;
			X->collide_SNZ = t1.v4;
		}
		if (((d_ - r_) >= margin_)) {
			{
				return 0;
			}
		}
		double nx_ = (((B_->r11 * X->collide_SNX) + (B_->r12 * X->collide_SNY)) + (B_->r13 * X->collide_SNZ));
		double ny_ = (((B_->r21 * X->collide_SNX) + (B_->r22 * X->collide_SNY)) + (B_->r23 * X->collide_SNZ));
		double nz_ = (((B_->r31 * X->collide_SNX) + (B_->r32 * X->collide_SNY)) + (B_->r33 * X->collide_SNZ));
		collide_add(X, A_, B_, (cx_ - (r_ * nx_)), (cy_ - (r_ * ny_)), (cz_ - (r_ * nz_)), nx_, ny_, nz_, (d_ - r_), 0);
		{
			return 1;
		}
	}
	double Bx_ = B_->x;
	double By_ = B_->y;
	double Bz_ = B_->z;
	double dx_ = (cx_ - Bx_);
	double dy_ = (cy_ - By_);
	double dz_ = (cz_ - Bz_);
	double r11_ = B_->r11;
	double r12_ = B_->r12;
	double r13_ = B_->r13;
	double r21_ = B_->r21;
	double r22_ = B_->r22;
	double r23_ = B_->r23;
	double r31_ = B_->r31;
	double r32_ = B_->r32;
	double r33_ = B_->r33;
	double lx_ = (((r11_ * dx_) + (r21_ * dy_)) + (r31_ * dz_));
	double ly_ = (((r12_ * dx_) + (r22_ * dy_)) + (r32_ * dz_));
	double lz_ = (((r13_ * dx_) + (r23_ * dy_)) + (r33_ * dz_));
	double br_ = (&X->collide_tune)->batonRound;
	if (A_->stat) {
		br_ = 0.0;
	}
	double hx_ = (B_->hx - br_);
	double hy_ = (B_->hy - br_);
	double hz_ = (B_->hz - br_);
	double qx_ = ({ double t4 = ((lx_ > hx_) ? hx_ : NIL); !isnil(t4) ? t4 : (((lx_ < -(hx_)) ? -(hx_) : lx_)); });
	double qy_ = ({ double t5 = ((ly_ > hy_) ? hy_ : NIL); !isnil(t5) ? t5 : (((ly_ < -(hy_)) ? -(hy_) : ly_)); });
	double qz_ = ({ double t6 = ((lz_ > hz_) ? hz_ : NIL); !isnil(t6) ? t6 : (((lz_ < -(hz_)) ? -(hz_) : lz_)); });
	double ex_ = (lx_ - qx_);
	double ey_ = (ly_ - qy_);
	double ez_ = (lz_ - qz_);
	double d2_ = (((ex_ * ex_) + (ey_ * ey_)) + (ez_ * ez_));
	double lnx_ = NIL;
	double lny_ = NIL;
	double lnz_ = NIL;
	double d_1 = NIL;
	if ((d2_ > 1e-14)) {
		d_1 = sqrt(d2_);
		{
			double t7 = (ex_ / d_1);
			double t8 = (ey_ / d_1);
			double t9 = (ez_ / d_1);
			lnx_ = t7;
			lny_ = t8;
			lnz_ = t9;
		}
	} else {
		double alx_ = lx_;
		double aly_ = ly_;
		double alz_ = lz_;
		if ((alx_ < 0.0)) {
			alx_ = -(alx_);
		}
		if ((aly_ < 0.0)) {
			aly_ = -(aly_);
		}
		if ((alz_ < 0.0)) {
			alz_ = -(alz_);
		}
		double px__ = (hx_ - alx_);
		double py__ = (hy_ - aly_);
		double pz__ = (hz_ - alz_);
		if (((px__ <= py__) && (px__ <= pz__))) {
			{
				int64_t t10 = (((lx_ >= 0.0)) ? 1 : -(1));
				double t11 = -(px__);
				lnx_ = (double)(t10);
				lny_ = 0.0;
				lnz_ = 0.0;
				d_1 = t11;
			}
		} else if ((py__ <= pz__)) {
			{
				int64_t t12 = (((ly_ >= 0.0)) ? 1 : -(1));
				double t13 = -(py__);
				lnx_ = 0.0;
				lny_ = (double)(t12);
				lnz_ = 0.0;
				d_1 = t13;
			}
		} else {
			{
				int64_t t14 = (((lz_ >= 0.0)) ? 1 : -(1));
				double t15 = -(pz__);
				lnx_ = 0.0;
				lny_ = 0.0;
				lnz_ = (double)(t14);
				d_1 = t15;
			}
		}
	}
	double sep_ = ((d_1 - r_) - br_);
	{
		double t16 = lnx_;
		double t17 = lny_;
		double t18 = lnz_;
		X->collide_SNX = t16;
		X->collide_SNY = t17;
		X->collide_SNZ = t18;
	}
	if ((sep_ < margin_)) {
		double nx_1 = (((r11_ * lnx_) + (r12_ * lny_)) + (r13_ * lnz_));
		double ny_1 = (((r21_ * lnx_) + (r22_ * lny_)) + (r23_ * lnz_));
		double nz_1 = (((r31_ * lnx_) + (r32_ * lny_)) + (r33_ * lnz_));
		int64_t i_ = (X->collide_n + 1);
		X->collide_n = i_;
		{
			Body *t19 = A_;
			Body *t20 = B_;
			X->collide_A[IDX(i_, CAP_contacts)] = t19;
			X->collide_B[IDX(i_, CAP_contacts)] = t20;
			X->collide_slot[IDX(i_, CAP_contacts)] = 0;
		}
		X->collide_feat[IDX(i_, CAP_contacts)] = (int64_t)(X->collide_FEAT);
		{
			double t21 = (cx_ - (nx_1 * r_));
			double t22 = (cy_ - (ny_1 * r_));
			double t23 = (cz_ - (nz_1 * r_));
			X->collide_px[IDX(i_, CAP_contacts)] = t21;
			X->collide_py[IDX(i_, CAP_contacts)] = t22;
			X->collide_pz[IDX(i_, CAP_contacts)] = t23;
		}
		{
			double t24 = nx_1;
			double t25 = ny_1;
			double t26 = nz_1;
			X->collide_nx[IDX(i_, CAP_contacts)] = t24;
			X->collide_ny[IDX(i_, CAP_contacts)] = t25;
			X->collide_nz[IDX(i_, CAP_contacts)] = t26;
		}
		X->collide_sep[IDX(i_, CAP_contacts)] = sep_;
		{
			return 1;
		}
	}
	{
		return 0;
	}
}

// core/collide.lua:1182 collide.keepDeeper
static void collide_keepDeeper(Ctx *restrict X, int64_t mid_) {
	int64_t j_ = X->collide_n;
	if ((X->collide_sep[IDX(j_, CAP_contacts)] < X->collide_sep[IDX(mid_, CAP_contacts)])) {
		{
			Body *t1 = X->collide_A[IDX(j_, CAP_contacts)];
			Body *t2 = X->collide_B[IDX(j_, CAP_contacts)];
			int64_t t3 = X->collide_slot[IDX(j_, CAP_contacts)];
			X->collide_A[IDX(mid_, CAP_contacts)] = t1;
			X->collide_B[IDX(mid_, CAP_contacts)] = t2;
			X->collide_slot[IDX(mid_, CAP_contacts)] = t3;
		}
		X->collide_feat[IDX(mid_, CAP_contacts)] = X->collide_feat[IDX(j_, CAP_contacts)];
		{
			double t4 = X->collide_px[IDX(j_, CAP_contacts)];
			double t5 = X->collide_py[IDX(j_, CAP_contacts)];
			double t6 = X->collide_pz[IDX(j_, CAP_contacts)];
			X->collide_px[IDX(mid_, CAP_contacts)] = t4;
			X->collide_py[IDX(mid_, CAP_contacts)] = t5;
			X->collide_pz[IDX(mid_, CAP_contacts)] = t6;
		}
		{
			double t7 = X->collide_nx[IDX(j_, CAP_contacts)];
			double t8 = X->collide_ny[IDX(j_, CAP_contacts)];
			double t9 = X->collide_nz[IDX(j_, CAP_contacts)];
			X->collide_nx[IDX(mid_, CAP_contacts)] = t7;
			X->collide_ny[IDX(mid_, CAP_contacts)] = t8;
			X->collide_nz[IDX(mid_, CAP_contacts)] = t9;
		}
		X->collide_sep[IDX(mid_, CAP_contacts)] = X->collide_sep[IDX(j_, CAP_contacts)];
	}
	X->collide_n = (j_ - 1);
}

// core/collide.lua:1197 collide.crossesSlab
static int collide_crossesSlab(Ctx *restrict X, double p_, double u_, double half_) {
	{
		return ((((p_ <= half_) || ((p_ + u_) <= half_))) && (((p_ >= -(half_)) || ((p_ + u_) >= -(half_)))));
	}
}

// core/collide.lua:1212 collide.capsuleBox
static int collide_capsuleBox(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	if ((((({ double t1 = A_->rim; !isnil(t1) ? t1 : 0.0; })) > 0.0) && !(X->collide_INCORE))) {
		{
			return collide_capsuleRim(X, A_, B_, margin_);
		}
	}
	double hl_ = A_->hl;
	double r_ = A_->r;
	if (!isnil((X->collide_INCORE ? B_->sideRadius : NIL))) {
		hl_ = A_->ec;
	}
	double ax_ = (A_->r13 * hl_);
	double ay_ = (A_->r23 * hl_);
	double az_ = (A_->r33 * hl_);
	double x1_ = (A_->x - ax_);
	double y1_ = (A_->y - ay_);
	double z1_ = (A_->z - az_);
	double x2_ = (A_->x + ax_);
	double y2_ = (A_->y + ay_);
	double z2_ = (A_->z + az_);
	double r11_ = B_->r11;
	double r12_ = B_->r12;
	double r13_ = B_->r13;
	double r21_ = B_->r21;
	double r22_ = B_->r22;
	double r23_ = B_->r23;
	double r31_ = B_->r31;
	double r32_ = B_->r32;
	double r33_ = B_->r33;
	double dx_ = (x1_ - B_->x);
	double dy_ = (y1_ - B_->y);
	double dz_ = (z1_ - B_->z);
	double p1x_ = (((r11_ * dx_) + (r21_ * dy_)) + (r31_ * dz_));
	double p1y_ = (((r12_ * dx_) + (r22_ * dy_)) + (r32_ * dz_));
	double p1z_ = (((r13_ * dx_) + (r23_ * dy_)) + (r33_ * dz_));
	{
		double t3 = (x2_ - B_->x);
		double t4 = (y2_ - B_->y);
		double t5 = (z2_ - B_->z);
		dx_ = t3;
		dy_ = t4;
		dz_ = t5;
	}
	double ux_ = ((((r11_ * dx_) + (r21_ * dy_)) + (r31_ * dz_)) - p1x_);
	double uy_ = ((((r12_ * dx_) + (r22_ * dy_)) + (r32_ * dz_)) - p1y_);
	double uz_ = ((((r13_ * dx_) + (r23_ * dy_)) + (r33_ * dz_)) - p1z_);
	double uu_ = (((ux_ * ux_) + (uy_ * uy_)) + (uz_ * uz_));
	double br_ = (&X->collide_tune)->batonRound;
	if (A_->stat) {
		br_ = 0.0;
	}
	double hx_ = (B_->hx - br_);
	double hy_ = (B_->hy - br_);
	double hz_ = (B_->hz - br_);
	double t_ = NIL;
	if (!isnil(B_->sideRadius)) {
		{
			double t6 = (B_->hx - B_->sideRadius);
			double t7 = (B_->hy - B_->sideRadius);
			double t8 = (B_->hz - B_->endRadius);
			hx_ = t6;
			hy_ = t7;
			hz_ = t8;
		}
		t_ = piece_nearest(X, B_, p1x_, p1y_, p1z_, ux_, uy_, uz_, 0.0, 1.0, 0).v1;
	} else {
		t_ = (-(((((p1x_ * ux_) + (p1y_ * uy_)) + (p1z_ * uz_)))) / uu_);
		if ((t_ < 0.0)) {
			t_ = 0.0;
		} else if ((t_ > 1.0)) {
			t_ = 1.0;
		}
		for (int64_t __ = 1, e10 = 6; __ <= e10; __++) {
			double sx_ = (p1x_ + (ux_ * t_));
			double sy_ = (p1y_ + (uy_ * t_));
			double sz_ = (p1z_ + (uz_ * t_));
			double qx_ = ({ double t11 = ((sx_ > hx_) ? hx_ : NIL); !isnil(t11) ? t11 : (((sx_ < -(hx_)) ? -(hx_) : sx_)); });
			double qy_ = ({ double t12 = ((sy_ > hy_) ? hy_ : NIL); !isnil(t12) ? t12 : (((sy_ < -(hy_)) ? -(hy_) : sy_)); });
			double qz_ = ({ double t13 = ((sz_ > hz_) ? hz_ : NIL); !isnil(t13) ? t13 : (((sz_ < -(hz_)) ? -(hz_) : sz_)); });
			double nt_ = (((((((qx_ - p1x_)) * ux_) + (((qy_ - p1y_)) * uy_)) + (((qz_ - p1z_)) * uz_))) / uu_);
			if ((nt_ < 0.0)) {
				nt_ = 0.0;
			} else if ((nt_ > 1.0)) {
				nt_ = 1.0;
			}
			double dt__ = (nt_ - t_);
			if (((dt__ < 1e-4) && (dt__ > -(1e-4)))) {
				t_ = nt_;
				break;
			}
			t_ = nt_;
		}
		double sx_1 = (p1x_ + (ux_ * t_));
		double sy_1 = (p1y_ + (uy_ * t_));
		double sz_1 = (p1z_ + (uz_ * t_));
		double qx_1 = ({ double t14 = ((sx_1 > hx_) ? hx_ : NIL); !isnil(t14) ? t14 : (((sx_1 < -(hx_)) ? -(hx_) : sx_1)); });
		double qy_1 = ({ double t15 = ((sy_1 > hy_) ? hy_ : NIL); !isnil(t15) ? t15 : (((sy_1 < -(hy_)) ? -(hy_) : sy_1)); });
		double qz_1 = ({ double t16 = ((sz_1 > hz_) ? hz_ : NIL); !isnil(t16) ? t16 : (((sz_1 < -(hz_)) ? -(hz_) : sz_1)); });
		double best_ = (((((sx_1 - qx_1)) * ((sx_1 - qx_1))) + (((sy_1 - qy_1)) * ((sy_1 - qy_1)))) + (((sz_1 - qz_1)) * ((sz_1 - qz_1))));
		if ((t_ > 0.0)) {
			qx_1 = ({ double t17 = ((p1x_ > hx_) ? hx_ : NIL); !isnil(t17) ? t17 : (((p1x_ < -(hx_)) ? -(hx_) : p1x_)); });
			qy_1 = ({ double t18 = ((p1y_ > hy_) ? hy_ : NIL); !isnil(t18) ? t18 : (((p1y_ < -(hy_)) ? -(hy_) : p1y_)); });
			qz_1 = ({ double t19 = ((p1z_ > hz_) ? hz_ : NIL); !isnil(t19) ? t19 : (((p1z_ < -(hz_)) ? -(hz_) : p1z_)); });
			double d2_ = (((((p1x_ - qx_1)) * ((p1x_ - qx_1))) + (((p1y_ - qy_1)) * ((p1y_ - qy_1)))) + (((p1z_ - qz_1)) * ((p1z_ - qz_1))));
			if ((d2_ < best_)) {
				{
					double t20 = d2_;
					best_ = t20;
					t_ = 0.0;
				}
			}
		}
		if ((t_ < 1.0)) {
			{
				double t21 = (p1x_ + ux_);
				double t22 = (p1y_ + uy_);
				double t23 = (p1z_ + uz_);
				sx_1 = t21;
				sy_1 = t22;
				sz_1 = t23;
			}
			qx_1 = ({ double t24 = ((sx_1 > hx_) ? hx_ : NIL); !isnil(t24) ? t24 : (((sx_1 < -(hx_)) ? -(hx_) : sx_1)); });
			qy_1 = ({ double t25 = ((sy_1 > hy_) ? hy_ : NIL); !isnil(t25) ? t25 : (((sy_1 < -(hy_)) ? -(hy_) : sy_1)); });
			qz_1 = ({ double t26 = ((sz_1 > hz_) ? hz_ : NIL); !isnil(t26) ? t26 : (((sz_1 < -(hz_)) ? -(hz_) : sz_1)); });
			if (((((((sx_1 - qx_1)) * ((sx_1 - qx_1))) + (((sy_1 - qy_1)) * ((sy_1 - qy_1)))) + (((sz_1 - qz_1)) * ((sz_1 - qz_1)))) < best_)) {
				t_ = 1.0;
			}
		}
	}
	X->collide_FEAT = 1.0;
	int hitMid_ = collide_sphereBox(X, A_, B_, (x1_ + ((2.0 * ax_) * t_)), (y1_ + ((2.0 * ay_) * t_)), (z1_ + ((2.0 * az_) * t_)), r_, margin_);
	int64_t mid_ = X->collide_n;
	double span_ = ((!isnil(B_->sideRadius) && hitMid_) ? ((margin_ - X->collide_sep[IDX(mid_, CAP_contacts)])) : NIL);
	double lo_ = 0.0;
	double hi_ = 1.0;
	if (((X->collide_SNX == 0.0) || (((!isnil(span_) && (((2.0 * hx_) * fabs(X->collide_SNX)) <= span_)) && collide_crossesSlab(X, p1x_, ux_, hx_))))) {
		double e_ = hx_;
		if (((ux_ > 1e-12) || (ux_ < -(1e-12)))) {
			double ta_ = (((-(e_) - p1x_)) / ux_);
			double tb_ = (((e_ - p1x_)) / ux_);
			if ((ta_ > tb_)) {
				{
					double t29 = tb_;
					double t30 = ta_;
					ta_ = t29;
					tb_ = t30;
				}
			}
			if ((ta_ > lo_)) {
				lo_ = ta_;
			}
			if ((tb_ < hi_)) {
				hi_ = tb_;
			}
		}
	}
	if (((X->collide_SNY == 0.0) || (((!isnil(span_) && (((2.0 * hy_) * fabs(X->collide_SNY)) <= span_)) && collide_crossesSlab(X, p1y_, uy_, hy_))))) {
		double e_1 = hy_;
		if (((uy_ > 1e-12) || (uy_ < -(1e-12)))) {
			double ta_1 = (((-(e_1) - p1y_)) / uy_);
			double tb_1 = (((e_1 - p1y_)) / uy_);
			if ((ta_1 > tb_1)) {
				{
					double t32 = tb_1;
					double t33 = ta_1;
					ta_1 = t32;
					tb_1 = t33;
				}
			}
			if ((ta_1 > lo_)) {
				lo_ = ta_1;
			}
			if ((tb_1 < hi_)) {
				hi_ = tb_1;
			}
		}
	}
	if (((X->collide_SNZ == 0.0) || (((!isnil(span_) && (((2.0 * hz_) * fabs(X->collide_SNZ)) <= span_)) && collide_crossesSlab(X, p1z_, uz_, hz_))))) {
		double e_2 = hz_;
		if (((uz_ > 1e-12) || (uz_ < -(1e-12)))) {
			double ta_2 = (((-(e_2) - p1z_)) / uz_);
			double tb_2 = (((e_2 - p1z_)) / uz_);
			if ((ta_2 > tb_2)) {
				{
					double t35 = tb_2;
					double t36 = ta_2;
					ta_2 = t35;
					tb_2 = t36;
				}
			}
			if ((ta_2 > lo_)) {
				lo_ = ta_2;
			}
			if ((tb_2 < hi_)) {
				hi_ = tb_2;
			}
		}
	}
	int64_t ends_ = 0;
	X->collide_FEAT = 2.0;
	if ((lo_ < t_)) {
		if (((lo_ < (t_ - (0.04))) || !(hitMid_))) {
			if (collide_sphereBox(X, A_, B_, (x1_ + ((2.0 * ax_) * lo_)), (y1_ + ((2.0 * ay_) * lo_)), (z1_ + ((2.0 * az_) * lo_)), r_, margin_)) {
				ends_ = (ends_ + 1);
			}
		} else if (collide_sphereBox(X, A_, B_, (x1_ + ((2.0 * ax_) * lo_)), (y1_ + ((2.0 * ay_) * lo_)), (z1_ + ((2.0 * az_) * lo_)), r_, margin_)) {
			collide_keepDeeper(X, mid_);
		}
	}
	X->collide_FEAT = 3.0;
	if ((hi_ > t_)) {
		if (((hi_ > (t_ + (0.04))) || !(hitMid_))) {
			if (collide_sphereBox(X, A_, B_, (x1_ + ((2.0 * ax_) * hi_)), (y1_ + ((2.0 * ay_) * hi_)), (z1_ + ((2.0 * az_) * hi_)), r_, margin_)) {
				ends_ = (ends_ + 1);
			}
		} else if (collide_sphereBox(X, A_, B_, (x1_ + ((2.0 * ax_) * hi_)), (y1_ + ((2.0 * ay_) * hi_)), (z1_ + ((2.0 * az_) * hi_)), r_, margin_)) {
			collide_keepDeeper(X, mid_);
		}
	}
	if (((ends_ == 2) && hitMid_)) {
		int64_t j_ = X->collide_n;
		double s1_ = X->collide_sep[IDX((j_ - 1), CAP_contacts)];
		double s2_ = X->collide_sep[IDX(j_, CAP_contacts)];
		double sm_ = X->collide_sep[IDX(mid_, CAP_contacts)];
		if ((s2_ < s1_)) {
			s1_ = s2_;
		}
		if ((sm_ >= (s1_ - (0.0002)))) {
			{
				Body *t43 = X->collide_A[IDX(j_, CAP_contacts)];
				Body *t44 = X->collide_B[IDX(j_, CAP_contacts)];
				int64_t t45 = X->collide_slot[IDX(j_, CAP_contacts)];
				X->collide_A[IDX(mid_, CAP_contacts)] = t43;
				X->collide_B[IDX(mid_, CAP_contacts)] = t44;
				X->collide_slot[IDX(mid_, CAP_contacts)] = t45;
			}
			X->collide_feat[IDX(mid_, CAP_contacts)] = X->collide_feat[IDX(j_, CAP_contacts)];
			{
				double t46 = X->collide_px[IDX(j_, CAP_contacts)];
				double t47 = X->collide_py[IDX(j_, CAP_contacts)];
				double t48 = X->collide_pz[IDX(j_, CAP_contacts)];
				X->collide_px[IDX(mid_, CAP_contacts)] = t46;
				X->collide_py[IDX(mid_, CAP_contacts)] = t47;
				X->collide_pz[IDX(mid_, CAP_contacts)] = t48;
			}
			{
				double t49 = X->collide_nx[IDX(j_, CAP_contacts)];
				double t50 = X->collide_ny[IDX(j_, CAP_contacts)];
				double t51 = X->collide_nz[IDX(j_, CAP_contacts)];
				X->collide_nx[IDX(mid_, CAP_contacts)] = t49;
				X->collide_ny[IDX(mid_, CAP_contacts)] = t50;
				X->collide_nz[IDX(mid_, CAP_contacts)] = t51;
			}
			X->collide_sep[IDX(mid_, CAP_contacts)] = X->collide_sep[IDX(j_, CAP_contacts)];
			X->collide_n = (j_ - 1);
		}
	}
	{
		return (hitMid_ || (ends_ > 0));
	}
}

// core/collide.lua:1375 collide.capsuleCapsule
static int collide_capsuleCapsule(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	if ((((({ double t1 = A_->rim; !isnil(t1) ? t1 : 0.0; })) > 0.0) || ((({ double t2 = B_->rim; !isnil(t2) ? t2 : 0.0; })) > 0.0))) {
		{
			return collide_capsuleCapsuleRim(X, A_, B_, margin_);
		}
	}
	double ax_ = (A_->r13 * A_->hl);
	double ay_ = (A_->r23 * A_->hl);
	double az_ = (A_->r33 * A_->hl);
	double bx_ = (B_->r13 * B_->hl);
	double by_ = (B_->r23 * B_->hl);
	double bz_ = (B_->r33 * B_->hl);
	double p1x_ = (A_->x - ax_);
	double p1y_ = (A_->y - ay_);
	double p1z_ = (A_->z - az_);
	double p2x_ = (B_->x - bx_);
	double p2y_ = (B_->y - by_);
	double p2z_ = (B_->z - bz_);
	double d1x_ = (2.0 * ax_);
	double d1y_ = (2.0 * ay_);
	double d1z_ = (2.0 * az_);
	double d2x_ = (2.0 * bx_);
	double d2y_ = (2.0 * by_);
	double d2z_ = (2.0 * bz_);
	double rx_ = (p1x_ - p2x_);
	double ry_ = (p1y_ - p2y_);
	double rz_ = (p1z_ - p2z_);
	double a_ = (((d1x_ * d1x_) + (d1y_ * d1y_)) + (d1z_ * d1z_));
	double e_ = (((d2x_ * d2x_) + (d2y_ * d2y_)) + (d2z_ * d2z_));
	double f_ = (((d2x_ * rx_) + (d2y_ * ry_)) + (d2z_ * rz_));
	double c_ = (((d1x_ * rx_) + (d1y_ * ry_)) + (d1z_ * rz_));
	double b_ = (((d1x_ * d2x_) + (d1y_ * d2y_)) + (d1z_ * d2z_));
	double den_ = ((a_ * e_) - (b_ * b_));
	double s_ = 0.0;
	if ((den_ > 1e-12)) {
		s_ = ((((b_ * f_) - (c_ * e_))) / den_);
		if ((s_ < 0.0)) {
			s_ = 0.0;
		} else if ((s_ > 1.0)) {
			s_ = 1.0;
		}
	}
	double t_ = ((((b_ * s_) + f_)) / e_);
	if ((t_ < 0.0)) {
		t_ = 0.0;
		s_ = (-(c_) / a_);
		if ((s_ < 0.0)) {
			s_ = 0.0;
		} else if ((s_ > 1.0)) {
			s_ = 1.0;
		}
	} else if ((t_ > 1.0)) {
		t_ = 1.0;
		s_ = (((b_ - c_)) / a_);
		if ((s_ < 0.0)) {
			s_ = 0.0;
		} else if ((s_ > 1.0)) {
			s_ = 1.0;
		}
	}
	double cax_ = (p1x_ + (d1x_ * s_));
	double cay_ = (p1y_ + (d1y_ * s_));
	double caz_ = (p1z_ + (d1z_ * s_));
	double cbx_ = (p2x_ + (d2x_ * t_));
	double cby_ = (p2y_ + (d2y_ * t_));
	double cbz_ = (p2z_ + (d2z_ * t_));
	double nx_ = (cax_ - cbx_);
	double ny_ = (cay_ - cby_);
	double nz_ = (caz_ - cbz_);
	double d_ = sqrt((((nx_ * nx_) + (ny_ * ny_)) + (nz_ * nz_)));
	if ((d_ < 1e-9)) {
		{
			nx_ = 0.0;
			ny_ = 0.0;
			nz_ = 1.0;
			d_ = 0.0;
		}
	} else {
		{
			double t4 = (nx_ / d_);
			double t5 = (ny_ / d_);
			double t6 = (nz_ / d_);
			nx_ = t4;
			ny_ = t5;
			nz_ = t6;
		}
	}
	double sep_ = ((d_ - A_->r) - B_->r);
	if ((sep_ < margin_)) {
		X->collide_FEAT = 1.0;
		collide_add(X, A_, B_, (cax_ - (nx_ * A_->r)), (cay_ - (ny_ * A_->r)), (caz_ - (nz_ * A_->r)), nx_, ny_, nz_, sep_, 0);
		{
			return 1;
		}
	}
	{
		return 0;
	}
}

// core/collide.lua:1469 collide.rimDirs
static struct R_collide_rimDirs collide_rimDirs(Ctx *restrict X, Body *b_, double ux_, double uy_, double uz_, double nx_, double ny_, double nz_, Body *box_) {
	double k_ = (((nx_ * ux_) + (ny_ * uy_)) + (nz_ * uz_));
	double dx_ = ((k_ * ux_) - nx_);
	double dy_ = ((k_ * uy_) - ny_);
	double dz_ = ((k_ * uz_) - nz_);
	double l2_ = (((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_));
	if (((&X->body_tune)->rounded > 0.0)) {
		if ((l2_ < 1e-18)) {
			if (!isnil(((box_) != NULL ? box_->sideRadius : NIL))) {
				double x_ = box_->r11;
				double y_ = box_->r21;
				double z_ = box_->r31;
				k_ = (((x_ * ux_) + (y_ * uy_)) + (z_ * uz_));
				if ((fabs(k_) > 0.9)) {
					{
						double t1 = box_->r12;
						double t2 = box_->r22;
						double t3 = box_->r32;
						x_ = t1;
						y_ = t2;
						z_ = t3;
					}
					k_ = (((x_ * ux_) + (y_ * uy_)) + (z_ * uz_));
				}
				{
					double t4 = (x_ - (k_ * ux_));
					double t5 = (y_ - (k_ * uy_));
					double t6 = (z_ - (k_ * uz_));
					dx_ = t4;
					dy_ = t5;
					dz_ = t6;
				}
			} else if ((fabs(uz_) < 0.9)) {
				{
					double t7 = uy_;
					double t8 = -(ux_);
					dx_ = t7;
					dy_ = t8;
					dz_ = 0.0;
				}
			} else {
				{
					double t9 = (1.0 - (ux_ * ux_));
					double t10 = (-(ux_) * uy_);
					double t11 = (-(ux_) * uz_);
					dx_ = t9;
					dy_ = t10;
					dz_ = t11;
				}
			}
			l2_ = (((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_));
		}
	} else if ((l2_ < ((0.087) * (0.087)))) {
		double fx_ = b_->r11;
		double fy_ = b_->r21;
		double fz_ = b_->r31;
		k_ = (((fx_ * ux_) + (fy_ * uy_)) + (fz_ * uz_));
		{
			double t12 = (fx_ - (k_ * ux_));
			double t13 = (fy_ - (k_ * uy_));
			double t14 = (fz_ - (k_ * uz_));
			dx_ = t12;
			dy_ = t13;
			dz_ = t14;
		}
		l2_ = (((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_));
		if ((l2_ < 1e-6)) {
			{
				double t15 = b_->r12;
				double t16 = b_->r22;
				double t17 = b_->r32;
				fx_ = t15;
				fy_ = t16;
				fz_ = t17;
			}
			k_ = (((fx_ * ux_) + (fy_ * uy_)) + (fz_ * uz_));
			{
				double t18 = (fx_ - (k_ * ux_));
				double t19 = (fy_ - (k_ * uy_));
				double t20 = (fz_ - (k_ * uz_));
				dx_ = t18;
				dy_ = t19;
				dz_ = t20;
			}
			l2_ = (((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_));
		}
	}
	double il_ = (1.0 / sqrt(l2_));
	{
		double t21 = (dx_ * il_);
		double t22 = (dy_ * il_);
		double t23 = (dz_ * il_);
		dx_ = t21;
		dy_ = t22;
		dz_ = t23;
	}
	{
		return (struct R_collide_rimDirs){ dx_, dy_, dz_, ((uy_ * dz_) - (uz_ * dy_)), ((uz_ * dx_) - (ux_ * dz_)), ((ux_ * dy_) - (uy_ * dx_)) };
	}
}

// core/collide.lua:1518 collide.rimShift
static double collide_rimShift(Ctx *restrict X, Body *b_, double dx_, double dy_, double dz_, double ex_, double ey_, double ez_) {
	double x_ = b_->rimDX;
	double y_ = b_->rimDY;
	double z_ = b_->rimDZ;
	if (!(!isnil(x_))) {
		{
			return 0.0;
		}
	}
	int64_t n_ = b_->rimN;
	double shift_ = b_->rimShift;
	double d_ = (((x_ * dx_) + (y_ * dy_)) + (z_ * dz_));
	if ((d_ >= (n_ == 4 ? X->collide_halfSector_4 : X->collide_halfSector_8))) {
		{
			return shift_;
		}
	}
	double e_ = (((x_ * ex_) + (y_ * ey_)) + (z_ * ez_));
	double *rc_ = (n_ == 4 ? X->collide_RIMC_4 : X->collide_RIMC_8);
	double *rs_ = (n_ == 4 ? X->collide_RIMS_4 : X->collide_RIMS_8);
	double best_ = d_;
	int64_t nearest_ = 0;
	for (int64_t k_ = 1, e1 = (n_ - 1); k_ <= e1; k_++) {
		double dot_ = ((d_ * rc_[(k_ + 1)]) + (e_ * rs_[(k_ + 1)]));
		if ((dot_ > best_)) {
			{
				double t2 = dot_;
				int64_t t3 = k_;
				best_ = t2;
				nearest_ = t3;
			}
		}
	}
	{
		return dmod(((shift_ - (double)(nearest_))), (double)(n_));
	}
}

// core/collide.lua:1536 collide.groundRim
static void collide_groundRim(Ctx *restrict X, Body *b_, double margin_, int track_) {
	double ux_ = b_->r13;
	double uy_ = b_->r23;
	double uz_ = b_->r33;
	double ec_ = b_->ec;
	double rc_ = b_->rc;
	double rho_ = b_->rim;
	double q_ = (1.0 - (uz_ * uz_));
	if ((q_ < 0.0)) {
		q_ = 0.0;
	}
	q_ = sqrt(q_);
	double zc_ = b_->z;
	double dzc_ = (ec_ * uz_);
	if ((dzc_ < 0.0)) {
		dzc_ = -(dzc_);
	}
	if (((((zc_ - dzc_) - (rc_ * q_)) - rho_) >= margin_)) {
		if (!isnil((track_ ? b_->rimDX : NIL))) {
			{
				b_->rimDX = NIL;
				b_->rimDY = NIL;
				b_->rimDZ = NIL;
				b_->rimShift = NIL;
			}
		}
		return;
	}
	struct R_collide_rimDirs t1 = collide_rimDirs(X, b_, ux_, uy_, uz_, 0.0, 0.0, 1.0, NULL);
	double dx_ = t1.v1;
	double dy_ = t1.v2;
	double dz_ = t1.v3;
	double ex_ = t1.v4;
	double ey_ = t1.v5;
	double ez_ = t1.v6;
	int64_t N_ = b_->rimN;
	double *RC_ = (N_ == 4 ? X->collide_RIMC_4 : X->collide_RIMC_8);
	double *RS_ = (N_ == 4 ? X->collide_RIMS_4 : X->collide_RIMS_8);
	double shift_ = 0.0;
	if ((track_ && ((&X->body_tune)->rounded > 0.0))) {
		shift_ = collide_rimShift(X, b_, dx_, dy_, dz_, ex_, ey_, ez_);
		{
			double t4 = dx_;
			double t5 = dy_;
			double t6 = dz_;
			double t7 = shift_;
			b_->rimDX = t4;
			b_->rimDY = t5;
			b_->rimDZ = t6;
			b_->rimShift = t7;
		}
	}
	int64_t i_ = X->collide_n;
	for (int64_t a_ = -(1), e8 = 1; a_ <= e8; a_ += 2) {
		double cx_ = (b_->x + (((double)(a_) * ec_) * ux_));
		double cy_ = (b_->y + (((double)(a_) * ec_) * uy_));
		double cz_ = (b_->z + (((double)(a_) * ec_) * uz_));
		if ((((cz_ - (rc_ * q_)) - rho_) < margin_)) {
			int64_t s0_ = (((a_ < 0)) ? 1 : 2);
			int64_t s1_ = (((a_ < 0)) ? 2 : ((N_ + 1)));
			double m2_ = margin_;
			for (int64_t k_ = 0, e9 = (N_ - 1); k_ <= e9; k_++) {
				double c_ = RC_[(k_ + 1)];
				double s_ = RS_[(k_ + 1)];
				double px_ = ((c_ * dx_) + (s_ * ex_));
				double py_ = ((c_ * dy_) + (s_ * ey_));
				double pz_ = ((c_ * dz_) + (s_ * ez_));
				double z_ = ((cz_ + (rc_ * pz_)) - rho_);
				if ((k_ == 0)) {
					m2_ = (z_ + ((0.7) * rc_));
					if ((m2_ > margin_)) {
						m2_ = margin_;
					}
				}
				if ((z_ < m2_)) {
					i_ = (i_ + 1);
					double slot_ = ((shift_ == 0.0) ? (double)(k_) : dmod((((double)(k_) + shift_)), (double)(N_)));
					{
						Body *t10 = b_;
						double t11 = (((slot_ == 0.0)) ? (double)(s0_) : (((double)(s1_) + slot_)));
						X->collide_A[IDX(i_, CAP_contacts)] = t10;
						X->collide_B[IDX(i_, CAP_contacts)] = NULL;
						X->collide_slot[IDX(i_, CAP_contacts)] = (int64_t)(t11);
					}
					{
						double t12 = (cx_ + (rc_ * px_));
						double t13 = (cy_ + (rc_ * py_));
						double t14 = z_;
						X->collide_px[IDX(i_, CAP_contacts)] = t12;
						X->collide_py[IDX(i_, CAP_contacts)] = t13;
						X->collide_pz[IDX(i_, CAP_contacts)] = t14;
					}
					{
						X->collide_nx[IDX(i_, CAP_contacts)] = 0.0;
						X->collide_ny[IDX(i_, CAP_contacts)] = 0.0;
						X->collide_nz[IDX(i_, CAP_contacts)] = 1.0;
					}
					X->collide_sep[IDX(i_, CAP_contacts)] = z_;
				}
			}
		}
	}
	X->collide_n = i_;
}

// core/collide.lua:1588 collide.ballGap
static double collide_ballGap(Ctx *restrict X, Body *B_, double cx_, double cy_, double cz_, double r_) {
	if ((B_->shape == 2)) {
		{
			return (piece_rodDistance(X, B_, cx_, cy_, cz_).v1 - r_);
		}
	}
	double dx_ = (cx_ - B_->x);
	double dy_ = (cy_ - B_->y);
	double dz_ = (cz_ - B_->z);
	double lx_ = (((B_->r11 * dx_) + (B_->r21 * dy_)) + (B_->r31 * dz_));
	double ly_ = (((B_->r12 * dx_) + (B_->r22 * dy_)) + (B_->r32 * dz_));
	double lz_ = (((B_->r13 * dx_) + (B_->r23 * dy_)) + (B_->r33 * dz_));
	if (!isnil(B_->sideRadius)) {
		{
			return (piece_distance_339(X, B_, lx_, ly_, lz_).v1 - r_);
		}
	}
	double br_ = (&X->collide_tune)->batonRound;
	double hx_ = (B_->hx - br_);
	double hy_ = (B_->hy - br_);
	double hz_ = (B_->hz - br_);
	double qx_ = ({ double t3 = ((lx_ > hx_) ? hx_ : NIL); !isnil(t3) ? t3 : (((lx_ < -(hx_)) ? -(hx_) : lx_)); });
	double qy_ = ({ double t4 = ((ly_ > hy_) ? hy_ : NIL); !isnil(t4) ? t4 : (((ly_ < -(hy_)) ? -(hy_) : ly_)); });
	double qz_ = ({ double t5 = ((lz_ > hz_) ? hz_ : NIL); !isnil(t5) ? t5 : (((lz_ < -(hz_)) ? -(hz_) : lz_)); });
	double ex_ = (lx_ - qx_);
	double ey_ = (ly_ - qy_);
	double ez_ = (lz_ - qz_);
	double d2_ = (((ex_ * ex_) + (ey_ * ey_)) + (ez_ * ez_));
	if ((d2_ > 1e-14)) {
		{
			return ((sqrt(d2_) - r_) - br_);
		}
	}
	double px__ = (hx_ - fabs(lx_));
	double py__ = (hy_ - fabs(ly_));
	double pz__ = (hz_ - fabs(lz_));
	double m_ = px__;
	if ((py__ < m_)) {
		m_ = py__;
	}
	if ((pz__ < m_)) {
		m_ = pz__;
	}
	{
		return ((-(m_) - r_) - br_);
	}
}

// core/collide.lua:1615 collide.gapAt
static double collide_gapAt(Ctx *restrict X, Body *B_, double t_, double ex_, double ey_, double ez_, double rc_, double rho_, double dx_, double dy_, double dz_, double fx_, double fy_, double fz_) {
	double c_ = cos(t_);
	double s_ = sin(t_);
	{
		return collide_ballGap(X, B_, (ex_ + (rc_ * (((c_ * dx_) + (s_ * fx_))))), (ey_ + (rc_ * (((c_ * dy_) + (s_ * fy_))))), (ez_ + (rc_ * (((c_ * dz_) + (s_ * fz_))))), rho_);
	}
}

// core/collide.lua:1619 collide.refineRim
static struct R_collide_refineRim collide_refineRim(Ctx *restrict X, Body *B_, double lo_, double hi_, double ex_, double ey_, double ez_, double rc_, double rho_, double dx_, double dy_, double dz_, double fx_, double fy_, double fz_) {
	double t1_ = (hi_ - ((0.6180339887498949) * ((hi_ - lo_))));
	double t2_ = (lo_ + ((0.6180339887498949) * ((hi_ - lo_))));
	double g1_ = collide_gapAt(X, B_, t1_, ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
	double g2_ = collide_gapAt(X, B_, t2_, ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
	for (int64_t __ = 1, e3 = 16; __ <= e3; __++) {
		if ((g1_ < g2_)) {
			{
				double t4 = t2_;
				double t5 = t1_;
				double t6 = g1_;
				hi_ = t4;
				t2_ = t5;
				g2_ = t6;
			}
			t1_ = (hi_ - ((0.6180339887498949) * ((hi_ - lo_))));
			g1_ = collide_gapAt(X, B_, t1_, ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
		} else {
			{
				double t8 = t1_;
				double t9 = t2_;
				double t10 = g2_;
				lo_ = t8;
				t1_ = t9;
				g1_ = t10;
			}
			t2_ = (lo_ + ((0.6180339887498949) * ((hi_ - lo_))));
			g2_ = collide_gapAt(X, B_, t2_, ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
		}
	}
	double t_ = (0.5 * ((lo_ + hi_)));
	{
		return (struct R_collide_refineRim){ t_, collide_gapAt(X, B_, t_, ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_) };
	}
}

// core/collide.lua:1637 collide.deepest
static struct R_collide_deepest collide_deepest(Ctx *restrict X, Body *A_, Body *B_, double ex_, double ey_, double ez_, double ux_, double uy_, double uz_, double dx_, double dy_, double dz_, double fx_, double fy_, double fz_) {
	double rc_ = A_->rc;
	double rho_ = A_->rim;
	double best_ = HUGE_VAL;
	double t_ = 0.0;
	double second_ = NIL;
	if (((B_->crown) != NULL && (((((B_->r13 * ((ex_ - B_->x))) + (B_->r23 * ((ey_ - B_->y)))) + (B_->r33 * ((ez_ - B_->z)))) + rc_) >= B_->crown->base))) {
		double step_ = (3.141592653589793238462643383279502884 / 16.0);
		double prev_ = collide_gapAt(X, B_, -(step_), ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
		double cur_ = collide_gapAt(X, B_, 0.0, ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
		for (int64_t k_ = 0, e3 = 31; k_ <= e3; k_++) {
			double nextGap_ = collide_gapAt(X, B_, ((double)(((k_ + 1))) * step_), ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
			if ((cur_ < best_)) {
				{
					double t5 = cur_;
					double t6 = ((double)(k_) * step_);
					best_ = t5;
					t_ = t6;
				}
			}
			if ((((cur_ <= prev_) && (cur_ <= nextGap_)) && (((cur_ < prev_) || (cur_ < nextGap_))))) {
				struct R_collide_refineRim t7 = collide_refineRim(X, B_, ((double)(((k_ - 1))) * step_), ((double)(((k_ + 1))) * step_), ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
				double a_ = t7.v1;
				double g_ = t7.v2;
				if ((g_ < best_)) {
					{
						double t9 = g_;
						double t10 = a_;
						best_ = t9;
						t_ = t10;
					}
				}
			}
			{
				double t11 = cur_;
				double t12 = nextGap_;
				prev_ = t11;
				cur_ = t12;
			}
		}
	} else {
		double *RC_ = (8 == 4 ? X->collide_RIMC_4 : X->collide_RIMC_8);
		double *RS_ = (8 == 4 ? X->collide_RIMS_4 : X->collide_RIMS_8);
		int64_t bk_ = 0;
		for (int64_t k_1 = 0, e13 = 7; k_1 <= e13; k_1++) {
			double c_ = RC_[(k_1 + 1)];
			double s_ = RS_[(k_1 + 1)];
			double g_1 = collide_ballGap(X, B_, (ex_ + (rc_ * (((c_ * dx_) + (s_ * fx_))))), (ey_ + (rc_ * (((c_ * dy_) + (s_ * fy_))))), (ez_ + (rc_ * (((c_ * dz_) + (s_ * fz_))))), rho_);
			if (((g_1 < best_) && ((!(!isnil(B_->sideRadius)) || (g_1 < (best_ - 1e-12)))))) {
				{
					double t15 = g_1;
					int64_t t16 = k_1;
					best_ = t15;
					bk_ = t16;
				}
			}
		}
		struct R_collide_refineRim t17 = collide_refineRim(X, B_, (((double)(((bk_ - 1))) * 3.141592653589793238462643383279502884) / 4.0), (((double)(((bk_ + 1))) * 3.141592653589793238462643383279502884) / 4.0), ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_);
		double a_1 = t17.v1;
		double g_2 = t17.v2;
		t_ = ((((g_2 >= best_) || ((!isnil(B_->sideRadius) && (g_2 >= (best_ - 1e-12)))))) ? (((double)(bk_) * 3.141592653589793238462643383279502884) / 4.0) : a_1);
		if (((!isnil(B_->sideRadius) && (g_2 < (best_ - 1e-12))) && (fabs((collide_gapAt(X, B_, -(t_), ex_, ey_, ez_, rc_, rho_, dx_, dy_, dz_, fx_, fy_, fz_) - g_2)) < 1e-12))) {
			second_ = dmod((((double)(-(2)) * t_)), ((2.0 * 3.141592653589793238462643383279502884)));
		}
	}
	double c_1 = cos(t_);
	double s_1 = sin(t_);
	double nx_ = ((c_1 * dx_) + (s_1 * fx_));
	double ny_ = ((c_1 * dy_) + (s_1 * fy_));
	double nz_ = ((c_1 * dz_) + (s_1 * fz_));
	{
		return (struct R_collide_deepest){ nx_, ny_, nz_, ((uy_ * nz_) - (uz_ * ny_)), ((uz_ * nx_) - (ux_ * nz_)), ((ux_ * ny_) - (uy_ * nx_)), second_ };
	}
}

// core/collide.lua:1682 collide.diskPoint
static void collide_diskPoint(Ctx *restrict X, Body *A_, Body *B_, double ex_, double ey_, double ez_, double nx_, double ny_, double nz_, double margin_, int64_t first_, double x_, double y_, double z_) {
	if (!(!isnil(x_))) {
		return;
	}
	double px_ = (((B_->x + (B_->r11 * x_)) + (B_->r12 * y_)) + (B_->r13 * z_));
	double py_ = (((B_->y + (B_->r21 * x_)) + (B_->r22 * y_)) + (B_->r23 * z_));
	double pz_ = (((B_->z + (B_->r31 * x_)) + (B_->r32 * y_)) + (B_->r33 * z_));
	double dx_ = (ex_ - px_);
	double dy_ = (ey_ - py_);
	double dz_ = (ez_ - pz_);
	double along_ = (((dx_ * nx_) + (dy_ * ny_)) + (dz_ * nz_));
	double gap_ = (along_ - A_->rim);
	if (((along_ < 0.0) || (gap_ >= margin_))) {
		return;
	}
	if ((((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)) - (along_ * along_)) >= ((A_->rc * A_->rc) - 1e-12))) {
		return;
	}
	collide_add(X, A_, B_, (px_ + (gap_ * nx_)), (py_ + (gap_ * ny_)), (pz_ + (gap_ * nz_)), nx_, ny_, nz_, gap_, 0);
	if (((X->collide_n - first_) > A_->rimN)) {
		int64_t far_ = (first_ + 1);
		for (int64_t i_ = (far_ + 1), e2 = (X->collide_n - 1); i_ <= e2; i_++) {
			if ((X->collide_sep[IDX(i_, CAP_contacts)] > X->collide_sep[IDX(far_, CAP_contacts)])) {
				far_ = i_;
			}
		}
		collide_keepDeeper(X, far_);
	}
}

// core/collide.lua:1704 collide.flatEnd
static void collide_flatEnd(Ctx *restrict X, Body *A_, Body *B_, double ex_, double ey_, double ez_, double nx_, double ny_, double nz_, double margin_, int64_t first_) {
	double u_ = (((B_->r11 * nx_) + (B_->r21 * ny_)) + (B_->r31 * nz_));
	double v_ = (((B_->r12 * nx_) + (B_->r22 * ny_)) + (B_->r32 * nz_));
	double w_ = (((B_->r13 * nx_) + (B_->r23 * ny_)) + (B_->r33 * nz_));
	if (((B_->crown) != NULL && (w_ > 0.0))) {
		if (((((((B_->r13 * ((ex_ - B_->x))) + (B_->r23 * ((ey_ - B_->y)))) + (B_->r33 * ((ez_ - B_->z)))) + A_->r) + margin_) < B_->crown->base)) {
			return;
		}
		int64_t base_ = ((X->collide_FEAT == 18.0) ? 100 : 200);
		for (int64_t sx_ = -(1), e1 = 1; sx_ <= e1; sx_ += 2) {
			for (int64_t sy_ = -(1), e2 = 1; sy_ <= e2; sy_ += 2) {
				if (((((double)(sx_) * u_) >= -(1e-12)) && (((double)(sy_) * v_) >= -(1e-12)))) {
					for (int64_t i_ = -(1), e3 = 1; i_ <= e3; i_++) {
						for (int64_t j_ = -(1), e4 = 1; j_ <= e4; j_++) {
							X->collide_FEAT = (double)((((base_ + (int64_t)((uint64_t)(4) * (uint64_t)(((((int64_t)((uint64_t)(3) * (uint64_t)(((i_ + 1)))) + j_) + 1))))) + ((sx_ + 1))) + idiv(((sy_ + 1)), 2)));
							({ struct R_piece_tip t5 = piece_tip(X, B_->crown, i_, j_, u_, v_, w_, sx_, sy_); collide_diskPoint(X, A_, B_, ex_, ey_, ez_, nx_, ny_, nz_, margin_, first_, t5.v1, t5.v2, t5.v3); });
						}
					}
				}
			}
		}
	} else {
		({ struct R_piece_corner t7 = piece_corner(X, B_, u_, v_, w_); collide_diskPoint(X, A_, B_, ex_, ey_, ez_, nx_, ny_, nz_, margin_, first_, t7.v1, t7.v2, t7.v3); });
	}
}

// core/collide.lua:1731 collide.grooveSupport
static void collide_grooveSupport(Ctx *restrict X, Body *A_, Body *B_, double margin_, int64_t i_) {
	double nx_ = X->collide_nx[IDX(i_, CAP_contacts)];
	double ny_ = X->collide_ny[IDX(i_, CAP_contacts)];
	double nz_ = X->collide_nz[IDX(i_, CAP_contacts)];
	if (((((B_->r13 * nx_) + (B_->r23 * ny_)) + (B_->r33 * nz_)) <= 0.0)) {
		return;
	}
	double r_ = A_->r;
	double x_ = ((X->collide_px[IDX(i_, CAP_contacts)] + (r_ * nx_)) - B_->x);
	double y_ = ((X->collide_py[IDX(i_, CAP_contacts)] + (r_ * ny_)) - B_->y);
	double z_ = ((X->collide_pz[IDX(i_, CAP_contacts)] + (r_ * nz_)) - B_->z);
	double h_ = (((B_->r13 * x_) + (B_->r23 * y_)) + (B_->r33 * z_));
	if ((h_ <= B_->crown->base)) {
		return;
	}
	double u_ = (((B_->r11 * nx_) + (B_->r21 * ny_)) + (B_->r31 * nz_));
	double v_ = (((B_->r12 * nx_) + (B_->r22 * ny_)) + (B_->r32 * nz_));
	int across_ = (fabs(v_) > fabs(u_));
	double n_ = ({ double t1 = (across_ ? v_ : NIL); !isnil(t1) ? t1 : u_; });
	if ((n_ == 0.0)) {
		return;
	}
	int64_t feature_ = X->collide_feat[IDX(i_, CAP_contacts)];
	if ((n_ < 0.0)) {
		X->collide_feat[IDX(i_, CAP_contacts)] = (feature_ + 50);
	}
	struct R_piece_opposite t2 = piece_opposite(X, B_->crown, (((B_->r11 * x_) + (B_->r21 * y_)) + (B_->r31 * z_)), (((B_->r12 * x_) + (B_->r22 * y_)) + (B_->r32 * z_)), h_, across_);
	double d_ = t2.v1;
	double a_ = t2.v2;
	double b_ = t2.v3;
	double c_ = t2.v4;
	if ((!(!isnil(d_)) || ((d_ - r_) >= margin_))) {
		return;
	}
	double px_ = ((x_ + B_->x) - (d_ * ((((B_->r11 * a_) + (B_->r12 * b_)) + (B_->r13 * c_)))));
	double py_ = ((y_ + B_->y) - (d_ * ((((B_->r21 * a_) + (B_->r22 * b_)) + (B_->r23 * c_)))));
	double pz_ = ((z_ + B_->z) - (d_ * ((((B_->r31 * a_) + (B_->r32 * b_)) + (B_->r33 * c_)))));
	double t_ = (((((px_ - A_->x)) * A_->r13) + (((py_ - A_->y)) * A_->r23)) + (((pz_ - A_->z)) * A_->r33));
	if ((fabs(t_) >= (A_->ec - 1e-9))) {
		return;
	}
	double dx_ = ((A_->x + (t_ * A_->r13)) - px_);
	double dy_ = ((A_->y + (t_ * A_->r23)) - py_);
	double dz_ = ((A_->z + (t_ * A_->r33)) - pz_);
	double side_ = (across_ ? (((B_->r12 * dx_) + (B_->r22 * dy_)) + (B_->r32 * dz_)) : (((B_->r11 * dx_) + (B_->r21 * dy_)) + (B_->r31 * dz_)));
	if ((((side_ * n_) >= 0.0) || ((((B_->r13 * dx_) + (B_->r23 * dy_)) + (B_->r33 * dz_)) <= 0.0))) {
		return;
	}
	double q_ = sqrt((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)));
	{
		double t4 = (dx_ / q_);
		double t5 = (dy_ / q_);
		double t6 = (dz_ / q_);
		dx_ = t4;
		dy_ = t5;
		dz_ = t6;
	}
	double gap_ = (q_ - r_);
	{
		double t7 = (px_ + (gap_ * dx_));
		double t8 = (py_ + (gap_ * dy_));
		double t9 = (pz_ + (gap_ * dz_));
		px_ = t7;
		py_ = t8;
		pz_ = t9;
	}
	X->collide_FEAT = (double)((feature_ + 50));
	if ((n_ > 0.0)) {
		collide_add(X, A_, B_, px_, py_, pz_, dx_, dy_, dz_, gap_, 0);
	} else {
		collide_add(X, A_, B_, X->collide_px[IDX(i_, CAP_contacts)], X->collide_py[IDX(i_, CAP_contacts)], X->collide_pz[IDX(i_, CAP_contacts)], nx_, ny_, nz_, X->collide_sep[IDX(i_, CAP_contacts)], 0);
		{
			int64_t t12 = feature_;
			double t13 = gap_;
			X->collide_feat[IDX(i_, CAP_contacts)] = t12;
			X->collide_sep[IDX(i_, CAP_contacts)] = t13;
		}
		{
			double t14 = dx_;
			double t15 = dy_;
			double t16 = dz_;
			X->collide_nx[IDX(i_, CAP_contacts)] = t14;
			X->collide_ny[IDX(i_, CAP_contacts)] = t15;
			X->collide_nz[IDX(i_, CAP_contacts)] = t16;
		}
		{
			double t17 = px_;
			double t18 = py_;
			double t19 = pz_;
			X->collide_px[IDX(i_, CAP_contacts)] = t17;
			X->collide_py[IDX(i_, CAP_contacts)] = t18;
			X->collide_pz[IDX(i_, CAP_contacts)] = t19;
		}
	}
}

// core/collide.lua:1773 collide.capsuleRim
static int collide_capsuleRim(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	int64_t before_ = X->collide_n;
	X->collide_INCORE = 1;
	collide_capsuleBox(X, A_, B_, margin_);
	X->collide_INCORE = 0;
	double ux_ = A_->r13;
	double uy_ = A_->r23;
	double uz_ = A_->r33;
	double hl_ = A_->hl;
	double r_ = A_->r;
	double X_ = A_->x;
	double Y_ = A_->y;
	double Z_ = A_->z;
	double edge_ = (hl_ * 0.999);
	int64_t j_ = before_;
	for (int64_t i_ = (before_ + 1), e2 = X->collide_n; i_ <= e2; i_++) {
		double nx_ = X->collide_nx[IDX(i_, CAP_contacts)];
		double ny_ = X->collide_ny[IDX(i_, CAP_contacts)];
		double nz_ = X->collide_nz[IDX(i_, CAP_contacts)];
		double s_ = ((((((X->collide_px[IDX(i_, CAP_contacts)] + (nx_ * r_)) - X_)) * ux_) + ((((X->collide_py[IDX(i_, CAP_contacts)] + (ny_ * r_)) - Y_)) * uy_)) + ((((X->collide_pz[IDX(i_, CAP_contacts)] + (nz_ * r_)) - Z_)) * uz_));
		double nu_ = (((nx_ * ux_) + (ny_ * uy_)) + (nz_ * uz_));
		int cap_ = ((((s_ > edge_) && (nu_ < -((0.35))))) || (((s_ < -(edge_)) && (nu_ > (0.35)))));
		if (!isnil(B_->sideRadius)) {
			cap_ = ((fabs(s_) >= (A_->ec - 1e-9)) || (fabs((s_ - (r_ * nu_))) > A_->ec));
		}
		if (!(cap_)) {
			j_ = (j_ + 1);
			if ((j_ != i_)) {
				{
					Body *t3 = X->collide_A[IDX(i_, CAP_contacts)];
					Body *t4 = X->collide_B[IDX(i_, CAP_contacts)];
					int64_t t5 = X->collide_slot[IDX(i_, CAP_contacts)];
					X->collide_A[IDX(j_, CAP_contacts)] = t3;
					X->collide_B[IDX(j_, CAP_contacts)] = t4;
					X->collide_slot[IDX(j_, CAP_contacts)] = t5;
				}
				X->collide_feat[IDX(j_, CAP_contacts)] = X->collide_feat[IDX(i_, CAP_contacts)];
				{
					double t6 = X->collide_px[IDX(i_, CAP_contacts)];
					double t7 = X->collide_py[IDX(i_, CAP_contacts)];
					double t8 = X->collide_pz[IDX(i_, CAP_contacts)];
					X->collide_px[IDX(j_, CAP_contacts)] = t6;
					X->collide_py[IDX(j_, CAP_contacts)] = t7;
					X->collide_pz[IDX(j_, CAP_contacts)] = t8;
				}
				{
					double t9 = nx_;
					double t10 = ny_;
					double t11 = nz_;
					X->collide_nx[IDX(j_, CAP_contacts)] = t9;
					X->collide_ny[IDX(j_, CAP_contacts)] = t10;
					X->collide_nz[IDX(j_, CAP_contacts)] = t11;
				}
				X->collide_sep[IDX(j_, CAP_contacts)] = X->collide_sep[IDX(i_, CAP_contacts)];
			}
		}
	}
	X->collide_n = j_;
	if ((B_->crown) != NULL) {
		for (int64_t i_1 = (before_ + 1), e12 = j_; i_1 <= e12; i_1++) {
			collide_grooveSupport(X, A_, B_, margin_, i_1);
		}
	}
	double ec_ = A_->ec;
	double rc_ = A_->rc;
	double rho_ = A_->rim;
	double reach_ = ((B_->radius + r_) + margin_);
	reach_ = (reach_ * reach_);
	for (int64_t a_ = -(1), e14 = 1; a_ <= e14; a_ += 2) {
		double ex_ = (X_ + (((double)(a_) * ec_) * ux_));
		double ey_ = (Y_ + (((double)(a_) * ec_) * uy_));
		double ez_ = (Z_ + (((double)(a_) * ec_) * uz_));
		double qx_ = (ex_ - B_->x);
		double qy_ = (ey_ - B_->y);
		double qz_ = (ez_ - B_->z);
		if (((((qx_ * qx_) + (qy_ * qy_)) + (qz_ * qz_)) < reach_)) {
			struct R_collide_pointBox t15 = collide_pointBox(X, B_, ex_, ey_, ez_);
			double dist_ = t15.v1;
			double nx_1 = t15.v2;
			double ny_1 = t15.v3;
			double nz_1 = t15.v4;
			if ((((dist_ - rc_) - rho_) < margin_)) {
				struct R_collide_rimDirs t17 = collide_rimDirs(X, A_, ux_, uy_, uz_, nx_1, ny_1, nz_1, B_);
				double dx_ = t17.v1;
				double dy_ = t17.v2;
				double dz_ = t17.v3;
				double fx_ = t17.v4;
				double fy_ = t17.v5;
				double fz_ = t17.v6;
				double second_ = NIL;
				if (((&X->body_tune)->rimExact > 0.0)) {
					{
						struct R_collide_deepest t19 = collide_deepest(X, A_, B_, ex_, ey_, ez_, ux_, uy_, uz_, dx_, dy_, dz_, fx_, fy_, fz_);
						dx_ = t19.v1;
						dy_ = t19.v2;
						dz_ = t19.v3;
						fx_ = t19.v4;
						fy_ = t19.v5;
						fz_ = t19.v6;
						second_ = t19.v7;
					}
				}
				double m2_ = margin_;
				int64_t first_ = X->collide_n;
				int64_t fb_ = (((a_ < 0)) ? 10 : 30);
				X->collide_FEAT = (double)(fb_);
				if (collide_sphereBox(X, A_, B_, (ex_ + (rc_ * dx_)), (ey_ + (rc_ * dy_)), (ez_ + (rc_ * dz_)), rho_, margin_)) {
					m2_ = (X->collide_sep[IDX(X->collide_n, CAP_contacts)] + ((0.7) * rc_));
					if ((m2_ > margin_)) {
						m2_ = margin_;
					}
				}
				int64_t N_ = A_->rimN;
				double *RC_ = (N_ == 4 ? X->collide_RIMC_4 : X->collide_RIMC_8);
				double *RS_ = (N_ == 4 ? X->collide_RIMS_4 : X->collide_RIMS_8);
				int64_t split_ = (!isnil(second_) ? imax(1, imin((N_ - 1), (int64_t)floor((((second_ * (double)(N_)) / ((2.0 * 3.141592653589793238462643383279502884))) + 0.5)))) : NILI);
				for (int64_t k_ = 1, e22 = (N_ - 1); k_ <= e22; k_++) {
					double c_ = RC_[(k_ + 1)];
					double s_1 = RS_[(k_ + 1)];
					if (!isnil(second_)) {
						double t_ = ((k_ <= split_) ? (((double)(k_) * second_) / (double)(split_)) : (second_ + (((double)(((k_ - split_))) * (((2.0 * 3.141592653589793238462643383279502884) - second_))) / (double)(((N_ - split_))))));
						{
							double t23 = cos(t_);
							double t24 = sin(t_);
							c_ = t23;
							s_1 = t24;
						}
					}
					X->collide_FEAT = (double)((fb_ + k_));
					collide_sphereBox(X, A_, B_, (ex_ + (rc_ * (((c_ * dx_) + (s_1 * fx_))))), (ey_ + (rc_ * (((c_ * dy_) + (s_1 * fy_))))), (ez_ + (rc_ * (((c_ * dz_) + (s_1 * fz_))))), rho_, m2_);
				}
				if (!isnil(B_->sideRadius)) {
					X->collide_FEAT = (double)((fb_ + 8));
					collide_flatEnd(X, A_, B_, ex_, ey_, ez_, ((double)(-(a_)) * ux_), ((double)(-(a_)) * uy_), ((double)(-(a_)) * uz_), margin_, first_);
				}
				int64_t sl_ = (((a_ < 0)) ? (11) : (12));
				for (int64_t k_1 = (first_ + 1), e27 = X->collide_n; k_1 <= e27; k_1++) {
					X->collide_slot[IDX(k_1, CAP_contacts)] = sl_;
				}
			}
		}
	}
	{
		return (X->collide_n > before_);
	}
}

// core/collide.lua:1865 collide.rimCapsule
static void collide_rimCapsule(Ctx *restrict X, Body *R_, Body *O_, double margin_) {
	double ux_ = R_->r13;
	double uy_ = R_->r23;
	double uz_ = R_->r33;
	double ec_ = R_->ec;
	double rc_ = R_->rc;
	double rho_ = R_->rim;
	double orr_ = O_->r;
	double ohl_ = O_->hl;
	double sx_ = (O_->x - (O_->r13 * ohl_));
	double sy_ = (O_->y - (O_->r23 * ohl_));
	double sz_ = (O_->z - (O_->r33 * ohl_));
	double vx_ = ((2.0 * O_->r13) * ohl_);
	double vy_ = ((2.0 * O_->r23) * ohl_);
	double vz_ = ((2.0 * O_->r33) * ohl_);
	double vv_ = (((vx_ * vx_) + (vy_ * vy_)) + (vz_ * vz_));
	double ivv_ = ((vv_ > 1e-12) ? (1.0 / vv_) : 0.0);
	for (int64_t a_ = -(1), e1 = 1; a_ <= e1; a_ += 2) {
		double ex_ = (R_->x + (((double)(a_) * ec_) * ux_));
		double ey_ = (R_->y + (((double)(a_) * ec_) * uy_));
		double ez_ = (R_->z + (((double)(a_) * ec_) * uz_));
		double t_ = (((((((ex_ - sx_)) * vx_) + (((ey_ - sy_)) * vy_)) + (((ez_ - sz_)) * vz_))) * ivv_);
		if ((t_ < 0.0)) {
			t_ = 0.0;
		} else if ((t_ > 1.0)) {
			t_ = 1.0;
		}
		double wx_ = ((ex_ - sx_) - (vx_ * t_));
		double wy_ = ((ey_ - sy_) - (vy_ * t_));
		double wz_ = ((ez_ - sz_) - (vz_ * t_));
		double dist_ = sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_)));
		if (((((dist_ - rc_) - rho_) - orr_) < margin_)) {
			double nx_ = 0.0;
			double ny_ = 0.0;
			double nz_ = 1.0;
			if ((dist_ > 1e-9)) {
				{
					double t2 = (wx_ / dist_);
					double t3 = (wy_ / dist_);
					double t4 = (wz_ / dist_);
					nx_ = t2;
					ny_ = t3;
					nz_ = t4;
				}
			}
			struct R_collide_rimDirs t5 = collide_rimDirs(X, R_, ux_, uy_, uz_, nx_, ny_, nz_, NULL);
			double dx_ = t5.v1;
			double dy_ = t5.v2;
			double dz_ = t5.v3;
			double fx_ = t5.v4;
			double fy_ = t5.v5;
			double fz_ = t5.v6;
			double m2_ = margin_;
			int64_t N_ = R_->rimN;
			double *RC_ = (N_ == 4 ? X->collide_RIMC_4 : X->collide_RIMC_8);
			double *RS_ = (N_ == 4 ? X->collide_RIMS_4 : X->collide_RIMS_8);
			for (int64_t k_ = 0, e7 = (N_ - 1); k_ <= e7; k_++) {
				double c_ = RC_[(k_ + 1)];
				double s_ = RS_[(k_ + 1)];
				double px_ = (ex_ + (rc_ * (((c_ * dx_) + (s_ * fx_)))));
				double py_ = (ey_ + (rc_ * (((c_ * dy_) + (s_ * fy_)))));
				double pz_ = (ez_ + (rc_ * (((c_ * dz_) + (s_ * fz_)))));
				double tk_ = (((((((px_ - sx_)) * vx_) + (((py_ - sy_)) * vy_)) + (((pz_ - sz_)) * vz_))) * ivv_);
				if ((tk_ < 0.0)) {
					tk_ = 0.0;
				} else if ((tk_ > 1.0)) {
					tk_ = 1.0;
				}
				double gx_ = ((px_ - sx_) - (vx_ * tk_));
				double gy_ = ((py_ - sy_) - (vy_ * tk_));
				double gz_ = ((pz_ - sz_) - (vz_ * tk_));
				double L_ = sqrt((((gx_ * gx_) + (gy_ * gy_)) + (gz_ * gz_)));
				double sep_ = ((L_ - rho_) - orr_);
				if (((k_ == 0) && (sep_ < margin_))) {
					m2_ = (sep_ + ((0.7) * rc_));
					if ((m2_ > margin_)) {
						m2_ = margin_;
					}
				}
				if ((sep_ < m2_)) {
					double mx_ = nx_;
					double my_ = ny_;
					double mz_ = nz_;
					if ((L_ > 1e-9)) {
						{
							double t8 = (gx_ / L_);
							double t9 = (gy_ / L_);
							double t10 = (gz_ / L_);
							mx_ = t8;
							my_ = t9;
							mz_ = t10;
						}
					}
					X->collide_FEAT = (double)((((((a_ < 0)) ? 10 : 30)) + k_));
					collide_add(X, R_, O_, (px_ - (mx_ * rho_)), (py_ - (my_ * rho_)), (pz_ - (mz_ * rho_)), mx_, my_, mz_, sep_, (((a_ < 0)) ? (11) : (12)));
				}
			}
		}
	}
}

// core/collide.lua:1912 collide.chord
static int collide_chord(Ctx *restrict X, Body *R_, Body *O_, double x_, double y_, double z_, double nx_, double ny_, double nz_, double margin_, int64_t slot_, int64_t feat_) {
	double u_ = O_->r13;
	double v_ = O_->r23;
	double w_ = O_->r33;
	double dx_ = (x_ - O_->x);
	double dy_ = (y_ - O_->y);
	double dz_ = (z_ - O_->z);
	double h_ = (((dx_ * nx_) + (dy_ * ny_)) + (dz_ * nz_));
	double gap_ = ((h_ - O_->r) - R_->rim);
	if (((h_ <= 0.0) || (gap_ >= margin_))) {
		{
			return 0;
		}
	}
	double s_ = (((dx_ * u_) + (dy_ * v_)) + (dz_ * w_));
	double px_ = ((dx_ - (s_ * u_)) - (h_ * nx_));
	double py_ = ((dy_ - (s_ * v_)) - (h_ * ny_));
	double pz_ = ((dz_ - (s_ * w_)) - (h_ * nz_));
	double span_ = (sq(R_->rc) - ((((px_ * px_) + (py_ * py_)) + (pz_ * pz_))));
	if ((span_ < 0.0)) {
		{
			return 0;
		}
	}
	double half_ = sqrt(span_);
	double lo_ = dmax((s_ - half_), -(O_->ec));
	double hi_ = dmin((s_ + half_), O_->ec);
	if ((hi_ < lo_)) {
		{
			return 0;
		}
	}
	double d_ = (h_ - R_->rim);
	double ax_ = (O_->x + (d_ * nx_));
	double ay_ = (O_->y + (d_ * ny_));
	double az_ = (O_->z + (d_ * nz_));
	X->collide_FEAT = (double)(feat_);
	collide_add(X, R_, O_, (ax_ + (lo_ * u_)), (ay_ + (lo_ * v_)), (az_ + (lo_ * w_)), nx_, ny_, nz_, gap_, slot_);
	if (((hi_ - lo_) > 1e-9)) {
		X->collide_FEAT = (double)((feat_ + 1));
		collide_add(X, R_, O_, (ax_ + (hi_ * u_)), (ay_ + (hi_ * v_)), (az_ + (hi_ * w_)), nx_, ny_, nz_, gap_, slot_);
	}
	{
		return 1;
	}
}

// core/collide.lua:1939 collide.uniqueLip
static void collide_uniqueLip(Ctx *restrict X, int64_t first_, int64_t last_) {
	int64_t j_ = X->collide_n;
	double nx_ = X->collide_nx[IDX(j_, CAP_contacts)];
	double ny_ = X->collide_ny[IDX(j_, CAP_contacts)];
	double nz_ = X->collide_nz[IDX(j_, CAP_contacts)];
	double h_ = (X->collide_sep[IDX(j_, CAP_contacts)] * 0.5);
	double x_ = (X->collide_px[IDX(j_, CAP_contacts)] - (h_ * nx_));
	double y_ = (X->collide_py[IDX(j_, CAP_contacts)] - (h_ * ny_));
	double z_ = (X->collide_pz[IDX(j_, CAP_contacts)] - (h_ * nz_));
	for (int64_t i_ = first_, e1 = last_; i_ <= e1; i_++) {
		if (((((X->collide_nx[IDX(i_, CAP_contacts)] * nx_) + (X->collide_ny[IDX(i_, CAP_contacts)] * ny_)) + (X->collide_nz[IDX(i_, CAP_contacts)] * nz_)) < -(0.9999))) {
			double d_ = (X->collide_sep[IDX(i_, CAP_contacts)] * 0.5);
			double u_ = ((X->collide_px[IDX(i_, CAP_contacts)] - (d_ * X->collide_nx[IDX(i_, CAP_contacts)])) - x_);
			double v_ = ((X->collide_py[IDX(i_, CAP_contacts)] - (d_ * X->collide_ny[IDX(i_, CAP_contacts)])) - y_);
			double w_ = ((X->collide_pz[IDX(i_, CAP_contacts)] - (d_ * X->collide_nz[IDX(i_, CAP_contacts)])) - z_);
			if (((((u_ * u_) + (v_ * v_)) + (w_ * w_)) <= sq(0.00003))) {
				collide_keepDeeper(X, i_);
				return;
			}
		}
	}
}

// core/collide.lua:1955 collide.rodEnd
static void collide_rodEnd(Ctx *restrict X, Body *R_, Body *O_, int64_t a_, double margin_, int64_t first_, int64_t last_) {
	double ux_ = R_->r13;
	double uy_ = R_->r23;
	double uz_ = R_->r33;
	double x_ = (R_->x + (((double)(a_) * R_->ec) * ux_));
	double y_ = (R_->y + (((double)(a_) * R_->ec) * uy_));
	double z_ = (R_->z + (((double)(a_) * R_->ec) * uz_));
	double rc_ = R_->rc;
	double rho_ = R_->rim;
	struct R_piece_rodDistance t1 = piece_rodDistance(X, O_, x_, y_, z_);
	double dist_ = t1.v1;
	double nx_ = t1.v2;
	double ny_ = t1.v3;
	double nz_ = t1.v4;
	if ((((dist_ - rc_) - rho_) >= margin_)) {
		return;
	}
	int64_t slot_ = ((a_ < 0) ? (11) : (12));
	int64_t feat_ = ((a_ < 0) ? 10 : 30);
	double dot_ = (((ux_ * O_->r13) + (uy_ * O_->r23)) + (uz_ * O_->r33));
	if (((fabs(dot_) < 1e-10) && collide_chord(X, R_, O_, x_, y_, z_, ((double)(-(a_)) * ux_), ((double)(-(a_)) * uy_), ((double)(-(a_)) * uz_), margin_, slot_, feat_))) {
		return;
	}
	struct R_collide_rimDirs t4 = collide_rimDirs(X, R_, ux_, uy_, uz_, nx_, ny_, nz_, NULL);
	double dx_ = t4.v1;
	double dy_ = t4.v2;
	double dz_ = t4.v3;
	double fx_ = t4.v4;
	double fy_ = t4.v5;
	double fz_ = t4.v6;
	{
		struct R_collide_deepest t6 = collide_deepest(X, R_, O_, x_, y_, z_, ux_, uy_, uz_, dx_, dy_, dz_, fx_, fy_, fz_);
		dx_ = t6.v1;
		dy_ = t6.v2;
		dz_ = t6.v3;
		fx_ = t6.v4;
		fy_ = t6.v5;
		fz_ = t6.v6;
	}
	double *RC_ = (R_->rimN == 4 ? X->collide_RIMC_4 : X->collide_RIMC_8);
	double *RS_ = (R_->rimN == 4 ? X->collide_RIMS_4 : X->collide_RIMS_8);
	double m_ = margin_;
	for (int64_t k_ = 1, e8 = R_->rimN; k_ <= e8; k_++) {
		double c_ = RC_[k_];
		double s_ = RS_[k_];
		double px_ = (x_ + (rc_ * (((c_ * dx_) + (s_ * fx_)))));
		double py_ = (y_ + (rc_ * (((c_ * dy_) + (s_ * fy_)))));
		double pz_ = (z_ + (rc_ * (((c_ * dz_) + (s_ * fz_)))));
		struct R_piece_rodDistance t9 = piece_rodDistance(X, O_, px_, py_, pz_);
		double d_ = t9.v1;
		double mx_ = t9.v2;
		double my_ = t9.v3;
		double mz_ = t9.v4;
		double gap_ = (d_ - rho_);
		if (((gap_ < m_) && (((double)(a_) * ((((mx_ * ux_) + (my_ * uy_)) + (mz_ * uz_)))) <= 1e-8))) {
			X->collide_FEAT = (double)(((feat_ + k_) - 1));
			collide_add(X, R_, O_, (px_ - (rho_ * mx_)), (py_ - (rho_ * my_)), (pz_ - (rho_ * mz_)), mx_, my_, mz_, gap_, slot_);
			if ((first_) != NILI) {
				collide_uniqueLip(X, first_, last_);
			}
			if ((k_ == 1)) {
				m_ = dmin(m_, (gap_ + ((0.7) * rc_)));
			}
		}
	}
}

// core/collide.lua:1986 collide.capsuleCapsuleRim
static int collide_capsuleCapsuleRim(Ctx *restrict X, Body *A_, Body *B_, double margin_) {
	int64_t before_ = X->collide_n;
	double ahl_ = A_->hl;
	double bhl_ = B_->hl;
	int rods_ = ((((&X->body_tune)->rounded > 0.0) && ((({ double t1 = A_->rim; !isnil(t1) ? t1 : 0.0; })) > 0.0)) && ((({ double t2 = B_->rim; !isnil(t2) ? t2 : 0.0; })) > 0.0));
	if (rods_) {
		{
			double t3 = A_->ec;
			double t4 = B_->ec;
			ahl_ = t3;
			bhl_ = t4;
		}
	}
	double aux_ = A_->r13;
	double auy_ = A_->r23;
	double auz_ = A_->r33;
	double bux_ = B_->r13;
	double buy_ = B_->r23;
	double buz_ = B_->r33;
	double ax_ = (aux_ * ahl_);
	double ay_ = (auy_ * ahl_);
	double az_ = (auz_ * ahl_);
	double bx_ = (bux_ * bhl_);
	double by_ = (buy_ * bhl_);
	double bz_ = (buz_ * bhl_);
	double p1x_ = (A_->x - ax_);
	double p1y_ = (A_->y - ay_);
	double p1z_ = (A_->z - az_);
	double p2x_ = (B_->x - bx_);
	double p2y_ = (B_->y - by_);
	double p2z_ = (B_->z - bz_);
	double d1x_ = (2.0 * ax_);
	double d1y_ = (2.0 * ay_);
	double d1z_ = (2.0 * az_);
	double d2x_ = (2.0 * bx_);
	double d2y_ = (2.0 * by_);
	double d2z_ = (2.0 * bz_);
	double rx_ = (p1x_ - p2x_);
	double ry_ = (p1y_ - p2y_);
	double rz_ = (p1z_ - p2z_);
	double a_ = (((d1x_ * d1x_) + (d1y_ * d1y_)) + (d1z_ * d1z_));
	double e_ = (((d2x_ * d2x_) + (d2y_ * d2y_)) + (d2z_ * d2z_));
	double f_ = (((d2x_ * rx_) + (d2y_ * ry_)) + (d2z_ * rz_));
	double c_ = (((d1x_ * rx_) + (d1y_ * ry_)) + (d1z_ * rz_));
	double b_ = (((d1x_ * d2x_) + (d1y_ * d2y_)) + (d1z_ * d2z_));
	double den_ = ((a_ * e_) - (b_ * b_));
	double s_ = 0.0;
	if ((den_ > 1e-12)) {
		s_ = ((((b_ * f_) - (c_ * e_))) / den_);
		if ((s_ < 0.0)) {
			s_ = 0.0;
		} else if ((s_ > 1.0)) {
			s_ = 1.0;
		}
	}
	double t_ = ((((b_ * s_) + f_)) / e_);
	if ((t_ < 0.0)) {
		t_ = 0.0;
		s_ = (-(c_) / a_);
		if ((s_ < 0.0)) {
			s_ = 0.0;
		} else if ((s_ > 1.0)) {
			s_ = 1.0;
		}
	} else if ((t_ > 1.0)) {
		t_ = 1.0;
		s_ = (((b_ - c_)) / a_);
		if ((s_ < 0.0)) {
			s_ = 0.0;
		} else if ((s_ > 1.0)) {
			s_ = 1.0;
		}
	}
	double cax_ = (p1x_ + (d1x_ * s_));
	double cay_ = (p1y_ + (d1y_ * s_));
	double caz_ = (p1z_ + (d1z_ * s_));
	double cbx_ = (p2x_ + (d2x_ * t_));
	double cby_ = (p2y_ + (d2y_ * t_));
	double cbz_ = (p2z_ + (d2z_ * t_));
	double nx_ = (cax_ - cbx_);
	double ny_ = (cay_ - cby_);
	double nz_ = (caz_ - cbz_);
	double d_ = sqrt((((nx_ * nx_) + (ny_ * ny_)) + (nz_ * nz_)));
	if ((d_ < 1e-9)) {
		{
			nx_ = 0.0;
			ny_ = 0.0;
			nz_ = 1.0;
			d_ = 0.0;
		}
	} else {
		{
			double t5 = (nx_ / d_);
			double t6 = (ny_ / d_);
			double t7 = (nz_ / d_);
			nx_ = t5;
			ny_ = t6;
			nz_ = t7;
		}
	}
	double sep_ = ((d_ - A_->r) - B_->r);
	if (rods_) {
		if ((sep_ >= margin_)) {
			{
				return 0;
			}
		}
		if (((((s_ > 0.0) && (s_ < 1.0)) && (t_ > 0.0)) && (t_ < 1.0))) {
			X->collide_FEAT = 1.0;
			collide_add(X, A_, B_, (cax_ - (nx_ * A_->r)), (cay_ - (ny_ * A_->r)), (caz_ - (nz_ * A_->r)), nx_, ny_, nz_, sep_, 0);
		}
		int64_t first_ = (X->collide_n + 1);
		for (int64_t a_1 = -(1), e9 = 1; a_1 <= e9; a_1 += 2) {
			collide_rodEnd(X, A_, B_, a_1, margin_, NILI, NILI);
		}
		int64_t last_ = X->collide_n;
		for (int64_t a_2 = -(1), e11 = 1; a_2 <= e11; a_2 += 2) {
			collide_rodEnd(X, B_, A_, a_2, margin_, first_, last_);
		}
		{
			return (X->collide_n > before_);
		}
	}
	if ((sep_ < margin_)) {
		double nua_ = (((nx_ * aux_) + (ny_ * auy_)) + (nz_ * auz_));
		double nub_ = (((nx_ * bux_) + (ny_ * buy_)) + (nz_ * buz_));
		int capA_ = (((({ double t13 = A_->rim; !isnil(t13) ? t13 : 0.0; })) > 0.0) && (((((s_ >= 1.0) && (nua_ < -((0.35))))) || (((s_ <= 0.0) && (nua_ > (0.35)))))));
		int capB_ = (((({ double t14 = B_->rim; !isnil(t14) ? t14 : 0.0; })) > 0.0) && (((((t_ >= 1.0) && (nub_ > (0.35)))) || (((t_ <= 0.0) && (nub_ < -((0.35))))))));
		if ((!(capA_) && !(capB_))) {
			X->collide_FEAT = 1.0;
			collide_add(X, A_, B_, (cax_ - (nx_ * A_->r)), (cay_ - (ny_ * A_->r)), (caz_ - (nz_ * A_->r)), nx_, ny_, nz_, sep_, 0);
		}
	}
	if (((({ double t16 = A_->rim; !isnil(t16) ? t16 : 0.0; })) > 0.0)) {
		collide_rimCapsule(X, A_, B_, margin_);
	}
	if (((({ double t18 = B_->rim; !isnil(t18) ? t18 : 0.0; })) > 0.0)) {
		collide_rimCapsule(X, B_, A_, margin_);
	}
	{
		return (X->collide_n > before_);
	}
}

// core/world.lua:345 world.dustRestitution
static double world_dustRestitution(Ctx *restrict X, double e_, double v_, double dustWork_) {
	double v2_ = (v_ * v_);
	if (((v_ >= 0.0) || (v2_ <= (2.0 * dustWork_)))) {
		{
			return 0.0;
		}
	}
	{
		return (e_ * sqrt((1.0 - ((2.0 * dustWork_) / v2_))));
	}
}

// core/world.lua:614 world.wake
static void world_wake(Ctx *restrict X, Body *b_) {
	if ((!(b_->awake) && !(b_->stat))) {
		X->world_epoch = (X->world_epoch + 1);
		b_->awake = 1;
		b_->everAwake = 1;
		b_->sleepTime = 0.0;
	}
}

// core/world.lua:875 world.rememberMotion
static void world_rememberMotion(Ctx *restrict X, Body *b_, int64_t i_) {
	{
		double t1 = b_->vx;
		double t2 = b_->vy;
		double t3 = b_->vz;
		X->world_OVX[IDX(i_, CAP_bodies)] = t1;
		X->world_OVY[IDX(i_, CAP_bodies)] = t2;
		X->world_OVZ[IDX(i_, CAP_bodies)] = t3;
	}
	if (((&X->world_tune)->contactMomentum > 0.0)) {
		{
			b_->gyroX = 0.0;
			b_->gyroY = 0.0;
			b_->gyroZ = 0.0;
		}
	}
	if (((&X->world_tune)->freeTurn > 0.0)) {
		{
			double t4 = b_->wx;
			double t5 = b_->wy;
			double t6 = b_->wz;
			X->world_OWX[IDX(i_, CAP_bodies)] = t4;
			X->world_OWY[IDX(i_, CAP_bodies)] = t5;
			X->world_OWZ[IDX(i_, CAP_bodies)] = t6;
		}
	}
}

// core/world.lua:909 world.airDrag
static void world_airDrag(Ctx *restrict X, World *w_, Body *b_, double dt_) {
	double k_ = b_->dragK;
	double rx_ = (w_->windX - b_->vx);
	double ry_ = (w_->windY - b_->vy);
	double rz_ = -(b_->vz);
	double kd_ = ((k_ * dt_) * sqrt((((rx_ * rx_) + (ry_ * ry_)) + (rz_ * rz_))));
	{
		double t1 = (b_->vx + (kd_ * rx_));
		double t2 = (b_->vy + (kd_ * ry_));
		double t3 = (b_->vz + (kd_ * rz_));
		b_->vx = t1;
		b_->vy = t2;
		b_->vz = t3;
	}
}

// core/world.lua:918 world.moveFree
static void world_moveFree(Ctx *restrict X, Body *b_, double vx_, double vy_, double vz_, double h_) {
	{
		double t1 = (b_->x + (((vx_ + b_->vx)) * h_));
		double t2 = (b_->y + (((vy_ + b_->vy)) * h_));
		double t3 = (b_->z + (((vz_ + b_->vz)) * h_));
		b_->x = t1;
		b_->y = t2;
		b_->z = t3;
	}
}

// core/world.lua:957 world.aeroTurn
static void world_aeroTurn(Ctx *restrict X, World *w_, Body *b_, double dt_) {
	double k_ = b_->aeroK;
	if ((!(!isnil(k_)) || (k_ == 0.0))) {
		return;
	}
	double vx_ = b_->vx;
	double vy_ = b_->vy;
	double vz_ = b_->vz;
	if (w_->windOn) {
		{
			double t1 = (vx_ - w_->windX);
			double t2 = (vy_ - w_->windY);
			vx_ = t1;
			vy_ = t2;
		}
	}
	double zx_ = b_->r13;
	double zy_ = b_->r23;
	double zz_ = b_->r33;
	double s_ = ((k_ * dt_) * ((((vx_ * zx_) + (vy_ * zy_)) + (vz_ * zz_))));
	double tx_ = (s_ * (((vy_ * zz_) - (vz_ * zy_))));
	double ty_ = (s_ * (((vz_ * zx_) - (vx_ * zz_))));
	double tz_ = (s_ * (((vx_ * zy_) - (vy_ * zx_))));
	b_->wx = (((b_->wx + (b_->i11 * tx_)) + (b_->i12 * ty_)) + (b_->i13 * tz_));
	b_->wy = (((b_->wy + (b_->i12 * tx_)) + (b_->i22 * ty_)) + (b_->i23 * tz_));
	b_->wz = (((b_->wz + (b_->i13 * tx_)) + (b_->i23 * ty_)) + (b_->i33 * tz_));
}

// core/world.lua:972 world.gyro
static void world_gyro(Ctx *restrict X, Body *b_, double dt_) {
	double r11_ = b_->r11;
	double r12_ = b_->r12;
	double r13_ = b_->r13;
	double r21_ = b_->r21;
	double r22_ = b_->r22;
	double r23_ = b_->r23;
	double r31_ = b_->r31;
	double r32_ = b_->r32;
	double r33_ = b_->r33;
	double wx_ = b_->wx;
	double wy_ = b_->wy;
	double wz_ = b_->wz;
	double ox_ = (((r11_ * wx_) + (r21_ * wy_)) + (r31_ * wz_));
	double oy_ = (((r12_ * wx_) + (r22_ * wy_)) + (r32_ * wz_));
	double oz_ = (((r13_ * wx_) + (r23_ * wy_)) + (r33_ * wz_));
	double Ix_ = b_->Ix;
	double Iy_ = b_->Iy;
	double Iz_ = b_->Iz;
	double ix_ = (Ix_ * ox_);
	double iy_ = (Iy_ * oy_);
	double iz_ = (Iz_ * oz_);
	double fx_ = (dt_ * (((oy_ * iz_) - (oz_ * iy_))));
	double fy_ = (dt_ * (((oz_ * ix_) - (ox_ * iz_))));
	double fz_ = (dt_ * (((ox_ * iy_) - (oy_ * ix_))));
	if (((((fx_ * fx_) + (fy_ * fy_)) + (fz_ * fz_)) < 1e-20)) {
		return;
	}
	double a11_ = Ix_;
	double a12_ = (dt_ * (((-(oz_) * Iy_) + iz_)));
	double a13_ = (dt_ * (((oy_ * Iz_) - iy_)));
	double a21_ = (dt_ * (((oz_ * Ix_) - iz_)));
	double a22_ = Iy_;
	double a23_ = (dt_ * (((-(ox_) * Iz_) + ix_)));
	double a31_ = (dt_ * (((-(oy_) * Ix_) + iy_)));
	double a32_ = (dt_ * (((ox_ * Iy_) - ix_)));
	double a33_ = Iz_;
	double c11_ = ((a22_ * a33_) - (a23_ * a32_));
	double c12_ = ((a23_ * a31_) - (a21_ * a33_));
	double c13_ = ((a21_ * a32_) - (a22_ * a31_));
	double det_ = (((a11_ * c11_) + (a12_ * c12_)) + (a13_ * c13_));
	if (((det_ < 1e-30) && (det_ > -(1e-30)))) {
		return;
	}
	double inv_ = (1.0 / det_);
	double dx_ = (((((c11_ * fx_) + ((((a13_ * a32_) - (a12_ * a33_))) * fy_)) + ((((a12_ * a23_) - (a13_ * a22_))) * fz_))) * inv_);
	double dy_ = (((((c12_ * fx_) + ((((a11_ * a33_) - (a13_ * a31_))) * fy_)) + ((((a13_ * a21_) - (a11_ * a23_))) * fz_))) * inv_);
	double dz_ = (((((c13_ * fx_) + ((((a12_ * a31_) - (a11_ * a32_))) * fy_)) + ((((a11_ * a22_) - (a12_ * a21_))) * fz_))) * inv_);
	{
		double t1 = (ox_ - dx_);
		double t2 = (oy_ - dy_);
		double t3 = (oz_ - dz_);
		ox_ = t1;
		oy_ = t2;
		oz_ = t3;
	}
	b_->wx = (((r11_ * ox_) + (r12_ * oy_)) + (r13_ * oz_));
	b_->wy = (((r21_ * ox_) + (r22_ * oy_)) + (r23_ * oz_));
	b_->wz = (((r31_ * ox_) + (r32_ * oy_)) + (r33_ * oz_));
}

// core/world.lua:1028 world.flightTurn
static void world_flightTurn(Ctx *restrict X, World *w_, Body *b_, double dt_, double n_, int useGyro_) {
	double parts_ = (&X->world_tune)->airSplit;
	if ((((parts_ > 0.0) && useGyro_) && same(b_->Ix, b_->Iy))) {
		double h_ = (dt_ / parts_);
		world_aeroTurn(X, w_, b_, (0.5 * h_));
		for (int64_t i_ = 1, e2 = (int64_t)floor(parts_); i_ <= e2; i_++) {
			body_freeTurn(X, b_, b_->wx, b_->wy, b_->wz, h_);
			world_aeroTurn(X, w_, b_, (((double)(i_) == parts_) ? (0.5 * h_) : h_));
		}
		return;
	}
	double hs_ = (dt_ / n_);
	double h_1 = (0.5 * hs_);
	double r11_ = b_->r11;
	double r12_ = b_->r12;
	double r13_ = b_->r13;
	double r21_ = b_->r21;
	double r22_ = b_->r22;
	double r23_ = b_->r23;
	double r31_ = b_->r31;
	double r32_ = b_->r32;
	double r33_ = b_->r33;
	double wx_ = b_->wx;
	double wy_ = b_->wy;
	double wz_ = b_->wz;
	double ox_ = (((r11_ * wx_) + (r21_ * wy_)) + (r31_ * wz_));
	double oy_ = (((r12_ * wx_) + (r22_ * wy_)) + (r32_ * wz_));
	double oz_ = (((r13_ * wx_) + (r23_ * wy_)) + (r33_ * wz_));
	double vx_ = b_->vx;
	double vy_ = b_->vy;
	double vz_ = b_->vz;
	if (w_->windOn) {
		{
			double t5 = (vx_ - w_->windX);
			double t6 = (vy_ - w_->windY);
			vx_ = t5;
			vy_ = t6;
		}
	}
	double ux_ = (((r11_ * vx_) + (r21_ * vy_)) + (r31_ * vz_));
	double uy_ = (((r12_ * vx_) + (r22_ * vy_)) + (r32_ * vz_));
	double uz_ = (((r13_ * vx_) + (r23_ * vy_)) + (r33_ * vz_));
	double ka_ = ((({ double t7 = b_->aeroK; !isnil(t7) ? t7 : 0.0; })) * hs_);
	double iIx_ = b_->iIx;
	double iIy_ = b_->iIy;
	double gz_ = (useGyro_ ? ((((b_->Ix - b_->Iz)) * iIx_) * hs_) : 0.0);
	double qw_ = b_->qw;
	double qx_ = b_->qx;
	double qy_ = b_->qy;
	double qz_ = b_->qz;
	for (int64_t __ = 1, e8 = (int64_t)floor(n_); __ <= e8; __++) {
		double s_ = (ka_ * uz_);
		{
			double t9 = (ox_ + ((s_ * uy_) * iIx_));
			double t10 = (oy_ - ((s_ * ux_) * iIy_));
			ox_ = t9;
			oy_ = t10;
		}
		double t_ = ((0.5 * gz_) * oz_);
		double d_ = (1.0 / ((1.0 + (t_ * t_))));
		double c_ = (((1.0 - (t_ * t_))) * d_);
		double sn_ = ((2.0 * t_) * d_);
		{
			double t11 = ((c_ * ox_) + (sn_ * oy_));
			double t12 = ((c_ * oy_) - (sn_ * ox_));
			ox_ = t11;
			oy_ = t12;
		}
		{
			double t13 = (qw_ - (h_1 * ((((qx_ * ox_) + (qy_ * oy_)) + (qz_ * oz_)))));
			double t14 = (qx_ + (h_1 * ((((qw_ * ox_) + (qy_ * oz_)) - (qz_ * oy_)))));
			double t15 = (qy_ + (h_1 * ((((qw_ * oy_) + (qz_ * ox_)) - (qx_ * oz_)))));
			double t16 = (qz_ + (h_1 * ((((qw_ * oz_) + (qx_ * oy_)) - (qy_ * ox_)))));
			qw_ = t13;
			qx_ = t14;
			qy_ = t15;
			qz_ = t16;
		}
		double cx_ = ((oy_ * uz_) - (oz_ * uy_));
		double cy_ = ((oz_ * ux_) - (ox_ * uz_));
		double cz_ = ((ox_ * uy_) - (oy_ * ux_));
		double ex_ = ((oy_ * cz_) - (oz_ * cy_));
		double ey_ = ((oz_ * cx_) - (ox_ * cz_));
		double ez_ = ((ox_ * cy_) - (oy_ * cx_));
		{
			double t17 = ((ux_ - (hs_ * cx_)) + ((h_1 * hs_) * ex_));
			double t18 = ((uy_ - (hs_ * cy_)) + ((h_1 * hs_) * ey_));
			double t19 = ((uz_ - (hs_ * cz_)) + ((h_1 * hs_) * ez_));
			ux_ = t17;
			uy_ = t18;
			uz_ = t19;
		}
	}
	double qn_ = sqrt(((((qw_ * qw_) + (qx_ * qx_)) + (qy_ * qy_)) + (qz_ * qz_)));
	if ((qn_ < 1e-12)) {
		{
			qw_ = 1.0;
			qx_ = 0.0;
			qy_ = 0.0;
			qz_ = 0.0;
		}
	} else {
		qn_ = (1.0 / qn_);
		{
			double t20 = (qw_ * qn_);
			double t21 = (qx_ * qn_);
			double t22 = (qy_ * qn_);
			double t23 = (qz_ * qn_);
			qw_ = t20;
			qx_ = t21;
			qy_ = t22;
			qz_ = t23;
		}
	}
	{
		double t24 = qw_;
		double t25 = qx_;
		double t26 = qy_;
		double t27 = qz_;
		b_->qw = t24;
		b_->qx = t25;
		b_->qy = t26;
		b_->qz = t27;
	}
	double xx_ = (qx_ * qx_);
	double yy_ = (qy_ * qy_);
	double zz_ = (qz_ * qz_);
	double xy_ = (qx_ * qy_);
	double xz_ = (qx_ * qz_);
	double yz_ = (qy_ * qz_);
	double xw_ = (qw_ * qx_);
	double yw_ = (qw_ * qy_);
	double zw_ = (qw_ * qz_);
	{
		double t28 = (1.0 - (2.0 * ((yy_ + zz_))));
		double t29 = (2.0 * ((xy_ - zw_)));
		double t30 = (2.0 * ((xz_ + yw_)));
		r11_ = t28;
		r12_ = t29;
		r13_ = t30;
	}
	{
		double t31 = (2.0 * ((xy_ + zw_)));
		double t32 = (1.0 - (2.0 * ((xx_ + zz_))));
		double t33 = (2.0 * ((yz_ - xw_)));
		r21_ = t31;
		r22_ = t32;
		r23_ = t33;
	}
	{
		double t34 = (2.0 * ((xz_ - yw_)));
		double t35 = (2.0 * ((yz_ + xw_)));
		double t36 = (1.0 - (2.0 * ((xx_ + yy_))));
		r31_ = t34;
		r32_ = t35;
		r33_ = t36;
	}
	{
		double t37 = r11_;
		double t38 = r12_;
		double t39 = r13_;
		double t40 = r21_;
		double t41 = r22_;
		double t42 = r23_;
		double t43 = r31_;
		double t44 = r32_;
		double t45 = r33_;
		b_->r11 = t37;
		b_->r12 = t38;
		b_->r13 = t39;
		b_->r21 = t40;
		b_->r22 = t41;
		b_->r23 = t42;
		b_->r31 = t43;
		b_->r32 = t44;
		b_->r33 = t45;
	}
	double ia_ = iIx_;
	double ic_ = iIy_;
	double ie_ = b_->iIz;
	b_->i11 = ((((r11_ * r11_) * ia_) + ((r12_ * r12_) * ic_)) + ((r13_ * r13_) * ie_));
	b_->i12 = ((((r11_ * r21_) * ia_) + ((r12_ * r22_) * ic_)) + ((r13_ * r23_) * ie_));
	b_->i13 = ((((r11_ * r31_) * ia_) + ((r12_ * r32_) * ic_)) + ((r13_ * r33_) * ie_));
	b_->i22 = ((((r21_ * r21_) * ia_) + ((r22_ * r22_) * ic_)) + ((r23_ * r23_) * ie_));
	b_->i23 = ((((r21_ * r31_) * ia_) + ((r22_ * r32_) * ic_)) + ((r23_ * r33_) * ie_));
	b_->i33 = ((((r31_ * r31_) * ia_) + ((r32_ * r32_) * ic_)) + ((r33_ * r33_) * ie_));
	b_->wx = (((r11_ * ox_) + (r12_ * oy_)) + (r13_ * oz_));
	b_->wy = (((r21_ * ox_) + (r22_ * oy_)) + (r23_ * oz_));
	b_->wz = (((r31_ * ox_) + (r32_ * oy_)) + (r33_ * oz_));
}

// core/world.lua:1115 world.pointed
static double world_pointed(Ctx *restrict X, Body *b_) {
	if ((b_->shape == 1)) {
		double m_ = dmax(dmax(fabs(b_->r31), fabs(b_->r32)), fabs(b_->r33));
		{
			return dmin(1.0, (((1.0 - m_)) / ((1.0 - (sqrt((double)(0.5)))))));
		}
	}
	{
		return dmin(1.0, (fabs(b_->r33) / (sqrt((double)(0.5)))));
	}
}

// core/world.lua:1165 world.factorPatch
static void world_factorPatch(Ctx *restrict X, Mat *matrix_, Lu *lu_, double n_) {
	for (int64_t row_ = 1, e1 = (int64_t)floor(n_); row_ <= e1; row_++) {
		int64_t dst_ = (int64_t)((uint64_t)(((row_ - 1))) * (uint64_t)((8)));
		int64_t src_ = (int64_t)((uint64_t)(((X->world_MI[IDX(row_, CAP_small)] - 1))) * (uint64_t)((8)));
		for (int64_t col_ = 1, e2 = (int64_t)floor(n_); col_ <= e2; col_++) {
			lu_->v[IDX((dst_ + col_), CAP_small)] = matrix_->v[IDX((src_ + X->world_MI[IDX(col_, CAP_small)]), CAP_small)];
		}
		lu_->v[IDX((dst_ + row_), CAP_small)] = ((lu_->v[IDX((dst_ + row_), CAP_small)] * ((1.0 + (1e-6)))) + 1e-12);
	}
	for (int64_t c_ = 1, e3 = (int64_t)floor(n_); c_ <= e3; c_++) {
		int64_t base_ = (int64_t)((uint64_t)(((c_ - 1))) * (uint64_t)((8)));
		int64_t p_ = c_;
		double pv_ = fabs(lu_->v[IDX((base_ + c_), CAP_small)]);
		for (int64_t row_1 = (c_ + 1), e4 = (int64_t)floor(n_); row_1 <= e4; row_1++) {
			double v_ = fabs(lu_->v[IDX(((int64_t)((uint64_t)(((row_1 - 1))) * (uint64_t)((8))) + c_), CAP_small)]);
			if ((v_ > pv_)) {
				{
					int64_t t5 = row_1;
					double t6 = v_;
					p_ = t5;
					pv_ = t6;
				}
			}
		}
		lu_->pivots[IDX(c_, CAP_small)] = (double)(p_);
		if ((p_ != c_)) {
			int64_t other_ = (int64_t)((uint64_t)(((p_ - 1))) * (uint64_t)((8)));
			for (int64_t j_ = c_, e7 = (int64_t)floor(n_); j_ <= e7; j_++) {
				{
					double t8 = lu_->v[IDX((other_ + j_), CAP_small)];
					double t9 = lu_->v[IDX((base_ + j_), CAP_small)];
					lu_->v[IDX((base_ + j_), CAP_small)] = t8;
					lu_->v[IDX((other_ + j_), CAP_small)] = t9;
				}
			}
		}
		double d_ = lu_->v[IDX((base_ + c_), CAP_small)];
		for (int64_t row_2 = (c_ + 1), e10 = (int64_t)floor(n_); row_2 <= e10; row_2++) {
			int64_t off_ = (int64_t)((uint64_t)(((row_2 - 1))) * (uint64_t)((8)));
			double f_ = (lu_->v[IDX((off_ + c_), CAP_small)] / d_);
			lu_->v[IDX((off_ + c_), CAP_small)] = f_;
			if ((f_ != 0.0)) {
				for (int64_t j_1 = (c_ + 1), e11 = (int64_t)floor(n_); j_1 <= e11; j_1++) {
					lu_->v[IDX((off_ + j_1), CAP_small)] = (lu_->v[IDX((off_ + j_1), CAP_small)] - (f_ * lu_->v[IDX((base_ + j_1), CAP_small)]));
				}
			}
		}
	}
}

// core/world.lua:1198 world.preparePatch
static void world_preparePatch(Ctx *restrict X, Rec *h_) {
	double n_ = h_->v[IDX((64), 84)];
	Body *b_ = ((h_->v[IDX((3), 84)] == 2.0) ? h_->b : NULL);
	Mat *MK_ = (&h_->matrix);
	if (!((MK_) != NULL)) {
	}
	double im2_ = (h_->a->im + (({ double t1 = ((b_) != NULL ? b_->im : NIL); !isnil(t1) ? t1 : 0.0; })));
	for (int64_t k_ = 1, e2 = (int64_t)floor(n_); k_ <= e2; k_++) {
		Rec *rk_ = X->world_REC[IDX((int64_t)(h_->v[IDX((((65) + k_) - 1), 84)]), CAP_contacts)];
		rk_->rimFeedback = NIL;
		if (((((&X->world_tune)->pairDisk > 0.0) && (h_->v[IDX((3), 84)] == 1.0)) && (h_->a->shape == 2))) {
			double cx_ = ((rk_->v[IDX((14), 84)] * rk_->v[IDX((23), 84)]) + (rk_->v[IDX((15), 84)] * rk_->v[IDX((24), 84)]));
			double cy_ = ((rk_->v[IDX((14), 84)] * rk_->v[IDX((29), 84)]) + (rk_->v[IDX((15), 84)] * rk_->v[IDX((30), 84)]));
			double scale_ = (rk_->v[IDX((56), 84)] * rk_->v[IDX((50), 84)]);
			rk_->rimFeedback = sqrt((1.0 + ((scale_ * scale_) * (((cx_ * cx_) + (cy_ * cy_))))));
		}
		for (int64_t j_ = k_, e3 = (int64_t)floor(n_); j_ <= e3; j_++) {
			Rec *rj_ = X->world_REC[IDX((int64_t)(h_->v[IDX((((65) + j_) - 1), 84)]), CAP_contacts)];
			double v_ = ((((im2_ * ((((rk_->v[IDX((5), 84)] * rj_->v[IDX((5), 84)]) + (rk_->v[IDX((6), 84)] * rj_->v[IDX((6), 84)])) + (rk_->v[IDX((7), 84)] * rj_->v[IDX((7), 84)])))) + (rk_->v[IDX((14), 84)] * rj_->v[IDX((17), 84)])) + (rk_->v[IDX((15), 84)] * rj_->v[IDX((18), 84)])) + (rk_->v[IDX((16), 84)] * rj_->v[IDX((19), 84)]));
			if ((b_) != NULL) {
				v_ = (((v_ + (rk_->v[IDX((32), 84)] * rj_->v[IDX((35), 84)])) + (rk_->v[IDX((33), 84)] * rj_->v[IDX((36), 84)])) + (rk_->v[IDX((34), 84)] * rj_->v[IDX((37), 84)]));
			}
			{
				double t4 = v_;
				double t5 = v_;
				MK_->v[IDX(((int64_t)((uint64_t)(((k_ - 1))) * (uint64_t)((8))) + j_), CAP_small)] = t4;
				MK_->v[IDX(((int64_t)((uint64_t)(((j_ - 1))) * (uint64_t)((8))) + k_), CAP_small)] = t5;
			}
		}
	}
	for (int64_t k_1 = 1, e6 = (int64_t)floor(n_); k_1 <= e6; k_1++) {
		X->world_MI[IDX(k_1, CAP_small)] = k_1;
	}
	world_factorPatch(X, MK_, (&MK_->full), n_);
}

// core/world.lua:1238 world.crossMass
static double world_crossMass(Ctx *restrict X, Frame *b_, double x_, double y_, double z_, double u_, double v_, double w_) {
	{
		return (((x_ * ((((b_->i11 * u_) + (b_->i12 * v_)) + (b_->i13 * w_)))) + (y_ * ((((b_->i12 * u_) + (b_->i22 * v_)) + (b_->i23 * w_))))) + (z_ * ((((b_->i13 * u_) + (b_->i23 * v_)) + (b_->i33 * w_)))));
	}
}

// core/world.lua:1246 world.tangentChange
static double world_tangentChange(Ctx *restrict X, double dm_, double dx_, double dy_) {
	if ((((&X->world_tune)->pairDisk > 0.0) || ((&X->world_tune)->groundDisk > 0.0))) {
		double d2_ = ((dx_ * dx_) + (dy_ * dy_));
		if ((d2_ > (dm_ * dm_))) {
			{
				return sqrt(d2_);
			}
		}
		{
			return dm_;
		}
	}
	{
		return dmax(dmax(dm_, fabs(dx_)), fabs(dy_));
	}
}

// core/world.lua:1255 world.solveManifold
static double world_solveManifold(Ctx *restrict X, int64_t tk_, Rec *h_) {
	double n_ = h_->v[IDX((64), 84)];
	double kind_ = h_->v[IDX((3), 84)];
	Body *a_ = h_->a;
	Body *b_ = ({ Body *t1 = (((kind_ == 2.0)) ? h_->b : NULL); (t1) != NULL ? t1 : NULL; });
	double dm_ = 0.0;
	double ima_ = a_->im;
	double avx_ = a_->vx;
	double avy_ = a_->vy;
	double avz_ = a_->vz;
	double awx_ = a_->wx;
	double awy_ = a_->wy;
	double awz_ = a_->wz;
	double imb_ = 0.0;
	double bvx_ = 0.0;
	double bvy_ = 0.0;
	double bvz_ = 0.0;
	double bwx_ = 0.0;
	double bwy_ = 0.0;
	double bwz_ = 0.0;
	if ((b_) != NULL) {
		{
			double t2 = b_->im;
			double t3 = b_->vx;
			double t4 = b_->vy;
			double t5 = b_->vz;
			double t6 = b_->wx;
			double t7 = b_->wy;
			double t8 = b_->wz;
			imb_ = t2;
			bvx_ = t3;
			bvy_ = t4;
			bvz_ = t5;
			bwx_ = t6;
			bwy_ = t7;
			bwz_ = t8;
		}
	}
	for (int64_t q_ = 0, e9 = (int64_t)floor((n_ - 1.0)); q_ <= e9; q_++) {
		Rec *r_ = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_), 84)]), CAP_contacts)];
		double nx_ = r_->v[IDX((5), 84)];
		double ny_ = r_->v[IDX((6), 84)];
		double nz_ = r_->v[IDX((7), 84)];
		double vn_ = ((((((((avx_ - bvx_)) * nx_) + (((avy_ - bvy_)) * ny_)) + (((avz_ - bvz_)) * nz_)) + (awx_ * r_->v[IDX((14), 84)])) + (awy_ * r_->v[IDX((15), 84)])) + (awz_ * r_->v[IDX((16), 84)]));
		if ((b_) != NULL) {
			vn_ = (((vn_ - (bwx_ * r_->v[IDX((32), 84)])) - (bwy_ * r_->v[IDX((33), 84)])) - (bwz_ * r_->v[IDX((34), 84)]));
		}
		if (((X->world_AT_ON && (tk_ == (53))) && (kind_ == 1.0))) {
			double own_ = (r_->v[IDX((58), 84)] / r_->v[IDX((50), 84)]);
			if ((own_ <= X->world_RS_IN)) {
				double u_ = (vn_ - own_);
				if ((u_ < r_->v[IDX((63), 84)])) {
					r_->v[IDX((63), 84)] = u_;
				}
			}
		}
		{
			double t10 = vn_;
			double t11 = r_->v[IDX((58), 84)];
			X->world_MV[IDX((q_ + 1), CAP_small)] = t10;
			X->world_ML0[IDX((q_ + 1), CAP_small)] = t11;
		}
	}
	Mat *MK_ = (&h_->matrix);
	for (int64_t k_ = 1, e12 = (int64_t)floor(n_); k_ <= e12; k_++) {
		double v_ = X->world_MV[IDX(k_, CAP_small)];
		for (int64_t j_ = 1, e13 = (int64_t)floor(n_); j_ <= e13; j_++) {
			v_ = (v_ - (MK_->v[IDX(((int64_t)((uint64_t)(((k_ - 1))) * (uint64_t)((8))) + j_), CAP_small)] * X->world_ML0[IDX(j_, CAP_small)]));
		}
		X->world_MF[IDX(k_, CAP_small)] = (X->world_REC[IDX((int64_t)(h_->v[IDX((((65) + k_) - 1), 84)]), CAP_contacts)]->v[IDX(tk_, 84)] - v_);
		X->world_MA[IDX(k_, CAP_small)] = 1;
	}
	double fast_ = ((2.0 * n_) + 2.0);
	double best_ = HUGE_VAL;
	double limit_ = (fast_ + (double)(((int64_t)((uint64_t)(1) << ((int64_t)(n_))))));
	for (int64_t pass_ = 1, e14 = (int64_t)floor(limit_); pass_ <= e14; pass_++) {
		if (((double)(pass_) > fast_)) {
			double mask_ = (((double)(pass_) - fast_) - 1.0);
			for (int64_t k_1 = 1, e15 = (int64_t)floor(n_); k_1 <= e15; k_1++) {
				X->world_MA[IDX(k_1, CAP_small)] = ((((int64_t)(mask_) & ((int64_t)((uint64_t)(1) << (((k_1 - 1))))))) != 0);
			}
		}
		int64_t na_ = 0;
		for (int64_t k_2 = 1, e16 = (int64_t)floor(n_); k_2 <= e16; k_2++) {
			if (X->world_MA[IDX(k_2, CAP_small)]) {
				na_ = (na_ + 1);
				X->world_MI[IDX(na_, CAP_small)] = k_2;
			}
		}
		Lu *lu_ = (&MK_->full);
		if (((double)(na_) != n_)) {
			lu_ = (&X->world_MS);
			world_factorPatch(X, MK_, lu_, (double)(na_));
		}
		for (int64_t c_ = 1, e18 = na_; c_ <= e18; c_++) {
			X->world_MB[IDX(c_, CAP_small)] = X->world_MF[IDX(X->world_MI[IDX(c_, CAP_small)], CAP_small)];
		}
		for (int64_t c_1 = 1, e19 = na_; c_1 <= e19; c_1++) {
			double p_ = lu_->pivots[IDX(c_1, CAP_small)];
			if ((p_ != (double)(c_1))) {
				{
					double t20 = X->world_MB[IDX((int64_t)(p_), CAP_small)];
					double t21 = X->world_MB[IDX(c_1, CAP_small)];
					X->world_MB[IDX(c_1, CAP_small)] = t20;
					X->world_MB[IDX((int64_t)(p_), CAP_small)] = t21;
				}
			}
			for (int64_t row_ = (c_1 + 1), e22 = na_; row_ <= e22; row_++) {
				double f_ = lu_->v[IDX(((int64_t)((uint64_t)(((row_ - 1))) * (uint64_t)((8))) + c_1), CAP_small)];
				if ((f_ != 0.0)) {
					X->world_MB[IDX(row_, CAP_small)] = (X->world_MB[IDX(row_, CAP_small)] - (f_ * X->world_MB[IDX(c_1, CAP_small)]));
				}
			}
		}
		for (int64_t c_2 = na_, e23 = 1; c_2 >= e23; c_2--) {
			double v_1 = X->world_MB[IDX(c_2, CAP_small)];
			for (int64_t c2_ = (c_2 + 1), e24 = na_; c2_ <= e24; c2_++) {
				v_1 = (v_1 - (lu_->v[IDX(((int64_t)((uint64_t)(((c_2 - 1))) * (uint64_t)((8))) + c2_), CAP_small)] * X->world_MB[IDX(c2_, CAP_small)]));
			}
			X->world_MB[IDX(c_2, CAP_small)] = (v_1 / lu_->v[IDX(((int64_t)((uint64_t)(((c_2 - 1))) * (uint64_t)((8))) + c_2), CAP_small)]);
		}
		for (int64_t k_3 = 1, e25 = (int64_t)floor(n_); k_3 <= e25; k_3++) {
			X->world_ML[IDX(k_3, CAP_small)] = 0.0;
		}
		double worst_ = 0.0;
		int64_t wk_ = 0;
		for (int64_t a1_ = 1, e26 = na_; a1_ <= e26; a1_++) {
			int64_t k_4 = X->world_MI[IDX(a1_, CAP_small)];
			X->world_ML[IDX(k_4, CAP_small)] = X->world_MB[IDX(a1_, CAP_small)];
			if ((X->world_MB[IDX(a1_, CAP_small)] < worst_)) {
				{
					double t27 = X->world_MB[IDX(a1_, CAP_small)];
					int64_t t28 = k_4;
					worst_ = t27;
					wk_ = t28;
				}
			}
		}
		if ((wk_ > 0)) {
			X->world_MA[IDX(wk_, CAP_small)] = 0;
		} else {
			double sink_ = -(1e-9);
			int64_t sk_ = 0;
			for (int64_t k_5 = 1, e29 = (int64_t)floor(n_); k_5 <= e29; k_5++) {
				if (!(X->world_MA[IDX(k_5, CAP_small)])) {
					double v_2 = -(X->world_MF[IDX(k_5, CAP_small)]);
					for (int64_t j_1 = 1, e30 = (int64_t)floor(n_); j_1 <= e30; j_1++) {
						v_2 = (v_2 + (MK_->v[IDX(((int64_t)((uint64_t)(((k_5 - 1))) * (uint64_t)((8))) + j_1), CAP_small)] * X->world_ML[IDX(j_1, CAP_small)]));
					}
					if ((v_2 < sink_)) {
						{
							double t31 = v_2;
							int64_t t32 = k_5;
							sink_ = t31;
							sk_ = t32;
						}
					}
				}
			}
			if ((sk_ == 0)) {
				break;
			}
			if ((((double)(pass_) > fast_) && (-(sink_) < best_))) {
				best_ = -(sink_);
				for (int64_t k_6 = 1, e33 = (int64_t)floor(n_); k_6 <= e33; k_6++) {
					X->world_MV[IDX(k_6, CAP_small)] = X->world_ML[IDX(k_6, CAP_small)];
				}
			}
			X->world_MA[IDX(sk_, CAP_small)] = 1;
		}
		if (((double)(pass_) == limit_)) {
			for (int64_t k_7 = 1, e34 = (int64_t)floor(n_); k_7 <= e34; k_7++) {
				X->world_ML[IDX(k_7, CAP_small)] = X->world_MV[IDX(k_7, CAP_small)];
			}
		}
	}
	for (int64_t q_1 = 0, e35 = (int64_t)floor((n_ - 1.0)); q_1 <= e35; q_1++) {
		Rec *r_1 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_1), 84)]), CAP_contacts)];
		double nx_1 = r_1->v[IDX((5), 84)];
		double ny_1 = r_1->v[IDX((6), 84)];
		double nz_1 = r_1->v[IDX((7), 84)];
		double lam_ = X->world_ML[IDX((q_1 + 1), CAP_small)];
		if ((lam_ < 0.0)) {
			lam_ = 0.0;
		}
		double old_ = r_1->v[IDX((58), 84)];
		if (!isnil(r_1->rimFeedback)) {
			lam_ = (old_ + (((lam_ - old_)) / r_1->rimFeedback));
		}
		r_1->v[IDX((58), 84)] = lam_;
		if ((lam_ > r_1->v[IDX((61), 84)])) {
			r_1->v[IDX((61), 84)] = lam_;
		}
		double d_ = (lam_ - old_);
		if ((d_ != 0.0)) {
			if ((d_ > dm_)) {
				dm_ = d_;
			} else if ((-(d_) > dm_)) {
				dm_ = -(d_);
			}
			{
				double t36 = (avx_ + ((ima_ * d_) * nx_1));
				double t37 = (avy_ + ((ima_ * d_) * ny_1));
				double t38 = (avz_ + ((ima_ * d_) * nz_1));
				avx_ = t36;
				avy_ = t37;
				avz_ = t38;
			}
			{
				double t39 = (awx_ + (d_ * r_1->v[IDX((17), 84)]));
				double t40 = (awy_ + (d_ * r_1->v[IDX((18), 84)]));
				double t41 = (awz_ + (d_ * r_1->v[IDX((19), 84)]));
				awx_ = t39;
				awy_ = t40;
				awz_ = t41;
			}
			if ((b_) != NULL) {
				{
					double t42 = (bvx_ - ((imb_ * d_) * nx_1));
					double t43 = (bvy_ - ((imb_ * d_) * ny_1));
					double t44 = (bvz_ - ((imb_ * d_) * nz_1));
					bvx_ = t42;
					bvy_ = t43;
					bvz_ = t44;
				}
				{
					double t45 = (bwx_ - (d_ * r_1->v[IDX((35), 84)]));
					double t46 = (bwy_ - (d_ * r_1->v[IDX((36), 84)]));
					double t47 = (bwz_ - (d_ * r_1->v[IDX((37), 84)]));
					bwx_ = t45;
					bwy_ = t46;
					bwz_ = t47;
				}
			}
		}
	}
	if (!isnil(((kind_ == 1.0) ? a_->sideRadius : NIL))) {
		double total_ = 0.0;
		for (int64_t i_ = 1, e48 = (int64_t)floor(n_); i_ <= e48; i_++) {
			total_ = (total_ + X->world_REC[IDX((int64_t)(h_->v[IDX((((65) + i_) - 1), 84)]), CAP_contacts)]->v[IDX((58), 84)]);
		}
		double vx_ = avx_;
		double vy_ = avy_;
		double wx_ = awx_;
		double wy_ = awy_;
		double wz_ = awz_;
		for (int64_t q_2 = 0, e49 = (int64_t)floor((n_ - 1.0)); q_2 <= e49; q_2++) {
			Rec *r_2 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_2), 84)]), CAP_contacts)];
			double o1_ = r_2->v[IDX((59), 84)];
			double o2_ = r_2->v[IDX((60), 84)];
			double lam_1 = r_2->v[IDX((58), 84)];
			double l1_ = 0.0;
			double l2_ = 0.0;
			if ((lam_1 > 0.0)) {
				double v1_ = ((vx_ + (wy_ * r_2->v[IDX((21), 84)])) + (wz_ * r_2->v[IDX((22), 84)]));
				double v2_ = ((vy_ + (wx_ * r_2->v[IDX((26), 84)])) + (wz_ * r_2->v[IDX((28), 84)]));
				double cross_ = ((r_2->v[IDX((21), 84)] * r_2->v[IDX((30), 84)]) + (r_2->v[IDX((22), 84)] * r_2->v[IDX((31), 84)]));
				double share_ = (lam_1 / total_);
				{
					struct R_world_disk t50 = world_disk(X, (1.0 / r_2->v[IDX((51), 84)]), (1.0 / r_2->v[IDX((52), 84)]), cross_, o1_, o2_, (v1_ * share_), (v2_ * share_), (r_2->v[IDX((56), 84)] * lam_1));
					l1_ = t50.v1;
					l2_ = t50.v2;
				}
			}
			{
				double t52 = l1_;
				double t53 = l2_;
				r_2->v[IDX((59), 84)] = t52;
				r_2->v[IDX((60), 84)] = t53;
			}
			double d1_ = (l1_ - o1_);
			double d2_ = (l2_ - o2_);
			if (((d1_ != 0.0) || (d2_ != 0.0))) {
				dm_ = world_tangentChange(X, dm_, d1_, d2_);
				{
					double t55 = (avx_ + (ima_ * d1_));
					double t56 = (avy_ + (ima_ * d2_));
					avx_ = t55;
					avy_ = t56;
				}
				awx_ = ((awx_ + (d1_ * r_2->v[IDX((23), 84)])) + (d2_ * r_2->v[IDX((29), 84)]));
				awy_ = ((awy_ + (d1_ * r_2->v[IDX((24), 84)])) + (d2_ * r_2->v[IDX((30), 84)]));
				awz_ = ((awz_ + (d1_ * r_2->v[IDX((25), 84)])) + (d2_ * r_2->v[IDX((31), 84)]));
			}
		}
		{
			double t57 = avx_;
			double t58 = avy_;
			double t59 = avz_;
			double t60 = awx_;
			double t61 = awy_;
			double t62 = awz_;
			a_->vx = t57;
			a_->vy = t58;
			a_->vz = t59;
			a_->wx = t60;
			a_->wy = t61;
			a_->wz = t62;
		}
		{
			return dm_;
		}
	}
	if (!isnil((!isnil(((b_) != NULL ? a_->sideRadius : NIL)) ? b_->sideRadius : NIL))) {
		double total_1 = 0.0;
		for (int64_t q_3 = 0, e63 = (int64_t)floor((n_ - 1.0)); q_3 <= e63; q_3++) {
			total_1 = (total_1 + X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_3), 84)]), CAP_contacts)]->v[IDX((58), 84)]);
		}
		double vx_1 = (avx_ - bvx_);
		double vy_1 = (avy_ - bvy_);
		double vz_ = (avz_ - bvz_);
		double x_ = awx_;
		double y_ = awy_;
		double z_ = awz_;
		double u_1 = bwx_;
		double v_3 = bwy_;
		double w_ = bwz_;
		for (int64_t q_4 = 0, e64 = (int64_t)floor((n_ - 1.0)); q_4 <= e64; q_4++) {
			Rec *r_3 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_4), 84)]), CAP_contacts)];
			double n1_ = r_3->v[IDX((8), 84)];
			double n2_ = r_3->v[IDX((9), 84)];
			double n3_ = r_3->v[IDX((10), 84)];
			double m1_ = r_3->v[IDX((11), 84)];
			double m2_ = r_3->v[IDX((12), 84)];
			double m3_ = r_3->v[IDX((13), 84)];
			double o1_1 = r_3->v[IDX((59), 84)];
			double o2_1 = r_3->v[IDX((60), 84)];
			double l1_1 = 0.0;
			double l2_1 = 0.0;
			double lam_2 = r_3->v[IDX((58), 84)];
			if ((lam_2 > 0.0)) {
				double v1_1 = (((((((((vx_1 * n1_) + (vy_1 * n2_)) + (vz_ * n3_)) + (x_ * r_3->v[IDX((20), 84)])) + (y_ * r_3->v[IDX((21), 84)])) + (z_ * r_3->v[IDX((22), 84)])) - (u_1 * r_3->v[IDX((38), 84)])) - (v_3 * r_3->v[IDX((39), 84)])) - (w_ * r_3->v[IDX((40), 84)]));
				double v2_1 = (((((((((vx_1 * m1_) + (vy_1 * m2_)) + (vz_ * m3_)) + (x_ * r_3->v[IDX((26), 84)])) + (y_ * r_3->v[IDX((27), 84)])) + (z_ * r_3->v[IDX((28), 84)])) - (u_1 * r_3->v[IDX((44), 84)])) - (v_3 * r_3->v[IDX((45), 84)])) - (w_ * r_3->v[IDX((46), 84)]));
				double share_1 = (lam_2 / total_1);
				{
					struct R_world_point t65 = world_point(X, r_3, lam_2, o1_1, o2_1, (v1_1 * share_1), (v2_1 * share_1));
					l1_1 = t65.v1;
					l2_1 = t65.v2;
				}
			}
			{
				double t67 = l1_1;
				double t68 = l2_1;
				r_3->v[IDX((59), 84)] = t67;
				r_3->v[IDX((60), 84)] = t68;
			}
			double d1_1 = (l1_1 - o1_1);
			double d2_1 = (l2_1 - o2_1);
			if (((d1_1 != 0.0) || (d2_1 != 0.0))) {
				dm_ = dmax(dm_, sqrt(((d1_1 * d1_1) + (d2_1 * d2_1))));
				double dx_ = ((d1_1 * n1_) + (d2_1 * m1_));
				double dy_ = ((d1_1 * n2_) + (d2_1 * m2_));
				double dz_ = ((d1_1 * n3_) + (d2_1 * m3_));
				{
					double t69 = (avx_ + (ima_ * dx_));
					double t70 = (avy_ + (ima_ * dy_));
					double t71 = (avz_ + (ima_ * dz_));
					avx_ = t69;
					avy_ = t70;
					avz_ = t71;
				}
				{
					double t72 = (bvx_ - (imb_ * dx_));
					double t73 = (bvy_ - (imb_ * dy_));
					double t74 = (bvz_ - (imb_ * dz_));
					bvx_ = t72;
					bvy_ = t73;
					bvz_ = t74;
				}
				awx_ = ((awx_ + (d1_1 * r_3->v[IDX((23), 84)])) + (d2_1 * r_3->v[IDX((29), 84)]));
				awy_ = ((awy_ + (d1_1 * r_3->v[IDX((24), 84)])) + (d2_1 * r_3->v[IDX((30), 84)]));
				awz_ = ((awz_ + (d1_1 * r_3->v[IDX((25), 84)])) + (d2_1 * r_3->v[IDX((31), 84)]));
				bwx_ = ((bwx_ - (d1_1 * r_3->v[IDX((41), 84)])) - (d2_1 * r_3->v[IDX((47), 84)]));
				bwy_ = ((bwy_ - (d1_1 * r_3->v[IDX((42), 84)])) - (d2_1 * r_3->v[IDX((48), 84)]));
				bwz_ = ((bwz_ - (d1_1 * r_3->v[IDX((43), 84)])) - (d2_1 * r_3->v[IDX((49), 84)]));
			}
		}
		{
			double t75 = avx_;
			double t76 = avy_;
			double t77 = avz_;
			double t78 = awx_;
			double t79 = awy_;
			double t80 = awz_;
			a_->vx = t75;
			a_->vy = t76;
			a_->vz = t77;
			a_->wx = t78;
			a_->wy = t79;
			a_->wz = t80;
		}
		{
			double t81 = bvx_;
			double t82 = bvy_;
			double t83 = bvz_;
			double t84 = bwx_;
			double t85 = bwy_;
			double t86 = bwz_;
			b_->vx = t81;
			b_->vy = t82;
			b_->vz = t83;
			b_->wx = t84;
			b_->wy = t85;
			b_->wz = t86;
		}
		{
			return dm_;
		}
	}
	Frame *fa_ = (Frame *)(a_);
	Frame *fb_ = (Frame *)(b_);
	if (((&X->world_tune)->contactFrame > 0.0)) {
		{
			Frame *t87 = (&a_->manifoldFrame);
			Frame *t88 = ((b_) != NULL ? (&b_->manifoldFrame) : NULL);
			fa_ = t87;
			fb_ = t88;
		}
	}
	double S_ = 0.0;
	double cx_ = 0.0;
	double cy_ = 0.0;
	double cz_ = 0.0;
	double mu_ = 0.0;
	double L1o_ = 0.0;
	double L2o_ = 0.0;
	double sc_ = 0.0;
	for (int64_t q_5 = 0, e89 = (int64_t)floor((n_ - 1.0)); q_5 <= e89; q_5++) {
		Rec *r_4 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_5), 84)]), CAP_contacts)];
		double lam_3 = r_4->v[IDX((58), 84)];
		S_ = (S_ + lam_3);
		{
			double t90 = (cx_ + (lam_3 * r_4->v[IDX((74), 84)]));
			double t91 = (cy_ + (lam_3 * r_4->v[IDX((75), 84)]));
			double t92 = (cz_ + (lam_3 * r_4->v[IDX((76), 84)]));
			cx_ = t90;
			cy_ = t91;
			cz_ = t92;
		}
		sc_ = (sc_ + (lam_3 * r_4->v[IDX((79), 84)]));
		mu_ = (mu_ + (lam_3 * r_4->v[IDX((56), 84)]));
		{
			double t93 = (L1o_ + r_4->v[IDX((59), 84)]);
			double t94 = (L2o_ + r_4->v[IDX((60), 84)]);
			L1o_ = t93;
			L2o_ = t94;
		}
	}
	double nx_2 = h_->v[IDX((5), 84)];
	double ny_2 = h_->v[IDX((6), 84)];
	double nz_2 = h_->v[IDX((7), 84)];
	double t1x_ = h_->v[IDX((8), 84)];
	double t1y_ = h_->v[IDX((9), 84)];
	double t1z_ = h_->v[IDX((10), 84)];
	double t2x_ = h_->v[IDX((11), 84)];
	double t2y_ = h_->v[IDX((12), 84)];
	double t2z_ = h_->v[IDX((13), 84)];
	double L1_ = 0.0;
	double L2_ = 0.0;
	double T_ = 0.0;
	double wnx_ = 0.0;
	double wny_ = 0.0;
	double wnz_ = 0.0;
	double vnx_ = 0.0;
	double vny_ = 0.0;
	double vnz_ = 0.0;
	if ((S_ > 0.0)) {
		{
			double t95 = (cx_ / S_);
			double t96 = (cy_ / S_);
			double t97 = (cz_ / S_);
			double t98 = (mu_ / S_);
			double t99 = (sc_ / S_);
			cx_ = t95;
			cy_ = t96;
			cz_ = t97;
			mu_ = t98;
			sc_ = t99;
		}
		double rax_ = (cx_ - fa_->x);
		double ray_ = (cy_ - fa_->y);
		double raz_ = (cz_ - fa_->z);
		double dvx_ = ((avx_ + (awy_ * raz_)) - (awz_ * ray_));
		double dvy_ = ((avy_ + (awz_ * rax_)) - (awx_ * raz_));
		double dvz_ = ((avz_ + (awx_ * ray_)) - (awy_ * rax_));
		double rbx_ = 0.0;
		double rby_ = 0.0;
		double rbz_ = 0.0;
		if ((b_) != NULL) {
			{
				double t100 = ((cx_ - (nx_2 * sc_)) - fb_->x);
				double t101 = ((cy_ - (ny_2 * sc_)) - fb_->y);
				double t102 = ((cz_ - (nz_2 * sc_)) - fb_->z);
				rbx_ = t100;
				rby_ = t101;
				rbz_ = t102;
			}
			dvx_ = (dvx_ - (((bvx_ + (bwy_ * rbz_)) - (bwz_ * rby_))));
			dvy_ = (dvy_ - (((bvy_ + (bwz_ * rbx_)) - (bwx_ * rbz_))));
			dvz_ = (dvz_ - (((bvz_ + (bwx_ * rby_)) - (bwy_ * rbx_))));
		}
		double v1_2 = (((dvx_ * t1x_) + (dvy_ * t1y_)) + (dvz_ * t1z_));
		double v2_2 = (((dvx_ * t2x_) + (dvy_ * t2y_)) + (dvz_ * t2z_));
		double i11_ = fa_->i11;
		double i12_ = fa_->i12;
		double i13_ = fa_->i13;
		double i22_ = fa_->i22;
		double i23_ = fa_->i23;
		double i33_ = fa_->i33;
		double jx_ = ((ray_ * t1z_) - (raz_ * t1y_));
		double jy_ = ((raz_ * t1x_) - (rax_ * t1z_));
		double jz_ = ((rax_ * t1y_) - (ray_ * t1x_));
		int joint_ = ((&X->world_tune)->pairDisk > 0.0);
		double x1_ = jx_;
		double y1_ = jy_;
		double z1_ = jz_;
		double k1_ = (((ima_ + (jx_ * ((((i11_ * jx_) + (i12_ * jy_)) + (i13_ * jz_))))) + (jy_ * ((((i12_ * jx_) + (i22_ * jy_)) + (i23_ * jz_))))) + (jz_ * ((((i13_ * jx_) + (i23_ * jy_)) + (i33_ * jz_)))));
		{
			double t103 = ((ray_ * t2z_) - (raz_ * t2y_));
			double t104 = ((raz_ * t2x_) - (rax_ * t2z_));
			double t105 = ((rax_ * t2y_) - (ray_ * t2x_));
			jx_ = t103;
			jy_ = t104;
			jz_ = t105;
		}
		double cross_1 = ({ double t106 = (joint_ ? world_crossMass(X, fa_, x1_, y1_, z1_, jx_, jy_, jz_) : NIL); !isnil(t106) ? t106 : 0.0; });
		double k2_ = (((ima_ + (jx_ * ((((i11_ * jx_) + (i12_ * jy_)) + (i13_ * jz_))))) + (jy_ * ((((i12_ * jx_) + (i22_ * jy_)) + (i23_ * jz_))))) + (jz_ * ((((i13_ * jx_) + (i23_ * jy_)) + (i33_ * jz_)))));
		{
			double t108 = (((i11_ * nx_2) + (i12_ * ny_2)) + (i13_ * nz_2));
			double t109 = (((i12_ * nx_2) + (i22_ * ny_2)) + (i23_ * nz_2));
			double t110 = (((i13_ * nx_2) + (i23_ * ny_2)) + (i33_ * nz_2));
			wnx_ = t108;
			wny_ = t109;
			wnz_ = t110;
		}
		double kt_ = (((nx_2 * wnx_) + (ny_2 * wny_)) + (nz_2 * wnz_));
		double tw_ = (((awx_ * nx_2) + (awy_ * ny_2)) + (awz_ * nz_2));
		if ((b_) != NULL) {
			double j11_ = fb_->i11;
			double j12_ = fb_->i12;
			double j13_ = fb_->i13;
			double j22_ = fb_->i22;
			double j23_ = fb_->i23;
			double j33_ = fb_->i33;
			{
				double t111 = ((rby_ * t1z_) - (rbz_ * t1y_));
				double t112 = ((rbz_ * t1x_) - (rbx_ * t1z_));
				double t113 = ((rbx_ * t1y_) - (rby_ * t1x_));
				jx_ = t111;
				jy_ = t112;
				jz_ = t113;
			}
			{
				double t114 = jx_;
				double t115 = jy_;
				double t116 = jz_;
				x1_ = t114;
				y1_ = t115;
				z1_ = t116;
			}
			k1_ = ((((k1_ + imb_) + (jx_ * ((((j11_ * jx_) + (j12_ * jy_)) + (j13_ * jz_))))) + (jy_ * ((((j12_ * jx_) + (j22_ * jy_)) + (j23_ * jz_))))) + (jz_ * ((((j13_ * jx_) + (j23_ * jy_)) + (j33_ * jz_)))));
			{
				double t117 = ((rby_ * t2z_) - (rbz_ * t2y_));
				double t118 = ((rbz_ * t2x_) - (rbx_ * t2z_));
				double t119 = ((rbx_ * t2y_) - (rby_ * t2x_));
				jx_ = t117;
				jy_ = t118;
				jz_ = t119;
			}
			if (joint_) {
				cross_1 = (cross_1 + world_crossMass(X, fb_, x1_, y1_, z1_, jx_, jy_, jz_));
			}
			k2_ = ((((k2_ + imb_) + (jx_ * ((((j11_ * jx_) + (j12_ * jy_)) + (j13_ * jz_))))) + (jy_ * ((((j12_ * jx_) + (j22_ * jy_)) + (j23_ * jz_))))) + (jz_ * ((((j13_ * jx_) + (j23_ * jy_)) + (j33_ * jz_)))));
			{
				double t121 = (((j11_ * nx_2) + (j12_ * ny_2)) + (j13_ * nz_2));
				double t122 = (((j12_ * nx_2) + (j22_ * ny_2)) + (j23_ * nz_2));
				double t123 = (((j13_ * nx_2) + (j23_ * ny_2)) + (j33_ * nz_2));
				vnx_ = t121;
				vny_ = t122;
				vnz_ = t123;
			}
			kt_ = (((kt_ + (nx_2 * vnx_)) + (ny_2 * vny_)) + (nz_2 * vnz_));
			tw_ = (tw_ - ((((bwx_ * nx_2) + (bwy_ * ny_2)) + (bwz_ * nz_2))));
		}
		if (joint_) {
			{
				struct R_world_disk t124 = world_disk(X, k1_, k2_, cross_1, L1o_, L2o_, v1_2, v2_2, (mu_ * S_));
				L1_ = t124.v1;
				L2_ = t124.v2;
			}
		} else {
			{
				double t126 = (L1o_ - (v1_2 / k1_));
				double t127 = (L2o_ - (v2_2 / k2_));
				L1_ = t126;
				L2_ = t127;
			}
			double cap_ = (mu_ * S_);
			double m2_1 = ((L1_ * L1_) + (L2_ * L2_));
			if ((m2_1 > (cap_ * cap_))) {
				double s_ = (cap_ / sqrt(m2_1));
				{
					double t128 = (L1_ * s_);
					double t129 = (L2_ * s_);
					L1_ = t128;
					L2_ = t129;
				}
			}
		}
		double lever_ = 0.0;
		for (int64_t q_6 = 0, e130 = (int64_t)floor((n_ - 1.0)); q_6 <= e130; q_6++) {
			Rec *r_5 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_6), 84)]), CAP_contacts)];
			double ex_ = (r_5->v[IDX((74), 84)] - cx_);
			double ey_ = (r_5->v[IDX((75), 84)] - cy_);
			double ez_ = (r_5->v[IDX((76), 84)] - cz_);
			lever_ = (lever_ + (r_5->v[IDX((58), 84)] * sqrt((((ex_ * ex_) + (ey_ * ey_)) + (ez_ * ez_)))));
		}
		lever_ = (lever_ / S_);
		if ((kt_ > 0.0)) {
			T_ = (h_->v[IDX((77), 84)] - (tw_ / kt_));
			double tcap_ = ((mu_ * S_) * lever_);
			if ((T_ > tcap_)) {
				T_ = tcap_;
			} else if ((T_ < -(tcap_))) {
				T_ = -(tcap_);
			}
		}
	} else if ((h_->v[IDX((77), 84)] != 0.0)) {
		double i11_1 = fa_->i11;
		double i12_1 = fa_->i12;
		double i13_1 = fa_->i13;
		double i22_1 = fa_->i22;
		double i23_1 = fa_->i23;
		double i33_1 = fa_->i33;
		{
			double t131 = (((i11_1 * nx_2) + (i12_1 * ny_2)) + (i13_1 * nz_2));
			double t132 = (((i12_1 * nx_2) + (i22_1 * ny_2)) + (i23_1 * nz_2));
			double t133 = (((i13_1 * nx_2) + (i23_1 * ny_2)) + (i33_1 * nz_2));
			wnx_ = t131;
			wny_ = t132;
			wnz_ = t133;
		}
		if ((b_) != NULL) {
			double j11_1 = fb_->i11;
			double j12_1 = fb_->i12;
			double j13_1 = fb_->i13;
			double j22_1 = fb_->i22;
			double j23_1 = fb_->i23;
			double j33_1 = fb_->i33;
			{
				double t134 = (((j11_1 * nx_2) + (j12_1 * ny_2)) + (j13_1 * nz_2));
				double t135 = (((j12_1 * nx_2) + (j22_1 * ny_2)) + (j23_1 * nz_2));
				double t136 = (((j13_1 * nx_2) + (j23_1 * ny_2)) + (j33_1 * nz_2));
				vnx_ = t134;
				vny_ = t135;
				vnz_ = t136;
			}
		}
	}
	for (int64_t q_7 = 0, e137 = (int64_t)floor((n_ - 1.0)); q_7 <= e137; q_7++) {
		Rec *r_6 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_7), 84)]), CAP_contacts)];
		double share_2 = (((S_ > 0.0)) ? ((r_6->v[IDX((58), 84)] / S_)) : 0.0);
		double l1_2 = (L1_ * share_2);
		double l2_2 = (L2_ * share_2);
		double d1_2 = (l1_2 - r_6->v[IDX((59), 84)]);
		double d2_2 = (l2_2 - r_6->v[IDX((60), 84)]);
		{
			double t138 = l1_2;
			double t139 = l2_2;
			r_6->v[IDX((59), 84)] = t138;
			r_6->v[IDX((60), 84)] = t139;
		}
		if (((d1_2 != 0.0) || (d2_2 != 0.0))) {
			dm_ = world_tangentChange(X, dm_, d1_2, d2_2);
			double px_ = ((d1_2 * t1x_) + (d2_2 * t2x_));
			double py_ = ((d1_2 * t1y_) + (d2_2 * t2y_));
			double pz_ = ((d1_2 * t1z_) + (d2_2 * t2z_));
			{
				double t141 = (avx_ + (ima_ * px_));
				double t142 = (avy_ + (ima_ * py_));
				double t143 = (avz_ + (ima_ * pz_));
				avx_ = t141;
				avy_ = t142;
				avz_ = t143;
			}
			awx_ = ((awx_ + (d1_2 * r_6->v[IDX((23), 84)])) + (d2_2 * r_6->v[IDX((29), 84)]));
			awy_ = ((awy_ + (d1_2 * r_6->v[IDX((24), 84)])) + (d2_2 * r_6->v[IDX((30), 84)]));
			awz_ = ((awz_ + (d1_2 * r_6->v[IDX((25), 84)])) + (d2_2 * r_6->v[IDX((31), 84)]));
			if ((b_) != NULL) {
				{
					double t144 = (bvx_ - (imb_ * px_));
					double t145 = (bvy_ - (imb_ * py_));
					double t146 = (bvz_ - (imb_ * pz_));
					bvx_ = t144;
					bvy_ = t145;
					bvz_ = t146;
				}
				bwx_ = ((bwx_ - (d1_2 * r_6->v[IDX((41), 84)])) - (d2_2 * r_6->v[IDX((47), 84)]));
				bwy_ = ((bwy_ - (d1_2 * r_6->v[IDX((42), 84)])) - (d2_2 * r_6->v[IDX((48), 84)]));
				bwz_ = ((bwz_ - (d1_2 * r_6->v[IDX((43), 84)])) - (d2_2 * r_6->v[IDX((49), 84)]));
			}
		}
	}
	double dT_ = (T_ - h_->v[IDX((77), 84)]);
	if ((dT_ != 0.0)) {
		h_->v[IDX((77), 84)] = T_;
		if ((dT_ > dm_)) {
			dm_ = dT_;
		} else if ((-(dT_) > dm_)) {
			dm_ = -(dT_);
		}
		{
			double t147 = (awx_ + (dT_ * wnx_));
			double t148 = (awy_ + (dT_ * wny_));
			double t149 = (awz_ + (dT_ * wnz_));
			awx_ = t147;
			awy_ = t148;
			awz_ = t149;
		}
		if ((b_) != NULL) {
			{
				double t150 = (bwx_ - (dT_ * vnx_));
				double t151 = (bwy_ - (dT_ * vny_));
				double t152 = (bwz_ - (dT_ * vnz_));
				bwx_ = t150;
				bwy_ = t151;
				bwz_ = t152;
			}
		}
	}
	{
		double t153 = avx_;
		double t154 = avy_;
		double t155 = avz_;
		double t156 = awx_;
		double t157 = awy_;
		double t158 = awz_;
		a_->vx = t153;
		a_->vy = t154;
		a_->vz = t155;
		a_->wx = t156;
		a_->wy = t157;
		a_->wz = t158;
	}
	if ((b_) != NULL) {
		{
			double t159 = bvx_;
			double t160 = bvy_;
			double t161 = bvz_;
			double t162 = bwx_;
			double t163 = bwy_;
			double t164 = bwz_;
			b_->vx = t159;
			b_->vy = t160;
			b_->vz = t161;
			b_->wx = t162;
			b_->wy = t163;
			b_->wz = t164;
		}
	}
	{
		return dm_;
	}
}

// core/world.lua:1605 world.disk
static struct R_world_disk world_disk(Ctx *restrict X, double k1_, double k2_, double c_, double o1_, double o2_, double v1_, double v2_, double cap_) {
	if ((cap_ <= 0.0)) {
		{
			return (struct R_world_disk){ 0.0, 0.0 };
		}
	}
	double u_ = (((k1_ * o1_) + (c_ * o2_)) - v1_);
	double v_ = (((k2_ * o2_) + (c_ * o1_)) - v2_);
	double d_ = ((k1_ * k2_) - (c_ * c_));
	double x_ = ((((k2_ * u_) - (c_ * v_))) / d_);
	double y_ = ((((k1_ * v_) - (c_ * u_))) / d_);
	double n2_ = ((x_ * x_) + (y_ * y_));
	if ((n2_ <= (cap_ * cap_))) {
		{
			return (struct R_world_disk){ x_, y_ };
		}
	}
	{
		double t1 = (k1_ * cap_);
		double t2 = (k2_ * cap_);
		double t3 = (c_ * cap_);
		k1_ = t1;
		k2_ = t2;
		c_ = t3;
	}
	double t_ = dmax(0.0, (sqrt(((u_ * u_) + (v_ * v_))) - (0.5 * (((k1_ + k2_) + sqrt(((((k1_ - k2_)) * ((k1_ - k2_))) + ((4.0 * c_) * c_))))))));
	for (int64_t __ = 1, e4 = 7; __ <= e4; __++) {
		double a_ = (k1_ + t_);
		double b_ = (k2_ + t_);
		d_ = ((a_ * b_) - (c_ * c_));
		{
			double t5 = ((((b_ * u_) - (c_ * v_))) / d_);
			double t6 = ((((a_ * v_) - (c_ * u_))) / d_);
			x_ = t5;
			y_ = t6;
		}
		n2_ = ((x_ * x_) + (y_ * y_));
		double n_ = sqrt(n2_);
		if ((n_ <= ((1.0 + 1e-9)))) {
			break;
		}
		t_ = (t_ + (((((n_ - 1.0)) * n2_) * d_) / (((((b_ * x_) * x_) - (((2.0 * c_) * x_) * y_)) + ((a_ * y_) * y_)))));
	}
	double s_ = (cap_ / sqrt(n2_));
	{
		return (struct R_world_disk){ (x_ * s_), (y_ * s_) };
	}
}

// core/world.lua:1636 world.groundLoad
static struct R_world_groundLoad world_groundLoad(Ctx *restrict X, Rec *r_, double lam_, double v1_, double v2_, double cross_, double l1_, double l2_) {
	double ax_ = r_->v[IDX((14), 84)];
	double ay_ = r_->v[IDX((15), 84)];
	double cx_ = ((ax_ * r_->v[IDX((23), 84)]) + (ay_ * r_->v[IDX((24), 84)]));
	double cy_ = ((ax_ * r_->v[IDX((29), 84)]) + (ay_ * r_->v[IDX((30), 84)]));
	double kn_ = (1.0 / r_->v[IDX((50), 84)]);
	if ((((cx_ * l1_) + (cy_ * l2_)) < (kn_ * lam_))) {
		{
			return (struct R_world_groundLoad){ lam_, l1_, l2_ };
		}
	}
	double lo_ = 0.0;
	double hi_ = lam_;
	double k1_ = (1.0 / r_->v[IDX((51), 84)]);
	double k2_ = (1.0 / r_->v[IDX((52), 84)]);
	double mu_ = r_->v[IDX((56), 84)];
	double n_ = NIL;
	for (int64_t __ = 1, e1 = 48; __ <= e1; __++) {
		n_ = (((lo_ + hi_)) * 0.5);
		double d_ = (n_ - lam_);
		{
			struct R_world_disk t2 = world_disk(X, k1_, k2_, cross_, 0.0, 0.0, (v1_ + (cx_ * d_)), (v2_ + (cy_ * d_)), (mu_ * n_));
			l1_ = t2.v1;
			l2_ = t2.v2;
		}
		double gap_ = (((kn_ * d_) + (cx_ * l1_)) + (cy_ * l2_));
		if ((fabs(gap_) < 1e-12)) {
			break;
		}
		if ((gap_ > 0.0)) {
			hi_ = n_;
		} else {
			lo_ = n_;
		}
	}
	{
		return (struct R_world_groundLoad){ n_, l1_, l2_ };
	}
}

// core/world.lua:1660 world.solveDig
static double world_solveDig(Ctx *restrict X, Rec *h_, Body *a_, double n_) {
	double limit_ = 0.0;
	if ((n_ > 0.0)) {
		for (int64_t q_ = 0, e1 = (int64_t)floor((n_ - 1.0)); q_ <= e1; q_++) {
			Rec *r_ = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_), 84)]), CAP_contacts)];
			limit_ = (limit_ + (r_->v[IDX((58), 84)] * dmax(a_->dig, r_->v[IDX((83), 84)])));
		}
	} else {
		limit_ = (h_->v[IDX((58), 84)] * dmax(a_->dig, h_->v[IDX((83), 84)]));
	}
	double wx_ = (a_->wx - h_->dwx);
	double wy_ = (a_->wy - h_->dwy);
	double wz_ = (a_->wz - h_->dwz);
	double x_ = 0.0;
	double y_ = 0.0;
	double z_ = 0.0;
	if ((limit_ > 0.0)) {
		double u_ = h_->axisX;
		double v_ = h_->axisY;
		double w_ = h_->axisZ;
		double spin_ = (((u_ * wx_) + (v_ * wy_)) + (w_ * wz_));
		double px_ = (wx_ - (u_ * spin_));
		double py_ = (wy_ - (v_ * spin_));
		double pz_ = (wz_ - (w_ * spin_));
		double mag_ = sqrt((((px_ * px_) + (py_ * py_)) + (pz_ * pz_)));
		double f_ = ((mag_ > 0.0) ? dmin(1.0, ((limit_ * a_->iIx) / mag_)) : 0.0);
		double cap_ = ((limit_ * (&X->world_tune)->kubbSpinHold) * a_->iIz);
		double axial_ = dmin(cap_, dmax(-(cap_), spin_));
		{
			double t2 = ((-(f_) * px_) - (axial_ * u_));
			double t3 = ((-(f_) * py_) - (axial_ * v_));
			double t4 = ((-(f_) * pz_) - (axial_ * w_));
			x_ = t2;
			y_ = t3;
			z_ = t4;
		}
	}
	double dx_ = (x_ - h_->dwx);
	double dy_ = (y_ - h_->dwy);
	double dz_ = (z_ - h_->dwz);
	double dm_ = ((sqrt((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_))) * a_->Ix) / a_->radius);
	{
		double t5 = (wx_ + x_);
		double t6 = (wy_ + y_);
		double t7 = (wz_ + z_);
		a_->wx = t5;
		a_->wy = t6;
		a_->wz = t7;
	}
	{
		double t8 = x_;
		double t9 = y_;
		double t10 = z_;
		h_->dwx = t8;
		h_->dwy = t9;
		h_->dwz = t10;
	}
	{
		return dm_;
	}
}

// core/world.lua:1697 world.point
static struct R_world_point world_point(Ctx *restrict X, Rec *r_, double lam_, double o1_, double o2_, double v1_, double v2_) {
	double cross_ = (((r_->v[IDX((20), 84)] * r_->v[IDX((29), 84)]) + (r_->v[IDX((21), 84)] * r_->v[IDX((30), 84)])) + (r_->v[IDX((22), 84)] * r_->v[IDX((31), 84)]));
	if ((r_->v[IDX((3), 84)] == 2.0)) {
		cross_ = (((cross_ + (r_->v[IDX((38), 84)] * r_->v[IDX((47), 84)])) + (r_->v[IDX((39), 84)] * r_->v[IDX((48), 84)])) + (r_->v[IDX((40), 84)] * r_->v[IDX((49), 84)]));
	}
	{
		struct R_world_disk t1 = world_disk(X, (1.0 / r_->v[IDX((51), 84)]), (1.0 / r_->v[IDX((52), 84)]), cross_, o1_, o2_, v1_, v2_, (r_->v[IDX((56), 84)] * lam_));
		return (struct R_world_point){ t1.v1, t1.v2 };
	}
}

// core/world.lua:1705 world.solve
static double world_solve(Ctx *restrict X, int64_t tk_, Rec **list_, int64_t n_) {
	double dm_ = 0.0;
	for (int64_t i_ = 1, e1 = n_; i_ <= e1; i_++) {
		Rec *r_ = list_[IDX(i_, CAP_contacts)];
		double gn_ = ({ double t2 = (X->world_MANIFOLDS ? r_->v[IDX((64), 84)] : NIL); !isnil(t2) ? t2 : 0.0; });
		if ((gn_ != 0.0)) {
			if ((gn_ > 0.0)) {
				double d_ = world_solveManifold(X, tk_, r_);
				if ((d_ > dm_)) {
					dm_ = d_;
				}
				if (((r_->v[IDX((3), 84)] == 1.0) && r_->solveDig)) {
					dm_ = dmax(dm_, world_solveDig(X, r_, r_->a, gn_));
				}
			}
			goto continue_1;
		}
		{
			Body *a_ = r_->a;
			double kind_ = r_->v[IDX((3), 84)];
			double ima_ = a_->im;
			double avx_ = a_->vx;
			double avy_ = a_->vy;
			double avz_ = a_->vz;
			double awx_ = a_->wx;
			double awy_ = a_->wy;
			double awz_ = a_->wz;
			if ((kind_ == 1.0)) {
				double anx_ = r_->v[IDX((14), 84)];
				double any_ = r_->v[IDX((15), 84)];
				double vn_ = ((avz_ + (awx_ * anx_)) + (awy_ * any_));
				double old_ = r_->v[IDX((58), 84)];
				if ((X->world_AT_ON && (tk_ == (53)))) {
					double own_ = (old_ / r_->v[IDX((50), 84)]);
					if ((own_ <= X->world_RS_IN)) {
						double u_ = (vn_ - own_);
						if ((u_ < r_->v[IDX((63), 84)])) {
							r_->v[IDX((63), 84)] = u_;
						}
					}
				}
				double lam_ = (old_ - (r_->v[IDX((50), 84)] * ((vn_ - r_->v[IDX(tk_, 84)]))));
				if ((lam_ < 0.0)) {
					lam_ = 0.0;
				}
				double d_1 = (lam_ - old_);
				if ((d_1 != 0.0)) {
					avz_ = (avz_ + (ima_ * d_1));
					{
						double t5 = (awx_ + (d_1 * r_->v[IDX((17), 84)]));
						double t6 = (awy_ + (d_1 * r_->v[IDX((18), 84)]));
						double t7 = (awz_ + (d_1 * r_->v[IDX((19), 84)]));
						awx_ = t5;
						awy_ = t6;
						awz_ = t7;
					}
				}
				double a1y_ = r_->v[IDX((21), 84)];
				double a1z_ = r_->v[IDX((22), 84)];
				double a2x_ = r_->v[IDX((26), 84)];
				double a2z_ = r_->v[IDX((28), 84)];
				double v1_ = ((avx_ + (awy_ * a1y_)) + (awz_ * a1z_));
				double v2_ = ((avy_ + (awx_ * a2x_)) + (awz_ * a2z_));
				double o1_ = r_->v[IDX((59), 84)];
				double o2_ = r_->v[IDX((60), 84)];
				double l1_ = NIL;
				double l2_ = NIL;
				if ((((&X->world_tune)->groundDisk > 0.0) && (a_->shape == 1))) {
					double cross_ = ((a1y_ * r_->v[IDX((30), 84)]) + (a1z_ * r_->v[IDX((31), 84)]));
					{
						struct R_world_disk t8 = world_disk(X, (1.0 / r_->v[IDX((51), 84)]), (1.0 / r_->v[IDX((52), 84)]), cross_, o1_, o2_, v1_, v2_, (r_->v[IDX((56), 84)] * lam_));
						l1_ = t8.v1;
						l2_ = t8.v2;
					}
					if (((((old_ == 0.0) && (lam_ > 0.0)) && (o1_ == 0.0)) && (o2_ == 0.0))) {
						double prior_ = lam_;
						{
							struct R_world_groundLoad t10 = world_groundLoad(X, r_, lam_, v1_, v2_, cross_, l1_, l2_);
							lam_ = t10.v1;
							l1_ = t10.v2;
							l2_ = t10.v3;
						}
						if (!same(lam_, prior_)) {
							double dl_ = (lam_ - prior_);
							avz_ = (avz_ + (ima_ * dl_));
							{
								double t12 = (awx_ + (dl_ * r_->v[IDX((17), 84)]));
								double t13 = (awy_ + (dl_ * r_->v[IDX((18), 84)]));
								double t14 = (awz_ + (dl_ * r_->v[IDX((19), 84)]));
								awx_ = t12;
								awy_ = t13;
								awz_ = t14;
							}
						}
					}
				} else {
					{
						double t15 = (o1_ - (r_->v[IDX((51), 84)] * v1_));
						double t16 = (o2_ - (r_->v[IDX((52), 84)] * v2_));
						l1_ = t15;
						l2_ = t16;
					}
					double cap_ = (r_->v[IDX((56), 84)] * lam_);
					double m2_ = ((l1_ * l1_) + (l2_ * l2_));
					if ((m2_ > (cap_ * cap_))) {
						double s_ = (((m2_ > 0.0)) ? ((cap_ / sqrt(m2_))) : 0.0);
						{
							double t17 = (l1_ * s_);
							double t18 = (l2_ * s_);
							l1_ = t17;
							l2_ = t18;
						}
					}
				}
				d_1 = (lam_ - old_);
				if ((d_1 > dm_)) {
					dm_ = d_1;
				} else if ((-(d_1) > dm_)) {
					dm_ = -(d_1);
				}
				r_->v[IDX((58), 84)] = lam_;
				if ((lam_ > r_->v[IDX((61), 84)])) {
					r_->v[IDX((61), 84)] = lam_;
				}
				{
					double t19 = l1_;
					double t20 = l2_;
					r_->v[IDX((59), 84)] = t19;
					r_->v[IDX((60), 84)] = t20;
				}
				double d1_ = (l1_ - o1_);
				double d2_ = (l2_ - o2_);
				if (((d1_ != 0.0) || (d2_ != 0.0))) {
					dm_ = world_tangentChange(X, dm_, d1_, d2_);
					{
						double t22 = (avx_ + (ima_ * d1_));
						double t23 = (avy_ + (ima_ * d2_));
						avx_ = t22;
						avy_ = t23;
					}
					awx_ = ((awx_ + (d1_ * r_->v[IDX((23), 84)])) + (d2_ * r_->v[IDX((29), 84)]));
					awy_ = ((awy_ + (d1_ * r_->v[IDX((24), 84)])) + (d2_ * r_->v[IDX((30), 84)]));
					awz_ = ((awz_ + (d1_ * r_->v[IDX((25), 84)])) + (d2_ * r_->v[IDX((31), 84)]));
				}
				{
					double t24 = avx_;
					double t25 = avy_;
					double t26 = avz_;
					double t27 = awx_;
					double t28 = awy_;
					double t29 = awz_;
					a_->vx = t24;
					a_->vy = t25;
					a_->vz = t26;
					a_->wx = t27;
					a_->wy = t28;
					a_->wz = t29;
				}
				if (r_->solveDig) {
					dm_ = dmax(dm_, world_solveDig(X, r_, a_, 0.0));
				}
			} else if ((kind_ >= 3.0)) {
				double nx_ = r_->v[IDX((5), 84)];
				double ny_ = r_->v[IDX((6), 84)];
				double nz_ = r_->v[IDX((7), 84)];
				double vn_1 = ((((((avx_ * nx_) + (avy_ * ny_)) + (avz_ * nz_)) + (awx_ * r_->v[IDX((14), 84)])) + (awy_ * r_->v[IDX((15), 84)])) + (awz_ * r_->v[IDX((16), 84)]));
				double old_1 = r_->v[IDX((58), 84)];
				double lam_1 = (old_1 - (r_->v[IDX((50), 84)] * ((vn_1 - r_->v[IDX(tk_, 84)]))));
				if ((lam_1 < 0.0)) {
					lam_1 = 0.0;
				}
				r_->v[IDX((58), 84)] = lam_1;
				if ((lam_1 > r_->v[IDX((61), 84)])) {
					r_->v[IDX((61), 84)] = lam_1;
				}
				double d_2 = (lam_1 - old_1);
				if ((d_2 != 0.0)) {
					if ((d_2 > dm_)) {
						dm_ = d_2;
					} else if ((-(d_2) > dm_)) {
						dm_ = -(d_2);
					}
					{
						double t31 = (avx_ + ((ima_ * d_2) * nx_));
						double t32 = (avy_ + ((ima_ * d_2) * ny_));
						double t33 = (avz_ + ((ima_ * d_2) * nz_));
						avx_ = t31;
						avy_ = t32;
						avz_ = t33;
					}
					{
						double t34 = (awx_ + (d_2 * r_->v[IDX((17), 84)]));
						double t35 = (awy_ + (d_2 * r_->v[IDX((18), 84)]));
						double t36 = (awz_ + (d_2 * r_->v[IDX((19), 84)]));
						awx_ = t34;
						awy_ = t35;
						awz_ = t36;
					}
				}
				double t1x_ = r_->v[IDX((8), 84)];
				double t1y_ = r_->v[IDX((9), 84)];
				double t1z_ = r_->v[IDX((10), 84)];
				double t2x_ = r_->v[IDX((11), 84)];
				double t2y_ = r_->v[IDX((12), 84)];
				double t2z_ = r_->v[IDX((13), 84)];
				double v1_1 = ((((((avx_ * t1x_) + (avy_ * t1y_)) + (avz_ * t1z_)) + (awx_ * r_->v[IDX((20), 84)])) + (awy_ * r_->v[IDX((21), 84)])) + (awz_ * r_->v[IDX((22), 84)]));
				double v2_1 = ((((((avx_ * t2x_) + (avy_ * t2y_)) + (avz_ * t2z_)) + (awx_ * r_->v[IDX((26), 84)])) + (awy_ * r_->v[IDX((27), 84)])) + (awz_ * r_->v[IDX((28), 84)]));
				double o1_1 = r_->v[IDX((59), 84)];
				double o2_1 = r_->v[IDX((60), 84)];
				double l1_1 = NIL;
				double l2_1 = NIL;
				if (((&X->world_tune)->pairDisk > 0.0)) {
					{
						struct R_world_point t37 = world_point(X, r_, lam_1, o1_1, o2_1, v1_1, v2_1);
						l1_1 = t37.v1;
						l2_1 = t37.v2;
					}
				} else {
					{
						double t39 = (o1_1 - (r_->v[IDX((51), 84)] * v1_1));
						double t40 = (o2_1 - (r_->v[IDX((52), 84)] * v2_1));
						l1_1 = t39;
						l2_1 = t40;
					}
					double cap_1 = (r_->v[IDX((56), 84)] * lam_1);
					double m2_1 = ((l1_1 * l1_1) + (l2_1 * l2_1));
					if ((m2_1 > (cap_1 * cap_1))) {
						double s_1 = (((m2_1 > 0.0)) ? ((cap_1 / sqrt(m2_1))) : 0.0);
						{
							double t41 = (l1_1 * s_1);
							double t42 = (l2_1 * s_1);
							l1_1 = t41;
							l2_1 = t42;
						}
					}
				}
				{
					double t43 = l1_1;
					double t44 = l2_1;
					r_->v[IDX((59), 84)] = t43;
					r_->v[IDX((60), 84)] = t44;
				}
				double d1_1 = (l1_1 - o1_1);
				double d2_1 = (l2_1 - o2_1);
				if (((d1_1 != 0.0) || (d2_1 != 0.0))) {
					dm_ = world_tangentChange(X, dm_, d1_1, d2_1);
					double px_ = ((d1_1 * t1x_) + (d2_1 * t2x_));
					double py_ = ((d1_1 * t1y_) + (d2_1 * t2y_));
					double pz_ = ((d1_1 * t1z_) + (d2_1 * t2z_));
					{
						double t46 = (avx_ + (ima_ * px_));
						double t47 = (avy_ + (ima_ * py_));
						double t48 = (avz_ + (ima_ * pz_));
						avx_ = t46;
						avy_ = t47;
						avz_ = t48;
					}
					awx_ = ((awx_ + (d1_1 * r_->v[IDX((23), 84)])) + (d2_1 * r_->v[IDX((29), 84)]));
					awy_ = ((awy_ + (d1_1 * r_->v[IDX((24), 84)])) + (d2_1 * r_->v[IDX((30), 84)]));
					awz_ = ((awz_ + (d1_1 * r_->v[IDX((25), 84)])) + (d2_1 * r_->v[IDX((31), 84)]));
				}
				{
					double t49 = avx_;
					double t50 = avy_;
					double t51 = avz_;
					double t52 = awx_;
					double t53 = awy_;
					double t54 = awz_;
					a_->vx = t49;
					a_->vy = t50;
					a_->vz = t51;
					a_->wx = t52;
					a_->wy = t53;
					a_->wz = t54;
				}
			} else {
				Body *b_ = r_->b;
				double imb_ = b_->im;
				double bvx_ = b_->vx;
				double bvy_ = b_->vy;
				double bvz_ = b_->vz;
				double bwx_ = b_->wx;
				double bwy_ = b_->wy;
				double bwz_ = b_->wz;
				double nx_1 = r_->v[IDX((5), 84)];
				double ny_1 = r_->v[IDX((6), 84)];
				double nz_1 = r_->v[IDX((7), 84)];
				double dvx_ = (avx_ - bvx_);
				double dvy_ = (avy_ - bvy_);
				double dvz_ = (avz_ - bvz_);
				double vn_2 = (((((((((dvx_ * nx_1) + (dvy_ * ny_1)) + (dvz_ * nz_1)) + (awx_ * r_->v[IDX((14), 84)])) + (awy_ * r_->v[IDX((15), 84)])) + (awz_ * r_->v[IDX((16), 84)])) - (bwx_ * r_->v[IDX((32), 84)])) - (bwy_ * r_->v[IDX((33), 84)])) - (bwz_ * r_->v[IDX((34), 84)]));
				double old_2 = r_->v[IDX((58), 84)];
				double lam_2 = (old_2 - (r_->v[IDX((50), 84)] * ((vn_2 - r_->v[IDX(tk_, 84)]))));
				if ((lam_2 < 0.0)) {
					lam_2 = 0.0;
				}
				r_->v[IDX((58), 84)] = lam_2;
				if ((lam_2 > r_->v[IDX((61), 84)])) {
					r_->v[IDX((61), 84)] = lam_2;
				}
				double d_3 = (lam_2 - old_2);
				if ((d_3 != 0.0)) {
					if ((d_3 > dm_)) {
						dm_ = d_3;
					} else if ((-(d_3) > dm_)) {
						dm_ = -(d_3);
					}
					{
						double t55 = (avx_ + ((ima_ * d_3) * nx_1));
						double t56 = (avy_ + ((ima_ * d_3) * ny_1));
						double t57 = (avz_ + ((ima_ * d_3) * nz_1));
						avx_ = t55;
						avy_ = t56;
						avz_ = t57;
					}
					{
						double t58 = (awx_ + (d_3 * r_->v[IDX((17), 84)]));
						double t59 = (awy_ + (d_3 * r_->v[IDX((18), 84)]));
						double t60 = (awz_ + (d_3 * r_->v[IDX((19), 84)]));
						awx_ = t58;
						awy_ = t59;
						awz_ = t60;
					}
					{
						double t61 = (bvx_ - ((imb_ * d_3) * nx_1));
						double t62 = (bvy_ - ((imb_ * d_3) * ny_1));
						double t63 = (bvz_ - ((imb_ * d_3) * nz_1));
						bvx_ = t61;
						bvy_ = t62;
						bvz_ = t63;
					}
					{
						double t64 = (bwx_ - (d_3 * r_->v[IDX((35), 84)]));
						double t65 = (bwy_ - (d_3 * r_->v[IDX((36), 84)]));
						double t66 = (bwz_ - (d_3 * r_->v[IDX((37), 84)]));
						bwx_ = t64;
						bwy_ = t65;
						bwz_ = t66;
					}
				}
				double t1x_1 = r_->v[IDX((8), 84)];
				double t1y_1 = r_->v[IDX((9), 84)];
				double t1z_1 = r_->v[IDX((10), 84)];
				double t2x_1 = r_->v[IDX((11), 84)];
				double t2y_1 = r_->v[IDX((12), 84)];
				double t2z_1 = r_->v[IDX((13), 84)];
				{
					double t67 = (avx_ - bvx_);
					double t68 = (avy_ - bvy_);
					double t69 = (avz_ - bvz_);
					dvx_ = t67;
					dvy_ = t68;
					dvz_ = t69;
				}
				double v1_2 = (((((((((dvx_ * t1x_1) + (dvy_ * t1y_1)) + (dvz_ * t1z_1)) + (awx_ * r_->v[IDX((20), 84)])) + (awy_ * r_->v[IDX((21), 84)])) + (awz_ * r_->v[IDX((22), 84)])) - (bwx_ * r_->v[IDX((38), 84)])) - (bwy_ * r_->v[IDX((39), 84)])) - (bwz_ * r_->v[IDX((40), 84)]));
				double v2_2 = (((((((((dvx_ * t2x_1) + (dvy_ * t2y_1)) + (dvz_ * t2z_1)) + (awx_ * r_->v[IDX((26), 84)])) + (awy_ * r_->v[IDX((27), 84)])) + (awz_ * r_->v[IDX((28), 84)])) - (bwx_ * r_->v[IDX((44), 84)])) - (bwy_ * r_->v[IDX((45), 84)])) - (bwz_ * r_->v[IDX((46), 84)]));
				double o1_2 = r_->v[IDX((59), 84)];
				double o2_2 = r_->v[IDX((60), 84)];
				double l1_2 = NIL;
				double l2_2 = NIL;
				if (((&X->world_tune)->pairDisk > 0.0)) {
					{
						struct R_world_point t70 = world_point(X, r_, lam_2, o1_2, o2_2, v1_2, v2_2);
						l1_2 = t70.v1;
						l2_2 = t70.v2;
					}
				} else {
					{
						double t72 = (o1_2 - (r_->v[IDX((51), 84)] * v1_2));
						double t73 = (o2_2 - (r_->v[IDX((52), 84)] * v2_2));
						l1_2 = t72;
						l2_2 = t73;
					}
					double cap_2 = (r_->v[IDX((56), 84)] * lam_2);
					double m2_2 = ((l1_2 * l1_2) + (l2_2 * l2_2));
					if ((m2_2 > (cap_2 * cap_2))) {
						double s_2 = (((m2_2 > 0.0)) ? ((cap_2 / sqrt(m2_2))) : 0.0);
						{
							double t74 = (l1_2 * s_2);
							double t75 = (l2_2 * s_2);
							l1_2 = t74;
							l2_2 = t75;
						}
					}
				}
				{
					double t76 = l1_2;
					double t77 = l2_2;
					r_->v[IDX((59), 84)] = t76;
					r_->v[IDX((60), 84)] = t77;
				}
				double d1_2 = (l1_2 - o1_2);
				double d2_2 = (l2_2 - o2_2);
				if (((d1_2 != 0.0) || (d2_2 != 0.0))) {
					dm_ = world_tangentChange(X, dm_, d1_2, d2_2);
					double px_1 = ((d1_2 * t1x_1) + (d2_2 * t2x_1));
					double py_1 = ((d1_2 * t1y_1) + (d2_2 * t2y_1));
					double pz_1 = ((d1_2 * t1z_1) + (d2_2 * t2z_1));
					{
						double t79 = (avx_ + (ima_ * px_1));
						double t80 = (avy_ + (ima_ * py_1));
						double t81 = (avz_ + (ima_ * pz_1));
						avx_ = t79;
						avy_ = t80;
						avz_ = t81;
					}
					awx_ = ((awx_ + (d1_2 * r_->v[IDX((23), 84)])) + (d2_2 * r_->v[IDX((29), 84)]));
					awy_ = ((awy_ + (d1_2 * r_->v[IDX((24), 84)])) + (d2_2 * r_->v[IDX((30), 84)]));
					awz_ = ((awz_ + (d1_2 * r_->v[IDX((25), 84)])) + (d2_2 * r_->v[IDX((31), 84)]));
					{
						double t82 = (bvx_ - (imb_ * px_1));
						double t83 = (bvy_ - (imb_ * py_1));
						double t84 = (bvz_ - (imb_ * pz_1));
						bvx_ = t82;
						bvy_ = t83;
						bvz_ = t84;
					}
					bwx_ = ((bwx_ - (d1_2 * r_->v[IDX((41), 84)])) - (d2_2 * r_->v[IDX((47), 84)]));
					bwy_ = ((bwy_ - (d1_2 * r_->v[IDX((42), 84)])) - (d2_2 * r_->v[IDX((48), 84)]));
					bwz_ = ((bwz_ - (d1_2 * r_->v[IDX((43), 84)])) - (d2_2 * r_->v[IDX((49), 84)]));
				}
				{
					double t85 = avx_;
					double t86 = avy_;
					double t87 = avz_;
					double t88 = awx_;
					double t89 = awy_;
					double t90 = awz_;
					a_->vx = t85;
					a_->vy = t86;
					a_->vz = t87;
					a_->wx = t88;
					a_->wy = t89;
					a_->wz = t90;
				}
				{
					double t91 = bvx_;
					double t92 = bvy_;
					double t93 = bvz_;
					double t94 = bwx_;
					double t95 = bwy_;
					double t96 = bwz_;
					b_->vx = t91;
					b_->vy = t92;
					b_->vz = t93;
					b_->wx = t94;
					b_->wy = t95;
					b_->wz = t96;
				}
			}
		}
		continue_1: ;
	}
	{
		return dm_;
	}
}

// core/world.lua:1963 world.flatOn
static int world_flatOn(Ctx *restrict X, Body *b_, double tol_, double a1_, double a2_, double a3_) {
	if ((b_->bevel > 0.0)) {
		double hz2_ = (2.0 * b_->hz);
		double m3_ = ((a3_ < 0.0) ? -(a3_) : a3_);
		if (((m3_ * m3_) >= ((a1_ * a1_) + (a2_ * a2_)))) {
			{
				return ((((2.0 * b_->hx) * (((a1_ < 0.0) ? -(a1_) : a1_))) <= tol_) && (((2.0 * b_->hy) * (((a2_ < 0.0) ? -(a2_) : a2_))) <= tol_));
			}
		}
		if (((hz2_ * m3_) > tol_)) {
			{
				return 0;
			}
		}
		double c_ = b_->bevel;
		double best_ = (double)(-(1));
		double w_ = 0.0;
		double tx_ = 0.0;
		double ty_ = 0.0;
		for (int64_t k_ = 1, e1 = 4; k_ <= e1; k_++) {
			double nx_ = NIL;
			double ny_ = NIL;
			double wk_ = NIL;
			if ((k_ == 1)) {
				{
					double t2 = (2.0 * ((b_->hy - c_)));
					nx_ = 1.0;
					ny_ = 0.0;
					wk_ = t2;
				}
			} else if ((k_ == 2)) {
				{
					double t3 = (2.0 * ((b_->hx - c_)));
					nx_ = 0.0;
					ny_ = 1.0;
					wk_ = t3;
				}
			} else if ((k_ == 3)) {
				{
					double t4 = (sqrt((double)(0.5)));
					double t5 = (sqrt((double)(0.5)));
					double t6 = (1.4142135623730951 * c_);
					nx_ = t4;
					ny_ = t5;
					wk_ = t6;
				}
			} else {
				{
					double t7 = (sqrt((double)(0.5)));
					double t8 = -((sqrt((double)(0.5))));
					double t9 = (1.4142135623730951 * c_);
					nx_ = t7;
					ny_ = t8;
					wk_ = t9;
				}
			}
			double d_ = ((nx_ * a1_) + (ny_ * a2_));
			if ((d_ < 0.0)) {
				d_ = -(d_);
			}
			if ((d_ > best_)) {
				{
					double t10 = d_;
					double t11 = wk_;
					double t12 = -(ny_);
					double t13 = nx_;
					best_ = t10;
					w_ = t11;
					tx_ = t12;
					ty_ = t13;
				}
			}
		}
		double across_ = ((tx_ * a1_) + (ty_ * a2_));
		if ((across_ < 0.0)) {
			across_ = -(across_);
		}
		{
			return ((w_ * across_) <= tol_);
		}
	}
	if ((a1_ < 0.0)) {
		a1_ = -(a1_);
	}
	if ((a2_ < 0.0)) {
		a2_ = -(a2_);
	}
	if ((a3_ < 0.0)) {
		a3_ = -(a3_);
	}
	double r_ = ({ double t14 = b_->sideRadius; !isnil(t14) ? t14 : 0.0; });
	double e_ = ({ double t15 = b_->endRadius; !isnil(t15) ? t15 : 0.0; });
	double hx2_ = (2.0 * ((b_->hx - r_)));
	double hy2_ = (2.0 * ((b_->hy - r_)));
	double hz2_1 = (2.0 * ((b_->hz - e_)));
	if (((a3_ >= a1_) && (a3_ >= a2_))) {
		{
			return (((hx2_ * a1_) <= tol_) && ((hy2_ * a2_) <= tol_));
		}
	}
	if ((a1_ >= a2_)) {
		{
			return (((hy2_ * a2_) <= tol_) && ((hz2_1 * a3_) <= tol_));
		}
	}
	{
		return (((hx2_ * a1_) <= tol_) && ((hz2_1 * a3_) <= tol_));
	}
}

// core/world.lua:2000 world.boxFlat
static int world_boxFlat(Ctx *restrict X, Body *b_, double tol_) {
	{
		return world_flatOn(X, b_, tol_, b_->r31, b_->r32, b_->r33);
	}
}

// core/world.lua:2007 world.supported
static int world_supported(Ctx *restrict X, Body *b_, int64_t nPair_, double slop_) {
	int64_t k_ = 0;
	for (int64_t i_ = (nPair_ + 1), e1 = X->collide_n; i_ <= e1; i_++) {
		if (((X->collide_A[IDX(i_, CAP_contacts)] == b_) && (((b_->gN[IDX(X->collide_slot[IDX(i_, CAP_contacts)], CAP_slots)] > 0.0) || (X->collide_sep[IDX(i_, CAP_contacts)] <= slop_))))) {
			k_ = (k_ + 1);
			{
				double t2 = X->collide_px[IDX(i_, CAP_contacts)];
				double t3 = X->collide_py[IDX(i_, CAP_contacts)];
				X->world_SUPX[IDX(k_, CAP_small)] = t2;
				X->world_SUPY[IDX(k_, CAP_small)] = t3;
			}
		}
	}
	if ((k_ < 3)) {
		{
			return 0;
		}
	}
	double x_ = b_->x;
	double y_ = b_->y;
	for (int64_t i_1 = 1, e4 = (k_ - 2); i_1 <= e4; i_1++) {
		double ax_ = (X->world_SUPX[IDX(i_1, CAP_small)] - x_);
		double ay_ = (X->world_SUPY[IDX(i_1, CAP_small)] - y_);
		for (int64_t j_ = (i_1 + 1), e5 = (k_ - 1); j_ <= e5; j_++) {
			double bx_ = (X->world_SUPX[IDX(j_, CAP_small)] - x_);
			double by_ = (X->world_SUPY[IDX(j_, CAP_small)] - y_);
			double ab_ = ((ax_ * by_) - (ay_ * bx_));
			for (int64_t m_ = (j_ + 1), e6 = k_; m_ <= e6; m_++) {
				double cx_ = (X->world_SUPX[IDX(m_, CAP_small)] - x_);
				double cy_ = (X->world_SUPY[IDX(m_, CAP_small)] - y_);
				double bc_ = ((bx_ * cy_) - (by_ * cx_));
				double ca_ = ((cx_ * ay_) - (cy_ * ax_));
				if ((((((ab_ >= 0.0) && (bc_ >= 0.0)) && (ca_ >= 0.0))) || ((((ab_ <= 0.0) && (bc_ <= 0.0)) && (ca_ <= 0.0))))) {
					if ((((ab_ != 0.0) || (bc_ != 0.0)) || (ca_ != 0.0))) {
						{
							return 1;
						}
					}
				}
			}
		}
	}
	{
		return 0;
	}
}

// core/world.lua:2038 world.rollResist
static void world_rollResist(Ctx *restrict X, Body *b_, double lever_, double impulse_) {
	double L_ = (lever_ * impulse_);
	if ((L_ <= 0.0)) {
		return;
	}
	double wx_ = b_->wx;
	double wy_ = b_->wy;
	double wz_ = b_->wz;
	double w2_ = (((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_));
	if ((w2_ < 1e-12)) {
		return;
	}
	double wn_ = sqrt(w2_);
	double ux_ = (wx_ / wn_);
	double uy_ = (wy_ / wn_);
	double uz_ = (wz_ / wn_);
	double ix_ = (((b_->i11 * ux_) + (b_->i12 * uy_)) + (b_->i13 * uz_));
	double iy_ = (((b_->i12 * ux_) + (b_->i22 * uy_)) + (b_->i23 * uz_));
	double iz_ = (((b_->i13 * ux_) + (b_->i23 * uy_)) + (b_->i33 * uz_));
	double stop_ = (wn_ / ((((ux_ * ix_) + (uy_ * iy_)) + (uz_ * iz_))));
	if ((L_ >= stop_)) {
		{
			b_->wx = 0.0;
			b_->wy = 0.0;
			b_->wz = 0.0;
		}
	} else {
		{
			double t1 = (wx_ - (L_ * ix_));
			double t2 = (wy_ - (L_ * iy_));
			double t3 = (wz_ - (L_ * iz_));
			b_->wx = t1;
			b_->wy = t2;
			b_->wz = t3;
		}
	}
}

// core/world.lua:2080 world.atTouch
static void world_atTouch(Ctx *restrict X, Body *A_, Body *B_, int64_t before_, double margin_, double tmargin_, double dt_) {
	int64_t n_ = X->collide_n;
	double best_ = HUGE_VAL;
	int64_t bi_ = 0;
	for (int64_t i_ = (before_ + 1), e1 = n_; i_ <= e1; i_++) {
		if ((X->collide_sep[IDX(i_, CAP_contacts)] < best_)) {
			{
				double t2 = X->collide_sep[IDX(i_, CAP_contacts)];
				int64_t t3 = i_;
				best_ = t2;
				bi_ = t3;
			}
		}
	}
	if ((best_ <= tmargin_)) {
		return;
	}
	double nx_ = X->collide_nx[IDX(bi_, CAP_contacts)];
	double ny_ = X->collide_ny[IDX(bi_, CAP_contacts)];
	double nz_ = X->collide_nz[IDX(bi_, CAP_contacts)];
	double px_ = X->collide_px[IDX(bi_, CAP_contacts)];
	double py_ = X->collide_py[IDX(bi_, CAP_contacts)];
	double pz_ = X->collide_pz[IDX(bi_, CAP_contacts)];
	double rx_ = (px_ - A_->x);
	double ry_ = (py_ - A_->y);
	double rz_ = (pz_ - A_->z);
	double avx_ = A_->vx;
	double avy_ = A_->vy;
	double avz_ = A_->vz;
	double awx_ = A_->wx;
	double awy_ = A_->wy;
	double awz_ = A_->wz;
	double bvx_ = 0.0;
	double bvy_ = 0.0;
	double bvz_ = 0.0;
	int bAwake_ = B_->awake;
	if (bAwake_) {
		{
			double t4 = B_->vx;
			double t5 = B_->vy;
			double t6 = B_->vz;
			bvx_ = t4;
			bvy_ = t5;
			bvz_ = t6;
		}
	}
	double vx_ = (((avx_ + (awy_ * rz_)) - (awz_ * ry_)) - bvx_);
	double vy_ = (((avy_ + (awz_ * rx_)) - (awx_ * rz_)) - bvy_);
	double vz_ = (((avz_ + (awx_ * ry_)) - (awy_ * rx_)) - bvz_);
	double closing_ = -(((((vx_ * nx_) + (vy_ * ny_)) + (vz_ * nz_))));
	if ((closing_ < (double)((2)))) {
		return;
	}
	double toi_ = (best_ / closing_);
	if ((toi_ >= dt_)) {
		return;
	}
	double ax_ = A_->x;
	double ay_ = A_->y;
	double az_ = A_->z;
	double u1_ = A_->r13;
	double u2_ = A_->r23;
	double u3_ = A_->r33;
	double bx_ = B_->x;
	double by_ = B_->y;
	double bz_ = B_->z;
	{
		double t7 = (ax_ + (avx_ * toi_));
		double t8 = (ay_ + (avy_ * toi_));
		double t9 = (az_ + (avz_ * toi_));
		A_->x = t7;
		A_->y = t8;
		A_->z = t9;
	}
	double w1_ = (u1_ + ((((awy_ * u3_) - (awz_ * u2_))) * toi_));
	double w2_ = (u2_ + ((((awz_ * u1_) - (awx_ * u3_))) * toi_));
	double w3_ = (u3_ + ((((awx_ * u2_) - (awy_ * u1_))) * toi_));
	double l_ = (1.0 / sqrt((((w1_ * w1_) + (w2_ * w2_)) + (w3_ * w3_))));
	{
		double t10 = (w1_ * l_);
		double t11 = (w2_ * l_);
		double t12 = (w3_ * l_);
		A_->r13 = t10;
		A_->r23 = t11;
		A_->r33 = t12;
	}
	if (bAwake_) {
		{
			double t13 = (bx_ + (bvx_ * toi_));
			double t14 = (by_ + (bvy_ * toi_));
			double t15 = (bz_ + (bvz_ * toi_));
			B_->x = t13;
			B_->y = t14;
			B_->z = t15;
		}
	}
	X->collide_n = before_;
	collide_capsuleBox(X, A_, B_, margin_);
	int64_t m_ = X->collide_n;
	{
		double t17 = ax_;
		double t18 = ay_;
		double t19 = az_;
		double t20 = u1_;
		double t21 = u2_;
		double t22 = u3_;
		A_->x = t17;
		A_->y = t18;
		A_->z = t19;
		A_->r13 = t20;
		A_->r23 = t21;
		A_->r33 = t22;
	}
	if (bAwake_) {
		{
			double t23 = bx_;
			double t24 = by_;
			double t25 = bz_;
			B_->x = t23;
			B_->y = t24;
			B_->z = t25;
		}
	}
	if ((m_ == before_)) {
		collide_capsuleBox(X, A_, B_, margin_);
		return;
	}
	for (int64_t i_1 = (before_ + 1), e27 = m_; i_1 <= e27; i_1++) {
		double qx_ = X->collide_px[IDX(i_1, CAP_contacts)];
		double qy_ = X->collide_py[IDX(i_1, CAP_contacts)];
		double qz_ = X->collide_pz[IDX(i_1, CAP_contacts)];
		double sx_ = ((qx_ - A_->x) - (avx_ * toi_));
		double sy_ = ((qy_ - A_->y) - (avy_ * toi_));
		double sz_ = ((qz_ - A_->z) - (avz_ * toi_));
		double pvx_ = ((avx_ + (awy_ * sz_)) - (awz_ * sy_));
		double pvy_ = ((avy_ + (awz_ * sx_)) - (awx_ * sz_));
		double pvz_ = ((avz_ + (awx_ * sy_)) - (awy_ * sx_));
		{
			double t28 = (qx_ - (pvx_ * toi_));
			double t29 = (qy_ - (pvy_ * toi_));
			double t30 = (qz_ - (pvz_ * toi_));
			X->collide_px[IDX(i_1, CAP_contacts)] = t28;
			X->collide_py[IDX(i_1, CAP_contacts)] = t29;
			X->collide_pz[IDX(i_1, CAP_contacts)] = t30;
		}
		double cnx_ = X->collide_nx[IDX(i_1, CAP_contacts)];
		double cny_ = X->collide_ny[IDX(i_1, CAP_contacts)];
		double cnz_ = X->collide_nz[IDX(i_1, CAP_contacts)];
		X->collide_sep[IDX(i_1, CAP_contacts)] = (X->collide_sep[IDX(i_1, CAP_contacts)] - (((((((pvx_ - bvx_)) * cnx_) + (((pvy_ - bvy_)) * cny_)) + (((pvz_ - bvz_)) * cnz_))) * toi_));
	}
}

// core/world.lua:2142 world.atEnd
static void world_atEnd(Ctx *restrict X, Body *A_, Body *B_, int64_t before_, double margin_, double dt_) {
	double wx_ = A_->wx;
	double wy_ = A_->wy;
	double wz_ = A_->wz;
	double u1_ = A_->r13;
	double u2_ = A_->r23;
	double u3_ = A_->r33;
	double wu_ = (((wx_ * u1_) + (wy_ * u2_)) + (wz_ * u3_));
	double cx_ = (wx_ - (wu_ * u1_));
	double cy_ = (wy_ - (wu_ * u2_));
	double cz_ = (wz_ - (wu_ * u3_));
	double sweep_ = (A_->hl * dt_);
	if ((((((((cx_ * cx_) + (cy_ * cy_)) + (cz_ * cz_))) * sweep_) * sweep_) <= (A_->r * A_->r))) {
		return;
	}
	int64_t n0_ = X->collide_n;
	double ax_ = A_->x;
	double ay_ = A_->y;
	double az_ = A_->z;
	double avx_ = A_->vx;
	double avy_ = A_->vy;
	double avz_ = A_->vz;
	double bx_ = B_->x;
	double by_ = B_->y;
	double bz_ = B_->z;
	double bvx_ = 0.0;
	double bvy_ = 0.0;
	double bvz_ = 0.0;
	int bAwake_ = B_->awake;
	if (bAwake_) {
		{
			double t1 = B_->vx;
			double t2 = B_->vy;
			double t3 = B_->vz;
			bvx_ = t1;
			bvy_ = t2;
			bvz_ = t3;
		}
	}
	{
		double t4 = (ax_ + (avx_ * dt_));
		double t5 = (ay_ + (avy_ * dt_));
		double t6 = (az_ + (avz_ * dt_));
		A_->x = t4;
		A_->y = t5;
		A_->z = t6;
	}
	double w1_ = (u1_ + ((((wy_ * u3_) - (wz_ * u2_))) * dt_));
	double w2_ = (u2_ + ((((wz_ * u1_) - (wx_ * u3_))) * dt_));
	double w3_ = (u3_ + ((((wx_ * u2_) - (wy_ * u1_))) * dt_));
	double l_ = (1.0 / sqrt((((w1_ * w1_) + (w2_ * w2_)) + (w3_ * w3_))));
	{
		double t7 = (w1_ * l_);
		double t8 = (w2_ * l_);
		double t9 = (w3_ * l_);
		A_->r13 = t7;
		A_->r23 = t8;
		A_->r33 = t9;
	}
	if (bAwake_) {
		{
			double t10 = (bx_ + (bvx_ * dt_));
			double t11 = (by_ + (bvy_ * dt_));
			double t12 = (bz_ + (bvz_ * dt_));
			B_->x = t10;
			B_->y = t11;
			B_->z = t12;
		}
	}
	collide_capsuleBox(X, A_, B_, margin_);
	{
		double t14 = ax_;
		double t15 = ay_;
		double t16 = az_;
		double t17 = u1_;
		double t18 = u2_;
		double t19 = u3_;
		A_->x = t14;
		A_->y = t15;
		A_->z = t16;
		A_->r13 = t17;
		A_->r23 = t18;
		A_->r33 = t19;
	}
	if (bAwake_) {
		{
			double t20 = bx_;
			double t21 = by_;
			double t22 = bz_;
			B_->x = t20;
			B_->y = t21;
			B_->z = t22;
		}
	}
	int64_t j_ = n0_;
	for (int64_t i_ = (n0_ + 1), e23 = X->collide_n; i_ <= e23; i_++) {
		double qx_ = X->collide_px[IDX(i_, CAP_contacts)];
		double qy_ = X->collide_py[IDX(i_, CAP_contacts)];
		double qz_ = X->collide_pz[IDX(i_, CAP_contacts)];
		double sx_ = ((qx_ - ax_) - (avx_ * dt_));
		double sy_ = ((qy_ - ay_) - (avy_ * dt_));
		double sz_ = ((qz_ - az_) - (avz_ * dt_));
		double pvx_ = ((avx_ + (wy_ * sz_)) - (wz_ * sy_));
		double pvy_ = ((avy_ + (wz_ * sx_)) - (wx_ * sz_));
		double pvz_ = ((avz_ + (wx_ * sy_)) - (wy_ * sx_));
		double px_ = (qx_ - (pvx_ * dt_));
		double py_ = (qy_ - (pvy_ * dt_));
		double pz_ = (qz_ - (pvz_ * dt_));
		int new_ = 1;
		for (int64_t k_ = (before_ + 1), e24 = n0_; k_ <= e24; k_++) {
			double dx_ = (X->collide_px[IDX(k_, CAP_contacts)] - px_);
			double dy_ = (X->collide_py[IDX(k_, CAP_contacts)] - py_);
			double dz_ = (X->collide_pz[IDX(k_, CAP_contacts)] - pz_);
			if (((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)) < ((0.01) * (0.01)))) {
				new_ = 0;
				break;
			}
		}
		if (new_) {
			j_ = (j_ + 1);
			double nx_ = X->collide_nx[IDX(i_, CAP_contacts)];
			double ny_ = X->collide_ny[IDX(i_, CAP_contacts)];
			double nz_ = X->collide_nz[IDX(i_, CAP_contacts)];
			{
				Body *t25 = X->collide_A[IDX(i_, CAP_contacts)];
				Body *t26 = X->collide_B[IDX(i_, CAP_contacts)];
				int64_t t27 = X->collide_slot[IDX(i_, CAP_contacts)];
				X->collide_A[IDX(j_, CAP_contacts)] = t25;
				X->collide_B[IDX(j_, CAP_contacts)] = t26;
				X->collide_slot[IDX(j_, CAP_contacts)] = t27;
			}
			{
				double t28 = px_;
				double t29 = py_;
				double t30 = pz_;
				X->collide_px[IDX(j_, CAP_contacts)] = t28;
				X->collide_py[IDX(j_, CAP_contacts)] = t29;
				X->collide_pz[IDX(j_, CAP_contacts)] = t30;
			}
			{
				double t31 = nx_;
				double t32 = ny_;
				double t33 = nz_;
				X->collide_nx[IDX(j_, CAP_contacts)] = t31;
				X->collide_ny[IDX(j_, CAP_contacts)] = t32;
				X->collide_nz[IDX(j_, CAP_contacts)] = t33;
			}
			X->collide_sep[IDX(j_, CAP_contacts)] = (X->collide_sep[IDX(i_, CAP_contacts)] - (((((((pvx_ - bvx_)) * nx_) + (((pvy_ - bvy_)) * ny_)) + (((pvz_ - bvz_)) * nz_))) * dt_));
		}
	}
	X->collide_n = j_;
}

// core/world.lua:2193 world.nearFixture
static int world_nearFixture(Ctx *restrict X, Body *f_, double dx_, double dy_, double dz_, double reach_) {
	dx_ = dmax(0.0, (fabs(dx_) - f_->hx));
	dy_ = dmax(0.0, (fabs(dy_) - f_->hy));
	dz_ = dmax(0.0, (fabs(dz_) - f_->hz));
	{
		return ((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)) < (reach_ * reach_));
	}
}

// core/world.lua:2214 world.loneRefresh
static void world_loneRefresh(Ctx *restrict X, World *w_) {
	Body **bodies_ = w_->bodies;
	Body *lone_ = NULL;
	int64_t count_ = 0;
	double top_ = -(1e9);
	for (int64_t i_ = 1, e1 = w_->n; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		if (b_->awake) {
			count_ = (count_ + 1);
			lone_ = b_;
		} else {
			double h_ = (b_->z + (({ double t2 = (b_->fixture ? b_->hz : NIL); !isnil(t2) ? t2 : b_->radius; })));
			if ((h_ > top_)) {
				top_ = h_;
			}
		}
	}
	w_->lone = ({ Body *t3 = (((count_ == 1)) ? lone_ : NULL); (t3) != NULL ? t3 : NULL; });
	w_->loneTop = top_;
	w_->loneEpoch = X->world_epoch;
}

// core/world.lua:2234 world.decayDig
static void world_decayDig(Ctx *restrict X, Body *b_, WTune *t_, double dt_, Surf *surf_, double impulse_) {
	if ((((t_->releaseDig > 0.0) && (impulse_ <= 0.0)) && (body_lowestZ(X, b_) > t_->margin))) {
		b_->dig = 0.0;
	} else {
		b_->dig = (b_->dig * exp((-(dt_) / surf_->digTime)));
		if ((b_->dig < 1e-5)) {
			b_->dig = 0.0;
		}
	}
}

// core/world.lua:2244 world.loneStep
static int world_loneStep(Ctx *restrict X, World *w_, Body *b_, WTune *t_, Prof *P_) {
	double dt_ = t_->dt;
	double g_ = ({ double t1 = ((w_->law) != NULL ? w_->law->g : NIL); !isnil(t1) ? t1 : t_->g; });
	double vx_ = b_->vx;
	double vy_ = b_->vy;
	double vz_ = b_->vz;
	double wx_ = b_->wx;
	double wy_ = b_->wy;
	double wz_ = b_->wz;
	double r_ = b_->radius;
	double avz_ = ((vz_ < 0.0) ? -(vz_) : vz_);
	double spin_ = ((sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_))) * 1.5) * r_);
	double low_ = (((b_->z - r_) - t_->margin) - (0.001));
	if ((t_->groundSub > 0.0)) {
		avz_ = sqrt((((vx_ * vx_) + (vy_ * vy_)) + (vz_ * vz_)));
	}
	if ((low_ <= ((((avz_ + (g_ * dt_)) + spin_)) * dt_))) {
		{
			return 0;
		}
	}
	if (((low_ - w_->loneTop) <= ((((sqrt((((vx_ * vx_) + (vy_ * vy_)) + (vz_ * vz_))) + (g_ * dt_)) + spin_)) * dt_))) {
		{
			return 0;
		}
	}
	double pc_ = NIL;
	double pt_ = NIL;
	w_->awakeCount = 1;
	b_->vz = (vz_ - (g_ * dt_));
	if (((b_ == w_->projectile) && !((w_->firstContact) != NULL))) {
		world_airDrag(X, w_, b_, dt_);
	}
	int drillTurn_ = ((!isnil(b_->aeroK) && (b_ == w_->projectile)) && !((w_->firstContact) != NULL));
	int freeTurn_ = ((((t_->freeTurn > 0.0) && t_->gyro) && same(b_->Ix, b_->Iy)) && ((!(drillTurn_) || (b_->aeroK == 0.0))));
	if (((!(freeTurn_) && !(drillTurn_)) && t_->gyro)) {
		world_gyro(X, b_, dt_);
	}
	b_->groundImpulse = 0.0;
	b_->plough = 0.0;
	X->collide_n = 0;
	w_->contacts = 0;
	X->world_nRec = 0;
	double h_ = (0.5 * dt_);
	world_moveFree(X, b_, vx_, vy_, vz_, h_);
	if (freeTurn_) {
		body_freeTurn(X, b_, wx_, wy_, wz_, dt_);
	} else if (drillTurn_) {
		world_flightTurn(X, w_, b_, dt_, t_->flightTurns, t_->gyro);
	} else {
		double qw_ = b_->qw;
		double qx_ = b_->qx;
		double qy_ = b_->qy;
		double qz_ = b_->qz;
		{
			double t7 = b_->wx;
			double t8 = b_->wy;
			double t9 = b_->wz;
			wx_ = t7;
			wy_ = t8;
			wz_ = t9;
		}
		double dw_ = -(((((wx_ * qx_) + (wy_ * qy_)) + (wz_ * qz_))));
		double dx_ = (((wx_ * qw_) + (wy_ * qz_)) - (wz_ * qy_));
		double dy_ = (((wy_ * qw_) + (wz_ * qx_)) - (wx_ * qz_));
		double dz_ = (((wz_ * qw_) + (wx_ * qy_)) - (wy_ * qx_));
		{
			double t10 = (qw_ + (h_ * dw_));
			double t11 = (qx_ + (h_ * dx_));
			double t12 = (qy_ + (h_ * dy_));
			double t13 = (qz_ + (h_ * dz_));
			qw_ = t10;
			qx_ = t11;
			qy_ = t12;
			qz_ = t13;
		}
		double qn_ = sqrt(((((qw_ * qw_) + (qx_ * qx_)) + (qy_ * qy_)) + (qz_ * qz_)));
		if ((qn_ < 1e-12)) {
			{
				qw_ = 1.0;
				qx_ = 0.0;
				qy_ = 0.0;
				qz_ = 0.0;
			}
		} else {
			qn_ = (1.0 / qn_);
			{
				double t14 = (qw_ * qn_);
				double t15 = (qx_ * qn_);
				double t16 = (qy_ * qn_);
				double t17 = (qz_ * qn_);
				qw_ = t14;
				qx_ = t15;
				qy_ = t16;
				qz_ = t17;
			}
		}
		{
			double t18 = qw_;
			double t19 = qx_;
			double t20 = qy_;
			double t21 = qz_;
			b_->qw = t18;
			b_->qx = t19;
			b_->qy = t20;
			b_->qz = t21;
		}
		double xx_ = (qx_ * qx_);
		double yy_ = (qy_ * qy_);
		double zz_ = (qz_ * qz_);
		double xy_ = (qx_ * qy_);
		double xz_ = (qx_ * qz_);
		double yz_ = (qy_ * qz_);
		double xw_ = (qw_ * qx_);
		double yw_ = (qw_ * qy_);
		double zw_ = (qw_ * qz_);
		double r11_ = (1.0 - (2.0 * ((yy_ + zz_))));
		double r12_ = (2.0 * ((xy_ - zw_)));
		double r13_ = (2.0 * ((xz_ + yw_)));
		double r21_ = (2.0 * ((xy_ + zw_)));
		double r22_ = (1.0 - (2.0 * ((xx_ + zz_))));
		double r23_ = (2.0 * ((yz_ - xw_)));
		double r31_ = (2.0 * ((xz_ - yw_)));
		double r32_ = (2.0 * ((yz_ + xw_)));
		double r33_ = (1.0 - (2.0 * ((xx_ + yy_))));
		{
			double t22 = r11_;
			double t23 = r12_;
			double t24 = r13_;
			double t25 = r21_;
			double t26 = r22_;
			double t27 = r23_;
			double t28 = r31_;
			double t29 = r32_;
			double t30 = r33_;
			b_->r11 = t22;
			b_->r12 = t23;
			b_->r13 = t24;
			b_->r21 = t25;
			b_->r22 = t26;
			b_->r23 = t27;
			b_->r31 = t28;
			b_->r32 = t29;
			b_->r33 = t30;
		}
		double ia_ = b_->iIx;
		double ic_ = b_->iIy;
		double ie_ = b_->iIz;
		b_->i11 = ((((r11_ * r11_) * ia_) + ((r12_ * r12_) * ic_)) + ((r13_ * r13_) * ie_));
		b_->i12 = ((((r11_ * r21_) * ia_) + ((r12_ * r22_) * ic_)) + ((r13_ * r23_) * ie_));
		b_->i13 = ((((r11_ * r31_) * ia_) + ((r12_ * r32_) * ic_)) + ((r13_ * r33_) * ie_));
		b_->i22 = ((((r21_ * r21_) * ia_) + ((r22_ * r22_) * ic_)) + ((r23_ * r23_) * ie_));
		b_->i23 = ((((r21_ * r31_) * ia_) + ((r22_ * r32_) * ic_)) + ((r23_ * r33_) * ie_));
		b_->i33 = ((((r31_ * r31_) * ia_) + ((r32_ * r32_) * ic_)) + ((r33_ * r33_) * ie_));
	}
	w_->time = (w_->time + dt_);
	w_->steps = (w_->steps + 1);
	w_->loneStep = w_->steps;
	if ((b_->dig > 0.0)) {
		world_decayDig(X, b_, t_, dt_, w_->surface, 0.0);
	}
	double sinTopple_ = sin(lrad(t_->toppleDeg));
	double r33_1 = b_->r33;
	if (((((b_->shape == 1) && !(b_->toppled)) && (r33_1 <= sinTopple_)) && (r33_1 >= -(sinTopple_)))) {
		b_->toppled = 1;
		b_->toppleT = w_->time;
	}
	double x_ = b_->x;
	double y_ = b_->y;
	double half_ = t_->pitchHalfWidth;
	double len_ = t_->pitchLength;
	double om_ = t_->outMargin;
	if (((((x_ > (half_ + om_)) || (x_ < -(((half_ + om_))))) || (y_ < -(om_))) || (y_ > (len_ + om_)))) {
		b_->leftPitch = 1;
	}
	b_->sleepTime = 0.0;
	{
		return 1;
	}
}

// core/world.lua:2335 world.reachesSleeper
static int world_reachesSleeper(Ctx *restrict X, Body *b_, int64_t first_, double dt_) {
	for (int64_t k_ = first_, e1 = X->collide_n; k_ <= e1; k_++) {
		double gap_ = X->collide_sep[IDX(k_, CAP_contacts)];
		if ((gap_ <= 0.0)) {
			{
				return 1;
			}
		}
		double x_ = (X->collide_px[IDX(k_, CAP_contacts)] - b_->x);
		double y_ = (X->collide_py[IDX(k_, CAP_contacts)] - b_->y);
		double z_ = (X->collide_pz[IDX(k_, CAP_contacts)] - b_->z);
		double vx_ = ((b_->vx + (b_->wy * z_)) - (b_->wz * y_));
		double vy_ = ((b_->vy + (b_->wz * x_)) - (b_->wx * z_));
		double vz_ = ((b_->vz + (b_->wx * y_)) - (b_->wy * x_));
		double vn_ = (((vx_ * X->collide_nx[IDX(k_, CAP_contacts)]) + (vy_ * X->collide_ny[IDX(k_, CAP_contacts)])) + (vz_ * X->collide_nz[IDX(k_, CAP_contacts)]));
		if ((X->collide_A[IDX(k_, CAP_contacts)] != b_)) {
			vn_ = -(vn_);
		}
		if (((gap_ + (vn_ * dt_)) <= 0.0)) {
			{
				return 1;
			}
		}
	}
	{
		return 0;
	}
}

// core/world.lua:2350 world.warmScale
static double world_warmScale(Ctx *restrict X, double factor_, double dt_, double previous_, double closing_) {
	if (((closing_ > 0.0) && (dt_ > previous_))) {
		{
			return factor_;
		}
	}
	{
		return ((factor_ * dt_) / previous_);
	}
}

// core/world.lua:2361 world.wakeInStep
static void world_wakeInStep(Ctx *restrict X, Body *b_, int64_t i_, int64_t stamp_, double dt_, double g_, double cut_) {
	world_wake(X, b_);
	world_rememberMotion(X, b_, i_);
	b_->vz = (b_->vz - (g_ * dt_));
	b_->groundImpulse = 0.0;
	b_->wokeStep = (double)(stamp_);
	if (X->world_ISL) {
		b_->inRun = (double)(stamp_);
		if ((X->world_SEL == 1)) {
			{
				int64_t t3 = X->world_ISLE;
				double t4 = cut_;
				b_->isle = (double)(t3);
				b_->contactCut = t4;
			}
		}
		{
			double t6 = ({ double t5 = b_->runNow; !isnil(t5) ? t5 : (double)(-(2)); });
			int64_t t7 = stamp_;
			b_->runPrev = t6;
			b_->runNow = (double)(t7);
		}
		{
			double t9 = ({ double t8 = b_->dtNow; !isnil(t8) ? t8 : dt_; });
			double t10 = dt_;
			b_->dtPrev = t9;
			b_->dtNow = t10;
		}
	}
	X->world_AW[IDX(i_, CAP_bodies)] = 1;
	double vx_ = b_->vx;
	double vy_ = b_->vy;
	double vz_ = b_->vz;
	double wx_ = b_->wx;
	double wy_ = b_->wy;
	double wz_ = b_->wz;
	X->world_SPD[IDX(i_, CAP_bodies)] = (sqrt((((vx_ * vx_) + (vy_ * vy_)) + (vz_ * vz_))) + (sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_))) * b_->radius));
}

// core/world.lua:2383 world.apply
static void world_apply(Ctx *restrict X, Body *b_, int64_t i_, Tex *tex_, double rate_, double gi_, double dt_, double g_) {
	double sideTime_ = (((1.0 - X->world_ends[IDX(i_, CAP_contacts)])) * dt_);
	double amount_ = (dmin(b_->m, (gi_ / ((g_ * dt_)))) * sideTime_);
	double vx_ = b_->vx;
	double vy_ = b_->vy;
	double vz_ = b_->vz;
	double wx_ = b_->wx;
	double wy_ = b_->wy;
	double wz_ = b_->wz;
	double jx_ = 0.0;
	double jy_ = 0.0;
	double jz_ = 0.0;
	double dwx_ = 0.0;
	double dwy_ = 0.0;
	double dwz_ = 0.0;
	double path_ = 0.0;
	for (int64_t k_ = X->world_first[IDX(i_, CAP_bodies)], e1 = X->world_last[IDX(i_, CAP_bodies)]; k_ <= e1; k_++) {
		Rec *r_ = X->world_REC[IDX(k_, CAP_contacts)];
		double ln_ = r_->v[IDX((58), 84)];
		if ((ln_ > 0.0)) {
			double u_ = ((((((vx_ * r_->v[IDX((8), 84)]) + (vy_ * r_->v[IDX((9), 84)])) + (vz_ * r_->v[IDX((10), 84)])) + (wx_ * r_->v[IDX((20), 84)])) + (wy_ * r_->v[IDX((21), 84)])) + (wz_ * r_->v[IDX((22), 84)]));
			double v_ = ((((((vx_ * r_->v[IDX((11), 84)]) + (vy_ * r_->v[IDX((12), 84)])) + (vz_ * r_->v[IDX((13), 84)])) + (wx_ * r_->v[IDX((26), 84)])) + (wy_ * r_->v[IDX((27), 84)])) + (wz_ * r_->v[IDX((28), 84)]));
			double s2_ = ((u_ * u_) + (v_ * v_));
			if ((s2_ > 1e-18)) {
				double weight_ = (ln_ / gi_);
				double f_ = rate_;
				if ((s2_ < (tex_->gripSpeed * tex_->gripSpeed))) {
					f_ = (f_ + tex_->grip);
				}
				if (!isnil(tex_->plough)) {
					double d_ = (sqrt(s2_) * sideTime_);
					path_ = (path_ + (weight_ * d_));
					f_ = (f_ + (tex_->plough * ((b_->plough + d_))));
				}
				double tx_ = ((u_ * r_->v[IDX((20), 84)]) + (v_ * r_->v[IDX((26), 84)]));
				double ty_ = ((u_ * r_->v[IDX((21), 84)]) + (v_ * r_->v[IDX((27), 84)]));
				double tz_ = ((u_ * r_->v[IDX((22), 84)]) + (v_ * r_->v[IDX((28), 84)]));
				double dx_ = (((b_->i11 * tx_) + (b_->i12 * ty_)) + (b_->i13 * tz_));
				double dy_ = (((b_->i12 * tx_) + (b_->i22 * ty_)) + (b_->i23 * tz_));
				double dz_ = (((b_->i13 * tx_) + (b_->i23 * ty_)) + (b_->i33 * tz_));
				double stop_ = (s2_ / (((((b_->im * s2_) + (tx_ * dx_)) + (ty_ * dy_)) + (tz_ * dz_))));
				double scale_ = (weight_ * dmin((f_ * amount_), stop_));
				jx_ = (jx_ - (scale_ * (((u_ * r_->v[IDX((8), 84)]) + (v_ * r_->v[IDX((11), 84)])))));
				jy_ = (jy_ - (scale_ * (((u_ * r_->v[IDX((9), 84)]) + (v_ * r_->v[IDX((12), 84)])))));
				jz_ = (jz_ - (scale_ * (((u_ * r_->v[IDX((10), 84)]) + (v_ * r_->v[IDX((13), 84)])))));
				{
					double t2 = (dwx_ - (scale_ * dx_));
					double t3 = (dwy_ - (scale_ * dy_));
					double t4 = (dwz_ - (scale_ * dz_));
					dwx_ = t2;
					dwy_ = t3;
					dwz_ = t4;
				}
			}
		}
	}
	b_->plough = (b_->plough + path_);
	{
		double t5 = (vx_ + (b_->im * jx_));
		double t6 = (vy_ + (b_->im * jy_));
		double t7 = (vz_ + (b_->im * jz_));
		b_->vx = t5;
		b_->vy = t6;
		b_->vz = t7;
	}
	{
		double t8 = (wx_ + dwx_);
		double t9 = (wy_ + dwy_);
		double t10 = (wz_ + dwz_);
		b_->wx = t8;
		b_->wy = t9;
		b_->wz = t10;
	}
}

// core/world.lua:2434 world.markSupports
static void world_markSupports(Ctx *restrict X, int64_t stamp_, int64_t m_, int64_t nPair_) {
	int grew_ = 0;
	for (;;) {
		grew_ = 0;
		for (int64_t i_ = 1, e1 = m_; i_ <= e1; i_++) {
			Rec *r_ = X->world_REC[IDX(i_, CAP_contacts)];
			if ((r_->v[IDX((4), 84)] > (double)(nPair_))) {
				break;
			}
			if ((r_->v[IDX((58), 84)] > 0.0)) {
				double z_ = (((r_->v[IDX((58), 84)] * r_->v[IDX((7), 84)]) + (r_->v[IDX((59), 84)] * r_->v[IDX((10), 84)])) + (r_->v[IDX((60), 84)] * r_->v[IDX((13), 84)]));
				Body *a_ = r_->a;
				Body *b_ = r_->b;
				if ((z_ < 0.0)) {
					{
						Body *t2 = b_;
						Body *t3 = a_;
						a_ = t2;
						b_ = t3;
					}
				}
				if (((((((z_ != 0.0) ? a_ : NULL)) != NULL && (a_->supportStep != (double)(stamp_))) && (a_->groundImpulse == 0.0)) && (((!((b_) != NULL) || (b_->groundImpulse > 0.0)) || (b_->supportStep == (double)(stamp_)))))) {
					{
						int64_t t4 = stamp_;
						a_->supportStep = (double)(t4);
						grew_ = 1;
					}
				}
			}
		}
		if (!(grew_)) break;
	}
}

// core/world.lua:2466 world.loadTurf
static void world_loadTurf(Ctx *restrict X, Rec *h_, double stiffness_, double rs_, double dt_, int pitch_) {
	double first_ = HUGE_VAL;
	for (int64_t q_ = 0, e1 = (int64_t)floor((h_->v[IDX((64), 84)] - 1.0)); q_ <= e1; q_++) {
		Rec *r_ = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_), 84)]), CAP_contacts)];
		if (r_->impact) {
			first_ = dmin(first_, dmax(0.0, (X->collide_sep[IDX((int64_t)(r_->v[IDX((4), 84)]), CAP_contacts)] / -(r_->v[IDX((55), 84)]))));
		}
	}
	if ((first_ > dt_)) {
		return;
	}
	for (int64_t q_1 = 0, e2 = (int64_t)floor((h_->v[IDX((64), 84)] - 1.0)); q_1 <= e2; q_1++) {
		Rec *r_1 = X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_1), 84)]), CAP_contacts)];
		double speed_ = -(r_1->v[IDX((55), 84)]);
		if ((speed_ > rs_)) {
			double idx_ = r_1->v[IDX((4), 84)];
			double gap_ = dmax(0.0, (X->collide_sep[IDX((int64_t)(idx_), CAP_contacts)] - (speed_ * first_)));
			double yield_ = ({ double t3 = (pitch_ ? h_->a->gYf[IDX(X->collide_slot[IDX((int64_t)(idx_), CAP_contacts)], CAP_slots)] : NIL); !isnil(t3) ? t3 : 1.0; });
			double loss_ = (gap_ * sqrt((stiffness_ / ((r_1->v[IDX((50), 84)] * yield_)))));
			if ((loss_ < speed_)) {
				r_1->v[IDX((62), 84)] = dmax(r_1->v[IDX((54), 84)], ((r_1->v[IDX((57), 84)] * speed_) - (((1.0 + r_1->v[IDX((57), 84)])) * loss_)));
			}
		}
	}
}

// core/world.lua:2507 world.stageForces
static struct R_world_stageForces world_stageForces(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, Body **bodies_, double cut_, double g_, int64_t nb_, Surf *surf_) {
	int64_t awakeCount_ = 0;
	int useGyro_ = t_->gyro;
	int inAir_ = !((w_->firstContact) != NULL);
	if ((!isnil(((((t_->deadLanding > 0.0) ? w_->projectile : NULL)) != NULL ? w_->projectile->dead : NIL)) && ((!(X->world_ISL) || (((X->world_DEADOK && w_->projectile->awake) && (((X->world_SEL == 0) || (!(((w_->projectile->isle == (double)(X->world_ISLE)))) == !(((X->world_SEL == 1)))))))))))) {
		X->world_DEADOK = 0;
		Body *pj_ = w_->projectile;
		if (((w_->time - pj_->deadAt) > t_->deadHold)) {
			pj_->dead = NIL;
		} else if ((-(pj_->r33) > t_->deadFlat)) {
			double ux_ = pj_->r13;
			double uy_ = pj_->r23;
			double uz_ = pj_->r33;
			double hl_ = sqrt(((ux_ * ux_) + (uy_ * uy_)));
			double px_ = NIL;
			double py_ = NIL;
			double fx_ = NIL;
			double fy_ = NIL;
			if ((hl_ > 0.0)) {
				{
					double t1 = (-(uy_) / hl_);
					double t2 = (ux_ / hl_);
					double t3 = (ux_ / hl_);
					double t4 = (uy_ / hl_);
					px_ = t1;
					py_ = t2;
					fx_ = t3;
					fy_ = t4;
				}
			} else {
				double hv_ = sqrt(((pj_->vx * pj_->vx) + (pj_->vy * pj_->vy)));
				if ((hv_ > 0.0)) {
					{
						double t5 = (pj_->vx / hv_);
						double t6 = (pj_->vy / hv_);
						fx_ = t5;
						fy_ = t6;
					}
				} else {
					{
						fx_ = 0.0;
						fy_ = 1.0;
					}
				}
				{
					double t7 = -(fy_);
					double t8 = fx_;
					px_ = t7;
					py_ = t8;
				}
			}
			double wp_ = ((pj_->wx * px_) + (pj_->wy * py_));
			double k_ = pj_->dead;
			{
				double t9 = ((k_ * ux_) + (wp_ * px_));
				double t10 = ((k_ * uy_) + (wp_ * py_));
				double t11 = (k_ * uz_);
				pj_->wx = t9;
				pj_->wy = t10;
				pj_->wz = t11;
			}
			double vf_ = ((pj_->vx * fx_) + (pj_->vy * fy_));
			{
				double t12 = (vf_ * fx_);
				double t13 = (vf_ * fy_);
				pj_->vx = t12;
				pj_->vy = t13;
			}
		} else {
			double k_1 = (pj_->dead * t_->deadRoll);
			double ux_1 = pj_->r13;
			double uy_1 = pj_->r23;
			{
				double t14 = (k_1 * ux_1);
				double t15 = (k_1 * uy_1);
				pj_->wx = t14;
				pj_->wy = t15;
				pj_->wz = 0.0;
			}
			{
				double t16 = ((k_1 * 0.035) * uy_1);
				double t17 = ((-(k_1) * 0.035) * ux_1);
				pj_->vx = t16;
				pj_->vy = t17;
				pj_->vz = 0.0;
			}
			pj_->dead = NIL;
		}
	}
	if (((inAir_ && (t_->deadLanding > 0.0)) && !(!isnil(surf_->dustWork)))) {
		Body *pj_1 = w_->projectile;
		if (!isnil(((pj_1) != NULL ? pj_1->aeroK : NIL))) {
			double wu_ = (((pj_1->wx * pj_1->r13) + (pj_1->wy * pj_1->r23)) + (pj_1->wz * pj_1->r33));
			pj_1->flySpin = wu_;
			pj_1->flyTurn = sqrt(dmax(0.0, ((((pj_1->wx * pj_1->wx) + (pj_1->wy * pj_1->wy)) + (pj_1->wz * pj_1->wz)) - (wu_ * wu_))));
			double hv_1 = sqrt(((pj_1->vx * pj_1->vx) + (pj_1->vy * pj_1->vy)));
			double hu_ = sqrt(((pj_1->r13 * pj_1->r13) + (pj_1->r23 * pj_1->r23)));
			pj_1->flyYaw = ((((hv_1 > 1e-6) && (hu_ > 1e-6))) ? (fabs(((pj_1->r13 * pj_1->vy) - (pj_1->r23 * pj_1->vx))) / ((hv_1 * hu_))) : 1.0);
		}
	}
	Body *proj_ = w_->projectile;
	for (int64_t i_ = 1, e18 = nb_; i_ <= e18; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		int take_ = b_->awake;
		if ((X->world_ISL && take_)) {
			take_ = ((X->world_SEL == 0) || (!(((b_->isle == (double)(X->world_ISLE)))) == !(((X->world_SEL == 1)))));
			if (!isnil(cut_)) {
				take_ = (take_ && same(b_->contactCut, cut_));
			}
			if (take_) {
				b_->inRun = (double)(stamp_);
				{
					double t20 = ({ double t19 = b_->runNow; !isnil(t19) ? t19 : (double)(((((w_->steps == 0)) ? -(1) : -(2)))); });
					int64_t t21 = stamp_;
					b_->runPrev = t20;
					b_->runNow = (double)(t21);
				}
				{
					double t23 = ({ double t22 = b_->dtNow; !isnil(t22) ? t22 : dt_; });
					double t24 = dt_;
					b_->dtPrev = t23;
					b_->dtNow = t24;
				}
			}
		}
		if (take_) {
			awakeCount_ = (awakeCount_ + 1);
			world_rememberMotion(X, b_, i_);
			b_->vz = (b_->vz - (g_ * dt_));
			if ((inAir_ && (b_ == proj_))) {
				world_airDrag(X, w_, b_, dt_);
			}
			if ((useGyro_ && !(!isnil((((inAir_ && (b_ == proj_)) ? b_->aeroK : NIL)))))) {
				double wx_ = b_->wx;
				double wy_ = b_->wy;
				double wz_ = b_->wz;
				world_gyro(X, b_, dt_);
				if ((t_->contactMomentum > 0.0)) {
					{
						double t28 = (b_->wx - wx_);
						double t29 = (b_->wy - wy_);
						double t30 = (b_->wz - wz_);
						b_->gyroX = t28;
						b_->gyroY = t29;
						b_->gyroZ = t30;
					}
				}
			}
			b_->groundImpulse = 0.0;
		}
	}
	w_->awakeCount = awakeCount_;
	{
		return (struct R_world_stageForces){ inAir_, proj_, useGyro_ };
	}
}

// core/world.lua:2605 world.stagePairs
static struct R_world_stagePairs world_stagePairs(Ctx *restrict X, WTune *t_, double dt_, int64_t stamp_, Prof *P_, Body **bodies_, double cut_, double g_, int64_t nb_) {
	X->collide_n = 0;
	int anyRim_ = 0;
	for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		{
			double t2 = b_->x;
			double t3 = b_->y;
			double t4 = b_->z;
			double t5 = b_->radius;
			X->world_BX[IDX(i_, CAP_bodies)] = t2;
			X->world_BY[IDX(i_, CAP_bodies)] = t3;
			X->world_BZ[IDX(i_, CAP_bodies)] = t4;
			X->world_BR[IDX(i_, CAP_bodies)] = t5;
		}
		if ((b_->rim > 0.0)) {
			anyRim_ = 1;
		}
		int aw_ = b_->awake;
		if (X->world_ISL) {
			int mine_ = (aw_ && (b_->inRun == (double)(stamp_)));
			X->world_EX[IDX(i_, CAP_bodies)] = (aw_ && !(mine_));
			aw_ = mine_;
		}
		X->world_AW[IDX(i_, CAP_bodies)] = aw_;
		if (aw_) {
			double vx_ = b_->vx;
			double vy_ = b_->vy;
			double vz_ = b_->vz;
			double wx_ = b_->wx;
			double wy_ = b_->wy;
			double wz_ = b_->wz;
			X->world_SPD[IDX(i_, CAP_bodies)] = (sqrt((((vx_ * vx_) + (vy_ * vy_)) + (vz_ * vz_))) + (sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_))) * b_->radius));
		} else {
			X->world_SPD[IDX(i_, CAP_bodies)] = 0.0;
		}
	}
	int64_t nxt_ = (nb_ + 1);
	for (int64_t k_ = nb_, e6 = 1; k_ >= e6; k_--) {
		if (X->world_AW[IDX(k_, CAP_bodies)]) {
			nxt_ = k_;
		}
		X->world_NXT[IDX(k_, CAP_bodies)] = nxt_;
	}
	double tmargin_ = t_->margin;
	double wakeLin2_ = (t_->wakeLin * t_->wakeLin);
	double wakeAng2_ = (t_->wakeAng * t_->wakeAng);
	int64_t nWoke_ = 0;
	for (int64_t i_1 = 1, e7 = nb_; i_1 <= e7; i_1++) {
		double sa_ = X->world_SPD[IDX(i_1, CAP_bodies)];
		double ax_ = X->world_BX[IDX(i_1, CAP_bodies)];
		double ay_ = X->world_BY[IDX(i_1, CAP_bodies)];
		double az_ = X->world_BZ[IDX(i_1, CAP_bodies)];
		double ar_ = X->world_BR[IDX(i_1, CAP_bodies)];
		int64_t j_ = (i_1 + 1);
		while ((j_ <= nb_)) {
			if (!(X->world_AW[IDX(i_1, CAP_bodies)])) {
				j_ = X->world_NXT[IDX(j_, CAP_bodies)];
			}
			if ((j_ > nb_)) {
				break;
			}
			{
				double margin_ = (tmargin_ + (((sa_ + X->world_SPD[IDX(j_, CAP_bodies)])) * dt_));
				double dx_ = (ax_ - X->world_BX[IDX(j_, CAP_bodies)]);
				double dy_ = (ay_ - X->world_BY[IDX(j_, CAP_bodies)]);
				double dz_ = (az_ - X->world_BZ[IDX(j_, CAP_bodies)]);
				double reach_ = ((ar_ + X->world_BR[IDX(j_, CAP_bodies)]) + margin_);
				if ((((((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)) < (reach_ * reach_)) && !(((X->world_ISL && ((X->world_EX[IDX(i_1, CAP_bodies)] || X->world_EX[IDX(j_, CAP_bodies)])))))) && ((!(bodies_[IDX(i_1, CAP_bodies)]->fixture) || world_nearFixture(X, bodies_[IDX(i_1, CAP_bodies)], dx_, dy_, dz_, (X->world_BR[IDX(j_, CAP_bodies)] + margin_))))) && ((!(bodies_[IDX(j_, CAP_bodies)]->fixture) || world_nearFixture(X, bodies_[IDX(j_, CAP_bodies)], dx_, dy_, dz_, (ar_ + margin_)))))) {
					Body *a_ = bodies_[IDX(i_1, CAP_bodies)];
					Body *b_1 = bodies_[IDX(j_, CAP_bodies)];
					int64_t before_ = X->collide_n;
					if ((a_->shape == 1)) {
						if ((b_1->shape == 1)) {
							collide_boxBox(X, a_, b_1, margin_);
						} else {
							collide_capsuleBox(X, b_1, a_, margin_);
							if ((X->world_AT_ON && (X->collide_n > before_))) {
								if ((X->world_SPD[IDX(j_, CAP_bodies)] > (double)((2)))) {
									world_atTouch(X, b_1, a_, before_, margin_, tmargin_, dt_);
								}
								world_atEnd(X, b_1, a_, before_, margin_, dt_);
							}
						}
					} else {
						if ((b_1->shape == 1)) {
							collide_capsuleBox(X, a_, b_1, margin_);
							if ((X->world_AT_ON && (X->collide_n > before_))) {
								if ((sa_ > (double)((2)))) {
									world_atTouch(X, a_, b_1, before_, margin_, tmargin_, dt_);
								}
								world_atEnd(X, a_, b_1, before_, margin_, dt_);
							}
						} else {
							collide_capsuleCapsule(X, a_, b_1, margin_);
						}
					}
					if ((X->collide_n > before_)) {
						Body *o_ = NULL;
						int64_t s_ = 0;
						if ((!(a_->awake) && !(a_->stat))) {
							if ((((!(a_->everAwake) || ((((b_1->vx * b_1->vx) + (b_1->vy * b_1->vy)) + (b_1->vz * b_1->vz)) > wakeLin2_)) || ((((b_1->wx * b_1->wx) + (b_1->wy * b_1->wy)) + (b_1->wz * b_1->wz)) > wakeAng2_)) || (b_1->wokeStep == (double)(stamp_)))) {
								{
									Body *t18 = a_;
									int64_t t19 = i_1;
									o_ = t18;
									s_ = t19;
								}
							}
						} else if ((!(b_1->awake) && !(b_1->stat))) {
							if ((((!(b_1->everAwake) || ((((a_->vx * a_->vx) + (a_->vy * a_->vy)) + (a_->vz * a_->vz)) > wakeLin2_)) || ((((a_->wx * a_->wx) + (a_->wy * a_->wy)) + (a_->wz * a_->wz)) > wakeAng2_)) || (a_->wokeStep == (double)(stamp_)))) {
								{
									Body *t20 = b_1;
									int64_t t21 = j_;
									o_ = t20;
									s_ = t21;
								}
							}
						}
						if ((((((o_) != NULL && (t_->contactOnPressure > 0.0)) && (a_->wokeStep != (double)(stamp_))) && (b_1->wokeStep != (double)(stamp_))) && !(world_reachesSleeper(X, ({ Body *t23 = ((o_ == a_) ? b_1 : NULL); (t23) != NULL ? t23 : a_; }), (before_ + 1), dt_)))) {
							o_ = NULL;
						}
						if ((o_) != NULL) {
							world_wakeInStep(X, o_, s_, stamp_, dt_, g_, cut_);
							for (int64_t k_1 = s_, e25 = 1; k_1 >= e25; k_1--) {
								if ((X->world_NXT[IDX(k_1, CAP_bodies)] > s_)) {
									X->world_NXT[IDX(k_1, CAP_bodies)] = s_;
								} else {
									break;
								}
							}
							nWoke_ = (nWoke_ + 1);
							X->world_WK[IDX(nWoke_, CAP_bodies)] = s_;
							X->world_WLO[IDX(nWoke_, CAP_bodies)] = (((s_ == i_1)) ? j_ : s_);
							X->world_WT[IDX(s_, CAP_bodies)] = (double)(((int64_t)((uint64_t)(i_1) * (uint64_t)(((nb_ + 1)))) + j_));
							X->world_WPOS[IDX(s_, CAP_bodies)] = nWoke_;
						}
					}
				}
			}
			j_ = (j_ + 1);
		}
	}
	if ((nWoke_ > 0)) {
		int64_t q_ = 1;
		while ((q_ <= nWoke_)) {
			int64_t s_1 = X->world_WK[IDX(q_, CAP_bodies)];
			int64_t lo_ = X->world_WLO[IDX(q_, CAP_bodies)];
			Body *o_1 = bodies_[IDX(s_1, CAP_bodies)];
			double ts_ = X->world_WT[IDX(s_1, CAP_bodies)];
			for (int64_t k_2 = 1, e26 = nb_; k_2 <= e26; k_2++) {
				if ((((k_2 != s_1) && X->world_ISL) && X->world_EX[IDX(k_2, CAP_bodies)])) {
				} else if (((k_2 != s_1) && ((X->world_AW[IDX(k_2, CAP_bodies)] || bodies_[IDX(k_2, CAP_bodies)]->stat)))) {
					Body *c_ = bodies_[IDX(k_2, CAP_bodies)];
					int64_t pt_ = (((k_2 < s_1)) ? (((int64_t)((uint64_t)(k_2) * (uint64_t)(((nb_ + 1)))) + s_1)) : (((int64_t)((uint64_t)(s_1) * (uint64_t)(((nb_ + 1)))) + k_2)));
					int skipped_ = (ts_ > (double)(pt_));
					if ((skipped_ && !(c_->stat))) {
						skipped_ = (((c_->wokeStep == (double)(stamp_)) && (X->world_WT[IDX(k_2, CAP_bodies)] > (double)(pt_))) && (X->world_WPOS[IDX(k_2, CAP_bodies)] > q_));
					}
					if (skipped_) {
						double margin_1 = (tmargin_ + (((X->world_SPD[IDX(s_1, CAP_bodies)] + X->world_SPD[IDX(k_2, CAP_bodies)])) * dt_));
						double dx_1 = (X->world_BX[IDX(s_1, CAP_bodies)] - X->world_BX[IDX(k_2, CAP_bodies)]);
						double dy_1 = (X->world_BY[IDX(s_1, CAP_bodies)] - X->world_BY[IDX(k_2, CAP_bodies)]);
						double dz_1 = (X->world_BZ[IDX(s_1, CAP_bodies)] - X->world_BZ[IDX(k_2, CAP_bodies)]);
						double reach_1 = ((X->world_BR[IDX(s_1, CAP_bodies)] + X->world_BR[IDX(k_2, CAP_bodies)]) + margin_1);
						if (((((dx_1 * dx_1) + (dy_1 * dy_1)) + (dz_1 * dz_1)) < (reach_1 * reach_1))) {
							Body *a_1 = o_1;
							Body *b_2 = c_;
							if ((k_2 < s_1)) {
								{
									Body *t27 = c_;
									Body *t28 = o_1;
									a_1 = t27;
									b_2 = t28;
								}
							}
							if ((a_1->shape == 1)) {
								if ((b_2->shape == 1)) {
									collide_boxBox(X, a_1, b_2, margin_1);
								} else {
									collide_capsuleBox(X, b_2, a_1, margin_1);
								}
							} else {
								if ((b_2->shape == 1)) {
									collide_capsuleBox(X, a_1, b_2, margin_1);
								} else {
									collide_capsuleCapsule(X, a_1, b_2, margin_1);
								}
							}
						}
					}
				} else if (((k_2 != s_1) && (k_2 < lo_))) {
					Body *c_1 = bodies_[IDX(k_2, CAP_bodies)];
					{
						double margin_2 = (tmargin_ + (X->world_SPD[IDX(s_1, CAP_bodies)] * dt_));
						double dx_2 = (X->world_BX[IDX(s_1, CAP_bodies)] - X->world_BX[IDX(k_2, CAP_bodies)]);
						double dy_2 = (X->world_BY[IDX(s_1, CAP_bodies)] - X->world_BY[IDX(k_2, CAP_bodies)]);
						double dz_2 = (X->world_BZ[IDX(s_1, CAP_bodies)] - X->world_BZ[IDX(k_2, CAP_bodies)]);
						double reach_2 = ((X->world_BR[IDX(s_1, CAP_bodies)] + X->world_BR[IDX(k_2, CAP_bodies)]) + margin_2);
						if (((((dx_2 * dx_2) + (dy_2 * dy_2)) + (dz_2 * dz_2)) < (reach_2 * reach_2))) {
							Body *a_2 = o_1;
							Body *b_3 = c_1;
							if ((k_2 < s_1)) {
								{
									Body *t33 = c_1;
									Body *t34 = o_1;
									a_2 = t33;
									b_3 = t34;
								}
							}
							int64_t before_1 = X->collide_n;
							if ((a_2->shape == 1)) {
								if ((b_3->shape == 1)) {
									collide_boxBox(X, a_2, b_3, margin_2);
								} else {
									collide_capsuleBox(X, b_3, a_2, margin_2);
								}
							} else {
								if ((b_3->shape == 1)) {
									collide_capsuleBox(X, a_2, b_3, margin_2);
								} else {
									collide_capsuleCapsule(X, a_2, b_3, margin_2);
								}
							}
							if ((X->collide_n > before_1)) {
								world_wakeInStep(X, c_1, k_2, stamp_, dt_, g_, cut_);
								nWoke_ = (nWoke_ + 1);
								X->world_WK[IDX(nWoke_, CAP_bodies)] = k_2;
								X->world_WLO[IDX(nWoke_, CAP_bodies)] = (nb_ + 1);
								X->world_WT[IDX(k_2, CAP_bodies)] = (double)((int64_t)((uint64_t)(((nb_ + 1))) * (uint64_t)(((nb_ + 1)))));
								X->world_WPOS[IDX(k_2, CAP_bodies)] = nWoke_;
							}
						}
					}
				}
			}
			q_ = (q_ + 1);
		}
	}
	{
		return (struct R_world_stagePairs){ anyRim_, tmargin_ };
	}
}

// core/world.lua:2795 world.stageGround
static int64_t world_stageGround(Ctx *restrict X, WTune *t_, double dt_, int64_t stamp_, View *PATCHES_, Body **bodies_, int64_t nb_, double stiffness_, Surf *surf_, double tmargin_) {
	int64_t nPair_ = X->collide_n;
	for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		if ((b_->awake && ((!(X->world_ISL) || (b_->inRun == (double)(stamp_)))))) {
			if ((t_->supportDrag > 0.0)) {
				X->world_ends[IDX(i_, CAP_contacts)] = dmin(1.0, (b_->r33 * b_->r33));
			}
			double nvz_ = -(b_->vz);
			if ((nvz_ < 0.0)) {
				nvz_ = 0.0;
			}
			double wx_ = b_->wx;
			double wy_ = b_->wy;
			double wz_ = b_->wz;
			double rimSpeed_ = (sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_))) * b_->radius);
			double margin_ = ((tmargin_ + (nvz_ * dt_)) + (rimSpeed_ * dt_));
			if ((!isnil(b_->sideRadius) && (stiffness_ > 0.0))) {
				double approach_ = (nvz_ + rimSpeed_);
				if (((approach_ > t_->restitutionSpeed) && (body_lowestZ(X, b_) <= (approach_ * dt_)))) {
					double yield_ = ((PATCHES_) != NULL ? (1.0 + surf_->field->digVar) : 1.0);
					margin_ = dmax(margin_, (approach_ * ((dt_ + sqrt(((b_->m * yield_) / stiffness_))))));
				}
			}
			if ((b_->shape == 1)) {
				collide_groundBox(X, b_, margin_);
			} else {
				collide_groundCapsule(X, b_, margin_, 1);
			}
		}
	}
	{
		return nPair_;
	}
}

// core/world.lua:2826 world.stagePrepare
static struct R_world_stagePrepare world_stagePrepare(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, View *PATCHES_, int PITCH_, int anyRim_, double biteFade_, double invDt_, int64_t nPair_, Surf *surf_) {
	int64_t n_ = X->collide_n;
	w_->contacts = n_;
	double slop_ = t_->slop;
	double pushRate_ = t_->pushRate;
	double maxPush_ = t_->maxPush;
	double warmF_ = t_->warm;
	double pairMu_ = t_->pairMu;
	double pairE_ = t_->pairE;
	int pressure_ = (t_->contactOnPressure > 0.0);
	int warm_ = 0;
	int64_t m_ = 0;
	for (int64_t i_ = 1, e1 = n_; i_ <= e1; i_++) {
		Body *a_ = X->collide_A[IDX(i_, CAP_contacts)];
		Body *b_ = X->collide_B[IDX(i_, CAP_contacts)];
		double nx_ = X->collide_nx[IDX(i_, CAP_contacts)];
		double ny_ = X->collide_ny[IDX(i_, CAP_contacts)];
		double nz_ = X->collide_nz[IDX(i_, CAP_contacts)];
		if (!(a_->awake)) {
			if (((b_) != NULL && b_->awake)) {
				{
					Body *t2 = b_;
					Body *t3 = a_;
					a_ = t2;
					b_ = t3;
				}
				{
					double t4 = -(nx_);
					double t5 = -(ny_);
					double t6 = -(nz_);
					nx_ = t4;
					ny_ = t5;
					nz_ = t6;
				}
			} else {
				a_ = NULL;
			}
		}
		if (((((a_) != NULL ? b_ : NULL)) != NULL && !(b_->awake))) {
			b_ = NULL;
		}
		if ((a_) != NULL) {
			m_ = (m_ + 1);
			Rec *r_ = X->world_REC[IDX(m_, CAP_contacts)];
			if (!((r_) != NULL)) {
				X->world_REC[IDX(m_, CAP_contacts)] = r_;
			}
			{
				Body *t7 = a_;
				Body *t8 = b_;
				int64_t t9 = i_;
				r_->a = t7;
				r_->b = t8;
				r_->v[IDX((4), 84)] = (double)(t9);
			}
			if (!(pressure_)) {
				a_->cStep = (double)(stamp_);
				if ((b_) != NULL) {
					b_->cStep = (double)(stamp_);
				}
			}
			double px_ = X->collide_px[IDX(i_, CAP_contacts)];
			double py_ = X->collide_py[IDX(i_, CAP_contacts)];
			double pz_ = X->collide_pz[IDX(i_, CAP_contacts)];
			if ((X->collide_A[IDX(i_, CAP_contacts)]->stat && (X->collide_A[IDX(i_, CAP_contacts)]->rim > 0.0))) {
				double gap_ = X->collide_sep[IDX(i_, CAP_contacts)];
				{
					double t10 = (px_ + (gap_ * nx_));
					double t11 = (py_ + (gap_ * ny_));
					double t12 = (pz_ + (gap_ * nz_));
					px_ = t10;
					py_ = t11;
					pz_ = t12;
				}
				{
					double t13 = px_;
					double t14 = py_;
					double t15 = pz_;
					X->collide_px[IDX(i_, CAP_contacts)] = t13;
					X->collide_py[IDX(i_, CAP_contacts)] = t14;
					X->collide_pz[IDX(i_, CAP_contacts)] = t15;
				}
			}
			double ax_ = a_->x;
			double ay_ = a_->y;
			double az_ = a_->z;
			double rax_ = (px_ - ax_);
			double ray_ = (py_ - ay_);
			double raz_ = (pz_ - az_);
			double ima_ = a_->im;
			double i11_ = a_->i11;
			double i12_ = a_->i12;
			double i13_ = a_->i13;
			double i22_ = a_->i22;
			double i23_ = a_->i23;
			double i33_ = a_->i33;
			double avx_ = a_->vx;
			double avy_ = a_->vy;
			double avz_ = a_->vz;
			double awx_ = a_->wx;
			double awy_ = a_->wy;
			double awz_ = a_->wz;
			double sep_ = X->collide_sep[IDX(i_, CAP_contacts)];
			double bias_ = NIL;
			double relax_ = NIL;
			if ((sep_ > 0.0)) {
				{
					double t16 = (-(sep_) * invDt_);
					double t17 = (-(sep_) * invDt_);
					bias_ = t16;
					relax_ = t17;
				}
			} else if ((sep_ < -(slop_))) {
				bias_ = ((pushRate_ * ((-(sep_) - slop_))) * invDt_);
				if ((bias_ > maxPush_)) {
					bias_ = maxPush_;
				}
				relax_ = 0.0;
			} else {
				{
					bias_ = 0.0;
					relax_ = 0.0;
				}
			}
			{
				double t18 = bias_;
				double t19 = relax_;
				r_->v[IDX((53), 84)] = t18;
				r_->v[IDX((54), 84)] = t19;
			}
			{
				r_->v[IDX((59), 84)] = 0.0;
				r_->v[IDX((60), 84)] = 0.0;
			}
			r_->v[IDX((61), 84)] = 0.0;
			if ((i_ > nPair_)) {
				r_->v[IDX((3), 84)] = 1.0;
				r_->solveDig = 0;
				{
					r_->v[IDX((5), 84)] = 0.0;
					r_->v[IDX((6), 84)] = 0.0;
					r_->v[IDX((7), 84)] = 1.0;
				}
				{
					r_->v[IDX((8), 84)] = 1.0;
					r_->v[IDX((9), 84)] = 0.0;
					r_->v[IDX((10), 84)] = 0.0;
					r_->v[IDX((11), 84)] = 0.0;
					r_->v[IDX((12), 84)] = 1.0;
					r_->v[IDX((13), 84)] = 0.0;
				}
				double jx_ = ray_;
				double jy_ = -(rax_);
				double wx_ = ((i11_ * jx_) + (i12_ * jy_));
				double wy_ = ((i12_ * jx_) + (i22_ * jy_));
				double wz_ = ((i13_ * jx_) + (i23_ * jy_));
				{
					double t20 = jx_;
					double t21 = jy_;
					double t22 = wx_;
					double t23 = wy_;
					double t24 = wz_;
					r_->v[IDX((14), 84)] = t20;
					r_->v[IDX((15), 84)] = t21;
					r_->v[IDX((16), 84)] = 0.0;
					r_->v[IDX((17), 84)] = t22;
					r_->v[IDX((18), 84)] = t23;
					r_->v[IDX((19), 84)] = t24;
				}
				double kn_ = (ima_ + (((jx_ * wx_) + (jy_ * wy_))));
				jy_ = raz_;
				double jz_ = -(ray_);
				{
					double t25 = ((i12_ * jy_) + (i13_ * jz_));
					double t26 = ((i22_ * jy_) + (i23_ * jz_));
					double t27 = ((i23_ * jy_) + (i33_ * jz_));
					wx_ = t25;
					wy_ = t26;
					wz_ = t27;
				}
				{
					double t28 = jy_;
					double t29 = jz_;
					double t30 = wx_;
					double t31 = wy_;
					double t32 = wz_;
					r_->v[IDX((20), 84)] = 0.0;
					r_->v[IDX((21), 84)] = t28;
					r_->v[IDX((22), 84)] = t29;
					r_->v[IDX((23), 84)] = t30;
					r_->v[IDX((24), 84)] = t31;
					r_->v[IDX((25), 84)] = t32;
				}
				double k1_ = (ima_ + (((jy_ * wy_) + (jz_ * wz_))));
				{
					double t33 = -(raz_);
					double t34 = rax_;
					jx_ = t33;
					jz_ = t34;
				}
				{
					double t35 = ((i11_ * jx_) + (i13_ * jz_));
					double t36 = ((i12_ * jx_) + (i23_ * jz_));
					double t37 = ((i13_ * jx_) + (i33_ * jz_));
					wx_ = t35;
					wy_ = t36;
					wz_ = t37;
				}
				{
					double t38 = jx_;
					double t39 = jz_;
					double t40 = wx_;
					double t41 = wy_;
					double t42 = wz_;
					r_->v[IDX((26), 84)] = t38;
					r_->v[IDX((27), 84)] = 0.0;
					r_->v[IDX((28), 84)] = t39;
					r_->v[IDX((29), 84)] = t40;
					r_->v[IDX((30), 84)] = t41;
					r_->v[IDX((31), 84)] = t42;
				}
				double k2_ = (ima_ + (((jx_ * wx_) + (jz_ * wz_))));
				double mn_ = (1.0 / kn_);
				{
					double t43 = mn_;
					double t44 = (1.0 / k1_);
					double t45 = (1.0 / k2_);
					r_->v[IDX((50), 84)] = t43;
					r_->v[IDX((51), 84)] = t44;
					r_->v[IDX((52), 84)] = t45;
				}
				double anx_ = r_->v[IDX((14), 84)];
				double any_ = r_->v[IDX((15), 84)];
				double v0_ = ((avz_ + (awx_ * anx_)) + (awy_ * any_));
				r_->v[IDX((55), 84)] = v0_;
				if (X->world_AT_ON) {
					r_->v[IDX((63), 84)] = v0_;
				}
				if (pressure_) {
					r_->v[IDX((83), 84)] = 0.0;
				} else if ((v0_ < -(t_->restitutionSpeed))) {
					a_->impact = (double)(stamp_);
				}
				int64_t k_ = X->collide_slot[IDX(i_, CAP_contacts)];
				double mu_ = surf_->mu;
				double e_ = surf_->e;
				double dig_ = NIL;
				double bite_ = NIL;
				double biteVar_ = 0.0;
				double sx_ = 0.0;
				double sy_ = 0.0;
				double ln_ = 0.0;
				double l1_ = 0.0;
				double l2_ = 0.0;
				if ((((!(pressure_) || (a_->gN[IDX(k_, CAP_slots)] > 0.0))) && ((((!(X->world_ISL) && (a_->gStamp[IDX(k_, CAP_slots)] == (double)((stamp_ - 1))))) || ((X->world_ISL && same(a_->gStamp[IDX(k_, CAP_slots)], a_->runPrev))))))) {
					dig_ = a_->gDig[IDX(k_, CAP_slots)];
					if ((a_->gN[IDX(k_, CAP_slots)] > 0.0)) {
						bite_ = (a_->gBite[IDX(k_, CAP_slots)] * biteFade_);
					}
					double wf_ = warmF_;
					if (X->world_ISL) {
						wf_ = world_warmScale(X, warmF_, dt_, a_->dtPrev, t_->warmClosing);
					}
					if (((t_->warmClosing > 0.0) && (((v0_ >= 0.0) || ((X->world_ISL && ((same(a_->impact, a_->runPrev) || same(a_->bounceStep, a_->runPrev))))))))) {
						wf_ = 0.0;
					}
					{
						double t47 = (a_->gN[IDX(k_, CAP_slots)] * wf_);
						double t48 = (a_->gT1[IDX(k_, CAP_slots)] * wf_);
						double t49 = (a_->gT2[IDX(k_, CAP_slots)] * wf_);
						ln_ = t47;
						l1_ = t48;
						l2_ = t49;
					}
				} else {
					dig_ = 0.0;
					Tex *tex_ = surf_->texture;
					double u1_ = 0.0;
					double u2_ = 0.0;
					double u3_ = 0.0;
					double u4_ = 0.0;
					double u5_ = 0.0;
					if (PITCH_) {
						if ((PATCHES_) != NULL) {
							Tex *fd_ = surf_->field;
							struct R_ground_stuff t50 = ground_stuff(X, PATCHES_, px_, py_);
							double hd_ = t50.v1;
							double th_ = t50.v2;
							{
								double t52 = (1.0 + (fd_->muVar * th_));
								double t53 = (1.0 + (fd_->eVar * hd_));
								double t54 = (1.0 - (fd_->digVar * hd_));
								a_->gMf[IDX(k_, CAP_slots)] = t52;
								a_->gEf[IDX(k_, CAP_slots)] = t53;
								a_->gYf[IDX(k_, CAP_slots)] = t54;
							}
						} else {
							{
								a_->gMf[IDX(k_, CAP_slots)] = 1.0;
								a_->gEf[IDX(k_, CAP_slots)] = 1.0;
								a_->gYf[IDX(k_, CAP_slots)] = 1.0;
							}
						}
					} else if ((tex_) != NULL) {
						int64_t cx_ = (int64_t)floor((px_ / tex_->cell));
						int64_t cy_ = (int64_t)floor((py_ / tex_->cell));
						int64_t hh_ = (((((int64_t)((uint64_t)(cx_) * (uint64_t)(0x1B873593)) + (int64_t)((uint64_t)(cy_) * (uint64_t)(0x5BD1E995))) + w_->groundSeed)) & 0xffffffff);
						hh_ = (((int64_t)((uint64_t)(((hh_ ^ ((int64_t)((uint64_t)(hh_) >> (15)))))) * (uint64_t)(0x2C1B3C6D))) & 0xffffffff);
						hh_ = (((int64_t)((uint64_t)(((hh_ ^ ((int64_t)((uint64_t)(hh_) >> (12)))))) * (uint64_t)(0x297A2D39))) & 0xffffffff);
						hh_ = (hh_ ^ ((int64_t)((uint64_t)(hh_) >> (15))));
						int64_t h2_ = (((((int64_t)((uint64_t)(hh_) * (uint64_t)(0x85EBCA6B))) & 0xffffffff)) ^ ((int64_t)((uint64_t)(hh_) >> (13))));
						{
							double t55 = (((double)(((hh_ & 1023))) / 511.5) - 1.0);
							double t56 = (((double)(((((int64_t)((uint64_t)(hh_) >> (10))) & 1023))) / 511.5) - 1.0);
							double t57 = (((double)(((((int64_t)((uint64_t)(hh_) >> (20))) & 1023))) / 511.5) - 1.0);
							u1_ = t55;
							u2_ = t56;
							u3_ = t57;
						}
						{
							double t58 = (((double)(((h2_ & 1023))) / 511.5) - 1.0);
							double t59 = (((double)(((((int64_t)((uint64_t)(h2_) >> (10))) & 1023))) / 511.5) - 1.0);
							u4_ = t58;
							u5_ = t59;
						}
						biteVar_ = u3_;
						{
							double t60 = (1.0 + (tex_->muVar * u1_));
							double t61 = (1.0 + (tex_->eVar * u2_));
							a_->gMf[IDX(k_, CAP_slots)] = t60;
							a_->gEf[IDX(k_, CAP_slots)] = t61;
						}
						if ((v0_ < -(tex_->bumpSpeed))) {
							double vt1_ = ((avx_ + (awy_ * raz_)) - (awz_ * ray_));
							double vt2_ = ((avy_ + (awz_ * rax_)) - (awx_ * raz_));
							double steep_ = (-(v0_) / sqrt((((v0_ * v0_) + (vt1_ * vt1_)) + (vt2_ * vt2_))));
							steep_ = ((tex_->bump * steep_) * steep_);
							{
								double t62 = (steep_ * u4_);
								double t63 = (steep_ * u5_);
								sx_ = t62;
								sy_ = t63;
							}
						}
					} else {
						{
							a_->gMf[IDX(k_, CAP_slots)] = 1.0;
							a_->gEf[IDX(k_, CAP_slots)] = 1.0;
						}
					}
					if (((v0_ < -(surf_->digSpeed)) && (surf_->dig > 0.0))) {
						double vt1_1 = ((avx_ + (awy_ * raz_)) - (awz_ * ray_));
						double vt2_1 = ((avy_ + (awz_ * rax_)) - (awx_ * raz_));
						double steep_1 = (-(v0_) / sqrt((((v0_ * v0_) + (vt1_1 * vt1_1)) + (vt2_1 * vt2_1))));
						double ramp_ = (((-(v0_) - surf_->digSpeed)) / surf_->digRamp);
						if ((ramp_ > 1.0)) {
							ramp_ = 1.0;
						}
						dig_ = (((surf_->dig * steep_1) * ramp_) * world_pointed(X, a_));
						if (PITCH_) {
							dig_ = (dig_ * a_->gYf[IDX(k_, CAP_slots)]);
						} else if ((tex_) != NULL) {
							dig_ = (dig_ * ((1.0 + (tex_->digVar * u3_))));
						}
						double lever_ = (surf_->digLever * dmin(1.0, dig_));
						if (pressure_) {
							r_->v[IDX((83), 84)] = lever_;
						} else if ((lever_ > a_->dig)) {
							a_->dig = lever_;
						}
					}
				}
				if (!(!isnil(bite_))) {
					bite_ = 0.0;
					if ((!isnil(surf_->bite) && (v0_ < -(surf_->digSpeed)))) {
						double vt1_2 = ((avx_ + (awy_ * raz_)) - (awz_ * ray_));
						double vt2_2 = ((avy_ + (awz_ * rax_)) - (awx_ * raz_));
						double steep_2 = (-(v0_) / sqrt((((v0_ * v0_) + (vt1_2 * vt1_2)) + (vt2_2 * vt2_2))));
						double ramp_1 = (((-(v0_) - surf_->digSpeed)) / surf_->digRamp);
						if ((ramp_1 > 1.0)) {
							ramp_1 = 1.0;
						}
						bite_ = (((surf_->bite * ramp_1) * world_pointed(X, a_)) * steep_2);
						if (PITCH_) {
							bite_ = (bite_ * a_->gYf[IDX(k_, CAP_slots)]);
						} else if ((surf_->texture) != NULL) {
							bite_ = (bite_ * ((1.0 + (surf_->texture->digVar * biteVar_))));
						}
					}
				}
				{
					double t66 = dig_;
					double t67 = bite_;
					a_->gDig[IDX(k_, CAP_slots)] = t66;
					a_->gBite[IDX(k_, CAP_slots)] = t67;
				}
				r_->v[IDX((56), 84)] = (((mu_ * ((1.0 + dig_))) * a_->gMf[IDX(k_, CAP_slots)]) + bite_);
				if (((a_->seated && ((double)(k_) >= a_->seatLo)) && ((double)(k_) <= a_->seatHi))) {
					r_->v[IDX((56), 84)] = (r_->v[IDX((56), 84)] + surf_->seatMu);
				}
				Tex *tex_1 = surf_->texture;
				if (!isnil(((((t_->supportDrag > 0.0) ? tex_1 : NULL)) != NULL ? tex_1->footMu : NIL))) {
					double vx_ = ((avx_ + (awy_ * raz_)) - (awz_ * ray_));
					double vy_ = ((avy_ + (awz_ * rax_)) - (awx_ * raz_));
					if ((((vx_ * vx_) + (vy_ * vy_)) > (tex_1->footSpeed * tex_1->footSpeed))) {
						r_->v[IDX((56), 84)] = (r_->v[IDX((56), 84)] + (tex_1->footMu * X->world_ends[IDX(a_->index, CAP_contacts)]));
					}
				}
				double ef_ = (1.0 - dig_);
				if ((ef_ < 0.0)) {
					ef_ = 0.0;
				}
				r_->v[IDX((57), 84)] = ((e_ * ef_) * a_->gEf[IDX(k_, CAP_slots)]);
				if (!isnil(surf_->dustWork)) {
					r_->v[IDX((57), 84)] = world_dustRestitution(X, r_->v[IDX((57), 84)], v0_, surf_->dustWork);
				}
				{
					double t69 = ln_;
					double t70 = l1_;
					double t71 = l2_;
					r_->v[IDX((58), 84)] = t69;
					r_->v[IDX((59), 84)] = t70;
					r_->v[IDX((60), 84)] = t71;
				}
				if ((((ln_ > 0.0) || (l1_ != 0.0)) || (l2_ != 0.0))) {
					warm_ = 1;
				} else if (((sx_ != 0.0) || (sy_ != 0.0))) {
					r_->v[IDX((3), 84)] = 4.0;
					double l_ = (1.0 / sqrt((((sx_ * sx_) + (sy_ * sy_)) + 1.0)));
					double nx_1 = (-(sx_) * l_);
					double ny_1 = (-(sy_) * l_);
					double nz_1 = l_;
					{
						double t72 = nx_1;
						double t73 = ny_1;
						double t74 = nz_1;
						r_->v[IDX((5), 84)] = t72;
						r_->v[IDX((6), 84)] = t73;
						r_->v[IDX((7), 84)] = t74;
					}
					l_ = (1.0 / sqrt(((nz_1 * nz_1) + (ny_1 * ny_1))));
					int64_t t1x_ = 0;
					double t1y_ = (nz_1 * l_);
					double t1z_ = (-(ny_1) * l_);
					double t2x_ = ((ny_1 * t1z_) - (nz_1 * t1y_));
					double t2y_ = ((nz_1 * (double)(t1x_)) - (nx_1 * t1z_));
					double t2z_ = ((nx_1 * t1y_) - (ny_1 * (double)(t1x_)));
					{
						int64_t t75 = t1x_;
						double t76 = t1y_;
						double t77 = t1z_;
						double t78 = t2x_;
						double t79 = t2y_;
						double t80 = t2z_;
						r_->v[IDX((8), 84)] = (double)(t75);
						r_->v[IDX((9), 84)] = t76;
						r_->v[IDX((10), 84)] = t77;
						r_->v[IDX((11), 84)] = t78;
						r_->v[IDX((12), 84)] = t79;
						r_->v[IDX((13), 84)] = t80;
					}
					double jx_1 = ((ray_ * nz_1) - (raz_ * ny_1));
					double jy_1 = ((raz_ * nx_1) - (rax_ * nz_1));
					double jz_1 = ((rax_ * ny_1) - (ray_ * nx_1));
					double wx_1 = (((i11_ * jx_1) + (i12_ * jy_1)) + (i13_ * jz_1));
					double wy_1 = (((i12_ * jx_1) + (i22_ * jy_1)) + (i23_ * jz_1));
					double wz_1 = (((i13_ * jx_1) + (i23_ * jy_1)) + (i33_ * jz_1));
					{
						double t81 = jx_1;
						double t82 = jy_1;
						double t83 = jz_1;
						double t84 = wx_1;
						double t85 = wy_1;
						double t86 = wz_1;
						r_->v[IDX((14), 84)] = t81;
						r_->v[IDX((15), 84)] = t82;
						r_->v[IDX((16), 84)] = t83;
						r_->v[IDX((17), 84)] = t84;
						r_->v[IDX((18), 84)] = t85;
						r_->v[IDX((19), 84)] = t86;
					}
					double kn_1 = (ima_ + ((((jx_1 * wx_1) + (jy_1 * wy_1)) + (jz_1 * wz_1))));
					{
						double t87 = ((ray_ * t1z_) - (raz_ * t1y_));
						double t88 = ((raz_ * (double)(t1x_)) - (rax_ * t1z_));
						double t89 = ((rax_ * t1y_) - (ray_ * (double)(t1x_)));
						jx_1 = t87;
						jy_1 = t88;
						jz_1 = t89;
					}
					wx_1 = (((i11_ * jx_1) + (i12_ * jy_1)) + (i13_ * jz_1));
					wy_1 = (((i12_ * jx_1) + (i22_ * jy_1)) + (i23_ * jz_1));
					wz_1 = (((i13_ * jx_1) + (i23_ * jy_1)) + (i33_ * jz_1));
					{
						double t90 = jx_1;
						double t91 = jy_1;
						double t92 = jz_1;
						double t93 = wx_1;
						double t94 = wy_1;
						double t95 = wz_1;
						r_->v[IDX((20), 84)] = t90;
						r_->v[IDX((21), 84)] = t91;
						r_->v[IDX((22), 84)] = t92;
						r_->v[IDX((23), 84)] = t93;
						r_->v[IDX((24), 84)] = t94;
						r_->v[IDX((25), 84)] = t95;
					}
					double k1_1 = (ima_ + ((((jx_1 * wx_1) + (jy_1 * wy_1)) + (jz_1 * wz_1))));
					{
						double t96 = ((ray_ * t2z_) - (raz_ * t2y_));
						double t97 = ((raz_ * t2x_) - (rax_ * t2z_));
						double t98 = ((rax_ * t2y_) - (ray_ * t2x_));
						jx_1 = t96;
						jy_1 = t97;
						jz_1 = t98;
					}
					wx_1 = (((i11_ * jx_1) + (i12_ * jy_1)) + (i13_ * jz_1));
					wy_1 = (((i12_ * jx_1) + (i22_ * jy_1)) + (i23_ * jz_1));
					wz_1 = (((i13_ * jx_1) + (i23_ * jy_1)) + (i33_ * jz_1));
					{
						double t99 = jx_1;
						double t100 = jy_1;
						double t101 = jz_1;
						double t102 = wx_1;
						double t103 = wy_1;
						double t104 = wz_1;
						r_->v[IDX((26), 84)] = t99;
						r_->v[IDX((27), 84)] = t100;
						r_->v[IDX((28), 84)] = t101;
						r_->v[IDX((29), 84)] = t102;
						r_->v[IDX((30), 84)] = t103;
						r_->v[IDX((31), 84)] = t104;
					}
					double k2_1 = (ima_ + ((((jx_1 * wx_1) + (jy_1 * wy_1)) + (jz_1 * wz_1))));
					{
						double t105 = (1.0 / kn_1);
						double t106 = (1.0 / k1_1);
						double t107 = (1.0 / k2_1);
						r_->v[IDX((50), 84)] = t105;
						r_->v[IDX((51), 84)] = t106;
						r_->v[IDX((52), 84)] = t107;
					}
					r_->v[IDX((55), 84)] = ((((((avx_ * nx_1) + (avy_ * ny_1)) + (avz_ * nz_1)) + (awx_ * r_->v[IDX((14), 84)])) + (awy_ * r_->v[IDX((15), 84)])) + (awz_ * r_->v[IDX((16), 84)]));
				}
			} else {
				{
					double t108 = nx_;
					double t109 = ny_;
					double t110 = nz_;
					r_->v[IDX((5), 84)] = t108;
					r_->v[IDX((6), 84)] = t109;
					r_->v[IDX((7), 84)] = t110;
				}
				double t1x_1 = NIL;
				double t1y_1 = NIL;
				double t1z_1 = NIL;
				if (((nx_ < 0.57) && (nx_ > -(0.57)))) {
					{
						double t111 = nz_;
						double t112 = -(ny_);
						t1x_1 = 0.0;
						t1y_1 = t111;
						t1z_1 = t112;
					}
				} else {
					{
						double t113 = nz_;
						double t114 = -(nx_);
						t1x_1 = t113;
						t1y_1 = 0.0;
						t1z_1 = t114;
					}
				}
				double l_1 = (1.0 / sqrt((((t1x_1 * t1x_1) + (t1y_1 * t1y_1)) + (t1z_1 * t1z_1))));
				{
					double t115 = (t1x_1 * l_1);
					double t116 = (t1y_1 * l_1);
					double t117 = (t1z_1 * l_1);
					t1x_1 = t115;
					t1y_1 = t116;
					t1z_1 = t117;
				}
				double t2x_1 = ((ny_ * t1z_1) - (nz_ * t1y_1));
				double t2y_1 = ((nz_ * t1x_1) - (nx_ * t1z_1));
				double t2z_1 = ((nx_ * t1y_1) - (ny_ * t1x_1));
				{
					double t118 = t1x_1;
					double t119 = t1y_1;
					double t120 = t1z_1;
					double t121 = t2x_1;
					double t122 = t2y_1;
					double t123 = t2z_1;
					r_->v[IDX((8), 84)] = t118;
					r_->v[IDX((9), 84)] = t119;
					r_->v[IDX((10), 84)] = t120;
					r_->v[IDX((11), 84)] = t121;
					r_->v[IDX((12), 84)] = t122;
					r_->v[IDX((13), 84)] = t123;
				}
				double jx_2 = ((ray_ * nz_) - (raz_ * ny_));
				double jy_2 = ((raz_ * nx_) - (rax_ * nz_));
				double jz_2 = ((rax_ * ny_) - (ray_ * nx_));
				double wx_2 = (((i11_ * jx_2) + (i12_ * jy_2)) + (i13_ * jz_2));
				double wy_2 = (((i12_ * jx_2) + (i22_ * jy_2)) + (i23_ * jz_2));
				double wz_2 = (((i13_ * jx_2) + (i23_ * jy_2)) + (i33_ * jz_2));
				{
					double t124 = jx_2;
					double t125 = jy_2;
					double t126 = jz_2;
					double t127 = wx_2;
					double t128 = wy_2;
					double t129 = wz_2;
					r_->v[IDX((14), 84)] = t124;
					r_->v[IDX((15), 84)] = t125;
					r_->v[IDX((16), 84)] = t126;
					r_->v[IDX((17), 84)] = t127;
					r_->v[IDX((18), 84)] = t128;
					r_->v[IDX((19), 84)] = t129;
				}
				double kn_2 = (ima_ + ((((jx_2 * wx_2) + (jy_2 * wy_2)) + (jz_2 * wz_2))));
				{
					double t130 = ((ray_ * t1z_1) - (raz_ * t1y_1));
					double t131 = ((raz_ * t1x_1) - (rax_ * t1z_1));
					double t132 = ((rax_ * t1y_1) - (ray_ * t1x_1));
					jx_2 = t130;
					jy_2 = t131;
					jz_2 = t132;
				}
				wx_2 = (((i11_ * jx_2) + (i12_ * jy_2)) + (i13_ * jz_2));
				wy_2 = (((i12_ * jx_2) + (i22_ * jy_2)) + (i23_ * jz_2));
				wz_2 = (((i13_ * jx_2) + (i23_ * jy_2)) + (i33_ * jz_2));
				{
					double t133 = jx_2;
					double t134 = jy_2;
					double t135 = jz_2;
					double t136 = wx_2;
					double t137 = wy_2;
					double t138 = wz_2;
					r_->v[IDX((20), 84)] = t133;
					r_->v[IDX((21), 84)] = t134;
					r_->v[IDX((22), 84)] = t135;
					r_->v[IDX((23), 84)] = t136;
					r_->v[IDX((24), 84)] = t137;
					r_->v[IDX((25), 84)] = t138;
				}
				double k1_2 = (ima_ + ((((jx_2 * wx_2) + (jy_2 * wy_2)) + (jz_2 * wz_2))));
				{
					double t139 = ((ray_ * t2z_1) - (raz_ * t2y_1));
					double t140 = ((raz_ * t2x_1) - (rax_ * t2z_1));
					double t141 = ((rax_ * t2y_1) - (ray_ * t2x_1));
					jx_2 = t139;
					jy_2 = t140;
					jz_2 = t141;
				}
				wx_2 = (((i11_ * jx_2) + (i12_ * jy_2)) + (i13_ * jz_2));
				wy_2 = (((i12_ * jx_2) + (i22_ * jy_2)) + (i23_ * jz_2));
				wz_2 = (((i13_ * jx_2) + (i23_ * jy_2)) + (i33_ * jz_2));
				{
					double t142 = jx_2;
					double t143 = jy_2;
					double t144 = jz_2;
					double t145 = wx_2;
					double t146 = wy_2;
					double t147 = wz_2;
					r_->v[IDX((26), 84)] = t142;
					r_->v[IDX((27), 84)] = t143;
					r_->v[IDX((28), 84)] = t144;
					r_->v[IDX((29), 84)] = t145;
					r_->v[IDX((30), 84)] = t146;
					r_->v[IDX((31), 84)] = t147;
				}
				double k2_2 = (ima_ + ((((jx_2 * wx_2) + (jy_2 * wy_2)) + (jz_2 * wz_2))));
				double v0_1 = ((((((avx_ * nx_) + (avy_ * ny_)) + (avz_ * nz_)) + (awx_ * r_->v[IDX((14), 84)])) + (awy_ * r_->v[IDX((15), 84)])) + (awz_ * r_->v[IDX((16), 84)]));
				if ((b_) != NULL) {
					r_->v[IDX((3), 84)] = 2.0;
					double imb_ = b_->im;
					double j11_ = b_->i11;
					double j12_ = b_->i12;
					double j13_ = b_->i13;
					double j22_ = b_->i22;
					double j23_ = b_->i23;
					double j33_ = b_->i33;
					double rbx_ = ((px_ - (nx_ * sep_)) - b_->x);
					double rby_ = ((py_ - (ny_ * sep_)) - b_->y);
					double rbz_ = ((pz_ - (nz_ * sep_)) - b_->z);
					{
						double t148 = (kn_2 + imb_);
						double t149 = (k1_2 + imb_);
						double t150 = (k2_2 + imb_);
						kn_2 = t148;
						k1_2 = t149;
						k2_2 = t150;
					}
					{
						double t151 = ((rby_ * nz_) - (rbz_ * ny_));
						double t152 = ((rbz_ * nx_) - (rbx_ * nz_));
						double t153 = ((rbx_ * ny_) - (rby_ * nx_));
						jx_2 = t151;
						jy_2 = t152;
						jz_2 = t153;
					}
					wx_2 = (((j11_ * jx_2) + (j12_ * jy_2)) + (j13_ * jz_2));
					wy_2 = (((j12_ * jx_2) + (j22_ * jy_2)) + (j23_ * jz_2));
					wz_2 = (((j13_ * jx_2) + (j23_ * jy_2)) + (j33_ * jz_2));
					{
						double t154 = jx_2;
						double t155 = jy_2;
						double t156 = jz_2;
						double t157 = wx_2;
						double t158 = wy_2;
						double t159 = wz_2;
						r_->v[IDX((32), 84)] = t154;
						r_->v[IDX((33), 84)] = t155;
						r_->v[IDX((34), 84)] = t156;
						r_->v[IDX((35), 84)] = t157;
						r_->v[IDX((36), 84)] = t158;
						r_->v[IDX((37), 84)] = t159;
					}
					kn_2 = (kn_2 + ((((jx_2 * wx_2) + (jy_2 * wy_2)) + (jz_2 * wz_2))));
					{
						double t160 = ((rby_ * t1z_1) - (rbz_ * t1y_1));
						double t161 = ((rbz_ * t1x_1) - (rbx_ * t1z_1));
						double t162 = ((rbx_ * t1y_1) - (rby_ * t1x_1));
						jx_2 = t160;
						jy_2 = t161;
						jz_2 = t162;
					}
					wx_2 = (((j11_ * jx_2) + (j12_ * jy_2)) + (j13_ * jz_2));
					wy_2 = (((j12_ * jx_2) + (j22_ * jy_2)) + (j23_ * jz_2));
					wz_2 = (((j13_ * jx_2) + (j23_ * jy_2)) + (j33_ * jz_2));
					{
						double t163 = jx_2;
						double t164 = jy_2;
						double t165 = jz_2;
						double t166 = wx_2;
						double t167 = wy_2;
						double t168 = wz_2;
						r_->v[IDX((38), 84)] = t163;
						r_->v[IDX((39), 84)] = t164;
						r_->v[IDX((40), 84)] = t165;
						r_->v[IDX((41), 84)] = t166;
						r_->v[IDX((42), 84)] = t167;
						r_->v[IDX((43), 84)] = t168;
					}
					k1_2 = (k1_2 + ((((jx_2 * wx_2) + (jy_2 * wy_2)) + (jz_2 * wz_2))));
					{
						double t169 = ((rby_ * t2z_1) - (rbz_ * t2y_1));
						double t170 = ((rbz_ * t2x_1) - (rbx_ * t2z_1));
						double t171 = ((rbx_ * t2y_1) - (rby_ * t2x_1));
						jx_2 = t169;
						jy_2 = t170;
						jz_2 = t171;
					}
					wx_2 = (((j11_ * jx_2) + (j12_ * jy_2)) + (j13_ * jz_2));
					wy_2 = (((j12_ * jx_2) + (j22_ * jy_2)) + (j23_ * jz_2));
					wz_2 = (((j13_ * jx_2) + (j23_ * jy_2)) + (j33_ * jz_2));
					{
						double t172 = jx_2;
						double t173 = jy_2;
						double t174 = jz_2;
						double t175 = wx_2;
						double t176 = wy_2;
						double t177 = wz_2;
						r_->v[IDX((44), 84)] = t172;
						r_->v[IDX((45), 84)] = t173;
						r_->v[IDX((46), 84)] = t174;
						r_->v[IDX((47), 84)] = t175;
						r_->v[IDX((48), 84)] = t176;
						r_->v[IDX((49), 84)] = t177;
					}
					k2_2 = (k2_2 + ((((jx_2 * wx_2) + (jy_2 * wy_2)) + (jz_2 * wz_2))));
					v0_1 = ((v0_1 - ((((b_->vx * nx_) + (b_->vy * ny_)) + (b_->vz * nz_)))) - ((((b_->wx * r_->v[IDX((32), 84)]) + (b_->wy * r_->v[IDX((33), 84)])) + (b_->wz * r_->v[IDX((34), 84)]))));
				} else {
					r_->v[IDX((3), 84)] = 3.0;
				}
				{
					double t178 = (1.0 / kn_2);
					double t179 = (1.0 / k1_2);
					double t180 = (1.0 / k2_2);
					r_->v[IDX((50), 84)] = t178;
					r_->v[IDX((51), 84)] = t179;
					r_->v[IDX((52), 84)] = t180;
				}
				r_->v[IDX((55), 84)] = v0_1;
				{
					double t181 = pairMu_;
					double t182 = pairE_;
					r_->v[IDX((56), 84)] = t181;
					r_->v[IDX((57), 84)] = t182;
				}
				r_->v[IDX((58), 84)] = 0.0;
				if (((X->world_ISL && X->world_WARMP) && ((&a_->pw)->n > 0))) {
					Pw *pw_ = (&a_->pw);
					double prev_ = a_->runPrev;
					int64_t f_ = X->collide_feat[IDX(i_, CAP_contacts)];
					Body *other_ = ({ Body *t183 = (((X->collide_A[IDX(i_, CAP_contacts)] == a_)) ? X->collide_B[IDX(i_, CAP_contacts)] : NULL); (t183) != NULL ? t183 : X->collide_A[IDX(i_, CAP_contacts)]; });
					int64_t s_ = X->collide_slot[IDX(i_, CAP_contacts)];
					if (((s_ != 11) && (s_ != 12))) {
						double *PS_ = pw_->S;
						double *PF_ = pw_->F;
						Body **PB_ = pw_->B;
						for (int64_t q_ = 1, e184 = pw_->n; q_ <= e184; q_++) {
							if (((same(PS_[IDX(q_, CAP_warm)], prev_) && (PF_[IDX(q_, CAP_warm)] == (double)(f_))) && (PB_[IDX(q_, CAP_warm)] == other_))) {
								double sc_ = world_warmScale(X, warmF_, dt_, a_->dtPrev, t_->warmClosing);
								if (((t_->warmClosing > 0.0) && (v0_1 >= 0.0))) {
									sc_ = 0.0;
								}
								double ln_1 = (pw_->N[IDX(q_, CAP_warm)] * sc_);
								double fx_ = (pw_->X[IDX(q_, CAP_warm)] * sc_);
								double fy_ = (pw_->Y[IDX(q_, CAP_warm)] * sc_);
								double fz_ = (pw_->Z[IDX(q_, CAP_warm)] * sc_);
								r_->v[IDX((58), 84)] = ln_1;
								r_->v[IDX((59), 84)] = (((fx_ * t1x_1) + (fy_ * t1y_1)) + (fz_ * t1z_1));
								r_->v[IDX((60), 84)] = (((fx_ * t2x_1) + (fy_ * t2y_1)) + (fz_ * t2z_1));
								warm_ = 1;
								break;
							}
						}
					}
				}
			}
		}
	}
	X->world_nRec = m_;
	X->world_MANIFOLDS = 0;
	if (((anyRim_ || (t_->supportPatch > 0.0)) || (t_->blockPatch > 0.0))) {
		X->world_nGH = 0;
		for (int64_t i_1 = 1, e186 = m_; i_1 <= e186; i_1++) {
			Rec *r_1 = X->world_REC[IDX(i_1, CAP_contacts)];
			r_1->v[IDX((64), 84)] = 0.0;
			Body *a_1 = r_1->a;
			double idx_ = r_1->v[IDX((4), 84)];
			int64_t s_1 = X->collide_slot[IDX((int64_t)(idx_), CAP_contacts)];
			int64_t e_1 = 0;
			double kind_ = r_1->v[IDX((3), 84)];
			if (((kind_ == 1.0) || (kind_ == 4.0))) {
				if (!isnil((((kind_ == 1.0) && (t_->supportPatch > 0.0)) ? a_1->sideRadius : NIL))) {
					e_1 = 3;
				} else if ((a_1->rim > 0.0)) {
					e_1 = ((((s_1 == 1) || (((s_1 >= 3) && (s_1 <= (a_1->rimN + 1)))))) ? 1 : 2);
				}
			} else if (!isnil((!isnil((((t_->blockPatch > 0.0) && (kind_ == 2.0)) ? a_1->sideRadius : NIL)) ? r_1->b->sideRadius : NIL))) {
				e_1 = 4;
			} else if (((s_1 == 11) || (s_1 == 12))) {
				e_1 = s_1;
			}
			if ((e_1 > 0)) {
				Body *b_1 = r_1->b;
				double nx_2 = r_1->v[IDX((5), 84)];
				double ny_2 = r_1->v[IDX((6), 84)];
				double nz_2 = r_1->v[IDX((7), 84)];
				Rec *head_ = NULL;
				for (int64_t g_ = 1, e187 = X->world_nGH; g_ <= e187; g_++) {
					Rec *h_ = X->world_REC[IDX(X->world_GH[IDX(g_, CAP_contacts)], CAP_contacts)];
					double j_ = h_->v[IDX((4), 84)];
					if ((((((((X->world_GE[IDX(g_, CAP_contacts)] == e_1) && (h_->a == a_1)) && (h_->b == b_1)) && (h_->v[IDX((64), 84)] < (double)((8)))) && ((((&X->body_tune)->rounded <= 0.0) || (((X->collide_A[IDX((int64_t)(j_), CAP_contacts)] == X->collide_A[IDX((int64_t)(idx_), CAP_contacts)]) && (X->collide_B[IDX((int64_t)(j_), CAP_contacts)] == X->collide_B[IDX((int64_t)(idx_), CAP_contacts)])))))) && same(h_->v[IDX((3), 84)], r_1->v[IDX((3), 84)])) && ((((h_->v[IDX((5), 84)] * nx_2) + (h_->v[IDX((6), 84)] * ny_2)) + (h_->v[IDX((7), 84)] * nz_2)) > 0.9999))) {
						head_ = h_;
						break;
					}
				}
				{
					double t188 = X->collide_px[IDX((int64_t)(idx_), CAP_contacts)];
					double t189 = X->collide_py[IDX((int64_t)(idx_), CAP_contacts)];
					double t190 = X->collide_pz[IDX((int64_t)(idx_), CAP_contacts)];
					double t191 = X->collide_sep[IDX((int64_t)(idx_), CAP_contacts)];
					r_1->v[IDX((74), 84)] = t188;
					r_1->v[IDX((75), 84)] = t189;
					r_1->v[IDX((76), 84)] = t190;
					r_1->v[IDX((79), 84)] = t191;
				}
				if ((head_) != NULL) {
					double k_1 = head_->v[IDX((64), 84)];
					head_->v[IDX((int64_t)(((double)((65)) + k_1)), 84)] = (double)(i_1);
					head_->v[IDX((64), 84)] = (k_1 + 1.0);
					{
						int64_t t192 = -(1);
						double t193 = head_->v[IDX((65), 84)];
						r_1->v[IDX((64), 84)] = (double)(t192);
						r_1->v[IDX((73), 84)] = t193;
					}
					X->world_MANIFOLDS = 1;
				} else {
					X->world_nGH = (X->world_nGH + 1);
					{
						int64_t t194 = i_1;
						int64_t t195 = e_1;
						X->world_GH[IDX(X->world_nGH, CAP_contacts)] = t194;
						X->world_GE[IDX(X->world_nGH, CAP_contacts)] = t195;
					}
					{
						int64_t t196 = i_1;
						int64_t t197 = -(1);
						r_1->v[IDX((64), 84)] = 1.0;
						r_1->v[IDX((65), 84)] = (double)(t196);
						r_1->v[IDX((77), 84)] = 0.0;
						r_1->v[IDX((78), 84)] = (double)(t197);
					}
				}
			}
		}
		for (int64_t g_1 = 1, e198 = X->world_nGH; g_1 <= e198; g_1++) {
			Rec *h_1 = X->world_REC[IDX(X->world_GH[IDX(g_1, CAP_contacts)], CAP_contacts)];
			if ((((X->world_GE[IDX(g_1, CAP_contacts)] == 3) && (t_->coupledDig > 0.0)) && pressure_)) {
				Body *a_2 = h_1->a;
				for (int64_t q_1 = 0, e199 = (int64_t)floor((h_1->v[IDX((64), 84)] - 1.0)); q_1 <= e199; q_1++) {
					if (((a_2->dig > 0.0) || (X->world_REC[IDX((int64_t)(h_1->v[IDX(((65) + q_1), 84)]), CAP_contacts)]->v[IDX((83), 84)] > 0.0))) {
						{
							int64_t t200 = stamp_;
							h_1->solveDig = 1;
							a_2->digStep = (double)(t200);
						}
						{
							h_1->dwx = 0.0;
							h_1->dwy = 0.0;
							h_1->dwz = 0.0;
						}
						{
							double t201 = a_2->r13;
							double t202 = a_2->r23;
							double t203 = a_2->r33;
							h_1->axisX = t201;
							h_1->axisY = t202;
							h_1->axisZ = t203;
						}
						break;
					}
				}
			}
			if ((h_1->v[IDX((64), 84)] == 1.0)) {
				h_1->v[IDX((64), 84)] = 0.0;
			} else {
				world_preparePatch(X, h_1);
				if ((((t_->contactFrame > 0.0) && (X->world_GE[IDX(g_1, CAP_contacts)] != 3)) && (X->world_GE[IDX(g_1, CAP_contacts)] != 4))) {
					world_manifoldFrame(X, h_1->a);
					if ((h_1->v[IDX((3), 84)] == 2.0)) {
						world_manifoldFrame(X, h_1->b);
					}
				}
			}
		}
	}
	if (warm_) {
		for (int64_t i_2 = 1, e207 = m_; i_2 <= e207; i_2++) {
			Rec *r_2 = X->world_REC[IDX(i_2, CAP_contacts)];
			double kind_1 = r_2->v[IDX((3), 84)];
			if (((X->world_ISL && (((kind_1 == 2.0) || (kind_1 == 3.0)))) && (r_2->v[IDX((4), 84)] <= (double)(nPair_)))) {
				double ln_2 = r_2->v[IDX((58), 84)];
				double l1_1 = r_2->v[IDX((59), 84)];
				double l2_1 = r_2->v[IDX((60), 84)];
				if ((((ln_2 > 0.0) || (l1_1 != 0.0)) || (l2_1 != 0.0))) {
					Body *a_3 = r_2->a;
					double px_1 = (((ln_2 * r_2->v[IDX((5), 84)]) + (l1_1 * r_2->v[IDX((8), 84)])) + (l2_1 * r_2->v[IDX((11), 84)]));
					double py_1 = (((ln_2 * r_2->v[IDX((6), 84)]) + (l1_1 * r_2->v[IDX((9), 84)])) + (l2_1 * r_2->v[IDX((12), 84)]));
					double pz_1 = (((ln_2 * r_2->v[IDX((7), 84)]) + (l1_1 * r_2->v[IDX((10), 84)])) + (l2_1 * r_2->v[IDX((13), 84)]));
					double ima_1 = a_3->im;
					{
						double t208 = (a_3->vx + (ima_1 * px_1));
						double t209 = (a_3->vy + (ima_1 * py_1));
						double t210 = (a_3->vz + (ima_1 * pz_1));
						a_3->vx = t208;
						a_3->vy = t209;
						a_3->vz = t210;
					}
					a_3->wx = (((a_3->wx + (ln_2 * r_2->v[IDX((17), 84)])) + (l1_1 * r_2->v[IDX((23), 84)])) + (l2_1 * r_2->v[IDX((29), 84)]));
					a_3->wy = (((a_3->wy + (ln_2 * r_2->v[IDX((18), 84)])) + (l1_1 * r_2->v[IDX((24), 84)])) + (l2_1 * r_2->v[IDX((30), 84)]));
					a_3->wz = (((a_3->wz + (ln_2 * r_2->v[IDX((19), 84)])) + (l1_1 * r_2->v[IDX((25), 84)])) + (l2_1 * r_2->v[IDX((31), 84)]));
					if ((kind_1 == 2.0)) {
						Body *b_2 = r_2->b;
						double imb_1 = b_2->im;
						{
							double t211 = (b_2->vx - (imb_1 * px_1));
							double t212 = (b_2->vy - (imb_1 * py_1));
							double t213 = (b_2->vz - (imb_1 * pz_1));
							b_2->vx = t211;
							b_2->vy = t212;
							b_2->vz = t213;
						}
						b_2->wx = (((b_2->wx - (ln_2 * r_2->v[IDX((35), 84)])) - (l1_1 * r_2->v[IDX((41), 84)])) - (l2_1 * r_2->v[IDX((47), 84)]));
						b_2->wy = (((b_2->wy - (ln_2 * r_2->v[IDX((36), 84)])) - (l1_1 * r_2->v[IDX((42), 84)])) - (l2_1 * r_2->v[IDX((48), 84)]));
						b_2->wz = (((b_2->wz - (ln_2 * r_2->v[IDX((37), 84)])) - (l1_1 * r_2->v[IDX((43), 84)])) - (l2_1 * r_2->v[IDX((49), 84)]));
					}
				}
			} else if ((kind_1 == 4.0)) {
				double ln_3 = r_2->v[IDX((58), 84)];
				double l1_2 = r_2->v[IDX((59), 84)];
				double l2_2 = r_2->v[IDX((60), 84)];
				if ((((ln_3 > 0.0) || (l1_2 != 0.0)) || (l2_2 != 0.0))) {
					Body *a_4 = r_2->a;
					double px_2 = (((ln_3 * r_2->v[IDX((5), 84)]) + (l1_2 * r_2->v[IDX((8), 84)])) + (l2_2 * r_2->v[IDX((11), 84)]));
					double py_2 = (((ln_3 * r_2->v[IDX((6), 84)]) + (l1_2 * r_2->v[IDX((9), 84)])) + (l2_2 * r_2->v[IDX((12), 84)]));
					double pz_2 = (((ln_3 * r_2->v[IDX((7), 84)]) + (l1_2 * r_2->v[IDX((10), 84)])) + (l2_2 * r_2->v[IDX((13), 84)]));
					double ima_2 = a_4->im;
					{
						double t214 = (a_4->vx + (ima_2 * px_2));
						double t215 = (a_4->vy + (ima_2 * py_2));
						double t216 = (a_4->vz + (ima_2 * pz_2));
						a_4->vx = t214;
						a_4->vy = t215;
						a_4->vz = t216;
					}
					a_4->wx = (((a_4->wx + (ln_3 * r_2->v[IDX((17), 84)])) + (l1_2 * r_2->v[IDX((23), 84)])) + (l2_2 * r_2->v[IDX((29), 84)]));
					a_4->wy = (((a_4->wy + (ln_3 * r_2->v[IDX((18), 84)])) + (l1_2 * r_2->v[IDX((24), 84)])) + (l2_2 * r_2->v[IDX((30), 84)]));
					a_4->wz = (((a_4->wz + (ln_3 * r_2->v[IDX((19), 84)])) + (l1_2 * r_2->v[IDX((25), 84)])) + (l2_2 * r_2->v[IDX((31), 84)]));
				}
			} else if ((kind_1 == 1.0)) {
				double ln_4 = r_2->v[IDX((58), 84)];
				double l1_3 = r_2->v[IDX((59), 84)];
				double l2_3 = r_2->v[IDX((60), 84)];
				if ((((ln_4 > 0.0) || (l1_3 != 0.0)) || (l2_3 != 0.0))) {
					Body *a_5 = r_2->a;
					double ima_3 = a_5->im;
					{
						double t217 = (a_5->vx + (ima_3 * l1_3));
						double t218 = (a_5->vy + (ima_3 * l2_3));
						double t219 = (a_5->vz + (ima_3 * ln_4));
						a_5->vx = t217;
						a_5->vy = t218;
						a_5->vz = t219;
					}
					a_5->wx = (((a_5->wx + (ln_4 * r_2->v[IDX((17), 84)])) + (l1_3 * r_2->v[IDX((23), 84)])) + (l2_3 * r_2->v[IDX((29), 84)]));
					a_5->wy = (((a_5->wy + (ln_4 * r_2->v[IDX((18), 84)])) + (l1_3 * r_2->v[IDX((24), 84)])) + (l2_3 * r_2->v[IDX((30), 84)]));
					a_5->wz = (((a_5->wz + (ln_4 * r_2->v[IDX((19), 84)])) + (l1_3 * r_2->v[IDX((25), 84)])) + (l2_3 * r_2->v[IDX((31), 84)]));
				}
			}
		}
	}
	{
		return (struct R_world_stagePrepare){ m_, pressure_, slop_ };
	}
}

// core/world.lua:3332 world.stageSolve
static int64_t world_stageSolve(Ctx *restrict X, WTune *t_, int64_t stamp_, int64_t m_, int pressure_) {
	int64_t groupCount_ = (((t_->contactIterations > 0.0) && (m_ > 0)) ? world_contactGroups_prepare(X, m_) : NILI);
	if (((groupCount_) != NILI && (t_->iterations > 0.0))) {
		world_contactGroups_solve(X, (53), groupCount_, (int64_t)(t_->iterations), t_);
	} else {
		for (int64_t __ = 1, e3 = (int64_t)floor(t_->iterations); __ <= e3; __++) {
			world_solve(X, (53), X->world_REC, m_);
		}
	}
	if (pressure_) {
		for (int64_t i_ = 1, e5 = m_; i_ <= e5; i_++) {
			Rec *r_ = X->world_REC[IDX(i_, CAP_contacts)];
			if ((r_->v[IDX((58), 84)] > 0.0)) {
				r_->a->cStep = (double)(stamp_);
				if ((r_->b) != NULL) {
					r_->b->cStep = (double)(stamp_);
				}
			}
		}
	}
	{
		return groupCount_;
	}
}

// core/world.lua:3362 world.stageIntegrate
static void world_stageIntegrate(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, Body **bodies_, int inAir_, int64_t nb_, Body *proj_, int useGyro_) {
	double h_ = (0.5 * dt_);
	for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		if ((b_->awake && ((!(X->world_ISL) || (b_->inRun == (double)(stamp_)))))) {
			if ((b_->cStep == (double)(stamp_))) {
				if ((t_->contactMomentum > 0.0)) {
					{
						double t2 = b_->r13;
						double t3 = b_->r23;
						double t4 = b_->r33;
						b_->oldAx = t2;
						b_->oldAy = t3;
						b_->oldAz = t4;
					}
				}
				{
					double t5 = (b_->x + (b_->vx * dt_));
					double t6 = (b_->y + (b_->vy * dt_));
					double t7 = (b_->z + (b_->vz * dt_));
					b_->x = t5;
					b_->y = t6;
					b_->z = t7;
				}
			} else {
				world_moveFree(X, b_, X->world_OVX[IDX(i_, CAP_bodies)], X->world_OVY[IDX(i_, CAP_bodies)], X->world_OVZ[IDX(i_, CAP_bodies)], h_);
			}
			double drillTurn_ = ((inAir_ && (b_ == proj_)) ? b_->aeroK : NIL);
			if ((((((b_->cStep != (double)(stamp_)) && (t_->freeTurn > 0.0)) && useGyro_) && same(b_->Ix, b_->Iy)) && ((!(!isnil(drillTurn_)) || (b_->aeroK == 0.0))))) {
				body_freeTurn(X, b_, X->world_OWX[IDX(i_, CAP_bodies)], X->world_OWY[IDX(i_, CAP_bodies)], X->world_OWZ[IDX(i_, CAP_bodies)], dt_);
			} else if ((!isnil(drillTurn_) && (b_->cStep != (double)(stamp_)))) {
				world_flightTurn(X, w_, b_, dt_, t_->flightTurns, useGyro_);
			} else {
				double qw_ = b_->qw;
				double qx_ = b_->qx;
				double qy_ = b_->qy;
				double qz_ = b_->qz;
				double wx_ = b_->wx;
				double wy_ = b_->wy;
				double wz_ = b_->wz;
				double dw_ = -(((((wx_ * qx_) + (wy_ * qy_)) + (wz_ * qz_))));
				double dx_ = (((wx_ * qw_) + (wy_ * qz_)) - (wz_ * qy_));
				double dy_ = (((wy_ * qw_) + (wz_ * qx_)) - (wx_ * qz_));
				double dz_ = (((wz_ * qw_) + (wx_ * qy_)) - (wy_ * qx_));
				{
					double t11 = (qw_ + (h_ * dw_));
					double t12 = (qx_ + (h_ * dx_));
					double t13 = (qy_ + (h_ * dy_));
					double t14 = (qz_ + (h_ * dz_));
					qw_ = t11;
					qx_ = t12;
					qy_ = t13;
					qz_ = t14;
				}
				double qn_ = sqrt(((((qw_ * qw_) + (qx_ * qx_)) + (qy_ * qy_)) + (qz_ * qz_)));
				if ((qn_ < 1e-12)) {
					{
						qw_ = 1.0;
						qx_ = 0.0;
						qy_ = 0.0;
						qz_ = 0.0;
					}
				} else {
					qn_ = (1.0 / qn_);
					{
						double t15 = (qw_ * qn_);
						double t16 = (qx_ * qn_);
						double t17 = (qy_ * qn_);
						double t18 = (qz_ * qn_);
						qw_ = t15;
						qx_ = t16;
						qy_ = t17;
						qz_ = t18;
					}
				}
				{
					double t19 = qw_;
					double t20 = qx_;
					double t21 = qy_;
					double t22 = qz_;
					b_->qw = t19;
					b_->qx = t20;
					b_->qy = t21;
					b_->qz = t22;
				}
				double xx_ = (qx_ * qx_);
				double yy_ = (qy_ * qy_);
				double zz_ = (qz_ * qz_);
				double xy_ = (qx_ * qy_);
				double xz_ = (qx_ * qz_);
				double yz_ = (qy_ * qz_);
				double xw_ = (qw_ * qx_);
				double yw_ = (qw_ * qy_);
				double zw_ = (qw_ * qz_);
				double r11_ = (1.0 - (2.0 * ((yy_ + zz_))));
				double r12_ = (2.0 * ((xy_ - zw_)));
				double r13_ = (2.0 * ((xz_ + yw_)));
				double r21_ = (2.0 * ((xy_ + zw_)));
				double r22_ = (1.0 - (2.0 * ((xx_ + zz_))));
				double r23_ = (2.0 * ((yz_ - xw_)));
				double r31_ = (2.0 * ((xz_ - yw_)));
				double r32_ = (2.0 * ((yz_ + xw_)));
				double r33_ = (1.0 - (2.0 * ((xx_ + yy_))));
				{
					double t23 = r11_;
					double t24 = r12_;
					double t25 = r13_;
					double t26 = r21_;
					double t27 = r22_;
					double t28 = r23_;
					double t29 = r31_;
					double t30 = r32_;
					double t31 = r33_;
					b_->r11 = t23;
					b_->r12 = t24;
					b_->r13 = t25;
					b_->r21 = t26;
					b_->r22 = t27;
					b_->r23 = t28;
					b_->r31 = t29;
					b_->r32 = t30;
					b_->r33 = t31;
				}
				double ia_ = b_->iIx;
				double ic_ = b_->iIy;
				double ie_ = b_->iIz;
				b_->i11 = ((((r11_ * r11_) * ia_) + ((r12_ * r12_) * ic_)) + ((r13_ * r13_) * ie_));
				b_->i12 = ((((r11_ * r21_) * ia_) + ((r12_ * r22_) * ic_)) + ((r13_ * r23_) * ie_));
				b_->i13 = ((((r11_ * r31_) * ia_) + ((r12_ * r32_) * ic_)) + ((r13_ * r33_) * ie_));
				b_->i22 = ((((r21_ * r21_) * ia_) + ((r22_ * r22_) * ic_)) + ((r23_ * r23_) * ie_));
				b_->i23 = ((((r21_ * r31_) * ia_) + ((r22_ * r32_) * ic_)) + ((r23_ * r33_) * ie_));
				b_->i33 = ((((r31_ * r31_) * ia_) + ((r32_ * r32_) * ic_)) + ((r33_ * r33_) * ie_));
			}
		}
	}
}

// core/world.lua:3421 world.stageRelax
static void world_stageRelax(Ctx *restrict X, WTune *t_, int64_t groupCount_, int64_t m_) {
	if (((groupCount_) != NILI && (t_->relaxIterations > 0.0))) {
		world_contactGroups_solve(X, (54), groupCount_, (int64_t)(t_->relaxIterations), t_);
	} else {
		for (int64_t __ = 1, e2 = (int64_t)floor(t_->relaxIterations); __ <= e2; __++) {
			world_solve(X, (54), X->world_REC, m_);
		}
	}
}

// core/world.lua:3458 world.stageRestitution
static void world_stageRestitution(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, int PITCH_, int64_t m_, int pressure_, double stiffness_) {
	double rs_ = t_->restitutionSpeed;
	if ((X->world_ISL && X->world_WARMP)) {
		for (int64_t i_ = 1, e1 = m_; i_ <= e1; i_++) {
			Rec *r_ = X->world_REC[IDX(i_, CAP_contacts)];
			{
				double t2 = r_->v[IDX((58), 84)];
				double t3 = r_->v[IDX((59), 84)];
				double t4 = r_->v[IDX((60), 84)];
				r_->v[IDX((80), 84)] = t2;
				r_->v[IDX((81), 84)] = t3;
				r_->v[IDX((82), 84)] = t4;
			}
		}
	}
	int any_ = 0;
	int pair_ = 0;
	int row_ = 0;
	for (int64_t i_1 = 1, e5 = m_; i_1 <= e5; i_1++) {
		Rec *r_1 = X->world_REC[IDX(i_1, CAP_contacts)];
		if ((pressure_ && (r_1->v[IDX((58), 84)] == 0.0))) {
			r_1->v[IDX((61), 84)] = 0.0;
		}
		int dug_ = ((r_1->v[IDX((3), 84)] == 1.0) && (r_1->a->digStep == (double)(stamp_)));
		r_1->impact = (((r_1->v[IDX((55), 84)] < -(rs_)) && (r_1->v[IDX((61), 84)] > 0.0)) && (((r_1->v[IDX((57), 84)] > 0.0) || dug_)));
		if (r_1->impact) {
			any_ = 1;
			double kind_ = r_1->v[IDX((3), 84)];
			if ((dug_ || !isnil(((((kind_ == 1.0) && (stiffness_ > 0.0)) ? r_1->a->sideRadius : NIL))))) {
				{
					int64_t t6 = stamp_;
					r_1->a->rowStep = (double)(t6);
					row_ = 1;
				}
			}
			if ((kind_ != 1.0)) {
				pair_ = 1;
				r_1->a->bounceStep = (double)(stamp_);
				if ((kind_ == 2.0)) {
					r_1->b->bounceStep = (double)(stamp_);
				}
			}
		}
	}
	if (pair_) {
		int grew_ = 1;
		while (grew_) {
			grew_ = 0;
			for (int64_t i_2 = 1, e7 = m_; i_2 <= e7; i_2++) {
				Rec *r_2 = X->world_REC[IDX(i_2, CAP_contacts)];
				if (((r_2->v[IDX((3), 84)] == 2.0) && (r_2->v[IDX((61), 84)] > 0.0))) {
					Body *a_ = r_2->a;
					Body *b_ = r_2->b;
					if ((a_->bounceStep == (double)(stamp_))) {
						if ((b_->bounceStep != (double)(stamp_))) {
							b_->bounceStep = (double)(stamp_);
							b_->rowStep = (double)(stamp_);
							grew_ = 1;
							row_ = 1;
						}
					} else if ((b_->bounceStep == (double)(stamp_))) {
						a_->bounceStep = (double)(stamp_);
						a_->rowStep = (double)(stamp_);
						grew_ = 1;
						row_ = 1;
					}
				}
			}
		}
		if (((t_->supportPatch > 0.0) && X->world_MANIFOLDS)) {
			for (int64_t g_ = 1, e8 = X->world_nGH; g_ <= e8; g_++) {
				Rec *h_ = X->world_REC[IDX(X->world_GH[IDX(g_, CAP_contacts)], CAP_contacts)];
				Body *a_1 = h_->a;
				if (((X->world_GE[IDX(g_, CAP_contacts)] == 3) && (a_1->bounceStep == (double)(stamp_)))) {
					for (int64_t q_ = 0, e9 = (int64_t)floor((h_->v[IDX((64), 84)] - 1.0)); q_ <= e9; q_++) {
						if ((X->world_REC[IDX((int64_t)(h_->v[IDX(((65) + q_), 84)]), CAP_contacts)]->v[IDX((61), 84)] > 0.0)) {
							{
								int64_t t10 = stamp_;
								a_1->rowStep = (double)(t10);
								row_ = 1;
							}
							break;
						}
					}
				}
			}
		}
		if (row_) {
			grew_ = 1;
			while (grew_) {
				grew_ = 0;
				for (int64_t i_3 = 1, e11 = m_; i_3 <= e11; i_3++) {
					Rec *r_3 = X->world_REC[IDX(i_3, CAP_contacts)];
					if (((r_3->v[IDX((3), 84)] == 2.0) && (r_3->v[IDX((61), 84)] > 0.0))) {
						Body *a_2 = r_3->a;
						Body *b_1 = r_3->b;
						if ((a_2->rowStep == (double)(stamp_))) {
							if ((b_1->rowStep != (double)(stamp_))) {
								b_1->rowStep = (double)(stamp_);
								grew_ = 1;
							}
						} else if ((b_1->rowStep == (double)(stamp_))) {
							a_2->rowStep = (double)(stamp_);
							grew_ = 1;
						}
					}
				}
			}
		}
	}
	if (any_) {
		int64_t nb_ = 0;
		if (X->world_MANIFOLDS) {
			for (int64_t g_1 = 1, e12 = X->world_nGH; g_1 <= e12; g_1++) {
				Rec *h_1 = X->world_REC[IDX(X->world_GH[IDX(g_1, CAP_contacts)], CAP_contacts)];
				h_1->v[IDX((78), 84)] = (double)(-(1));
				for (int64_t q_1 = 0, e13 = (int64_t)floor((h_1->v[IDX((64), 84)] - 1.0)); q_1 <= e13; q_1++) {
					Rec *r_4 = X->world_REC[IDX((int64_t)(h_1->v[IDX(((65) + q_1), 84)]), CAP_contacts)];
					Body *a_3 = r_4->a;
					double kind_1 = r_4->v[IDX((3), 84)];
					if ((r_4->impact || ((((r_4->v[IDX((61), 84)] > 0.0) && pair_) && (((a_3->bounceStep == (double)(stamp_)) || (((kind_1 == 2.0) && (r_4->b->bounceStep == (double)(stamp_)))))))))) {
						h_1->v[IDX((78), 84)] = (double)(stamp_);
					}
				}
			}
		}
		for (int64_t i_4 = 1, e14 = m_; i_4 <= e14; i_4++) {
			Rec *r_5 = X->world_REC[IDX(i_4, CAP_contacts)];
			double v0_ = r_5->v[IDX((55), 84)];
			Body *a_4 = r_5->a;
			double kind_2 = r_5->v[IDX((3), 84)];
			double gn_ = ({ double t15 = (X->world_MANIFOLDS ? r_5->v[IDX((64), 84)] : NIL); !isnil(t15) ? t15 : 0.0; });
			if ((gn_ != 0.0)) {
				Rec *h_2 = ({ Rec *t16 = (((gn_ > 0.0)) ? r_5 : NULL); (t16) != NULL ? t16 : X->world_REC[IDX((int64_t)(r_5->v[IDX((73), 84)]), CAP_contacts)]; });
				if ((h_2->v[IDX((78), 84)] == (double)(stamp_))) {
					nb_ = (nb_ + 1);
					X->world_BOUNCE[IDX(nb_, CAP_contacts)] = r_5;
					if (r_5->impact) {
						r_5->v[IDX((62), 84)] = (-(r_5->v[IDX((57), 84)]) * v0_);
					} else {
						r_5->v[IDX((62), 84)] = r_5->v[IDX((54), 84)];
						if (((((X->world_AT_ON && (kind_2 == 1.0)) && (r_5->v[IDX((63), 84)] < -(rs_))) && (r_5->v[IDX((57), 84)] > 0.0)) && (((!(!isnil(a_4->sideRadius)) || (t_->supportPatch == 0.0)) || (r_5->v[IDX((61), 84)] > 0.0))))) {
							r_5->v[IDX((62), 84)] = (-(r_5->v[IDX((57), 84)]) * r_5->v[IDX((63), 84)]);
						}
					}
				}
			} else if (r_5->impact) {
				nb_ = (nb_ + 1);
				X->world_BOUNCE[IDX(nb_, CAP_contacts)] = r_5;
				r_5->v[IDX((62), 84)] = (-(r_5->v[IDX((57), 84)]) * v0_);
			} else if (((pair_ && (r_5->v[IDX((61), 84)] > 0.0)) && (((a_4->bounceStep == (double)(stamp_)) || (((kind_2 == 2.0) && (r_5->b->bounceStep == (double)(stamp_)))))))) {
				nb_ = (nb_ + 1);
				X->world_BOUNCE[IDX(nb_, CAP_contacts)] = r_5;
				r_5->v[IDX((62), 84)] = r_5->v[IDX((54), 84)];
				if ((((X->world_AT_ON && (kind_2 == 1.0)) && (r_5->v[IDX((63), 84)] < -(rs_))) && (r_5->v[IDX((57), 84)] > 0.0))) {
					r_5->v[IDX((62), 84)] = (-(r_5->v[IDX((57), 84)]) * r_5->v[IDX((63), 84)]);
				}
			}
		}
		if ((X->world_MANIFOLDS && (stiffness_ > 0.0))) {
			for (int64_t g_2 = 1, e17 = X->world_nGH; g_2 <= e17; g_2++) {
				Rec *h_3 = X->world_REC[IDX(X->world_GH[IDX(g_2, CAP_contacts)], CAP_contacts)];
				if (((X->world_GE[IDX(g_2, CAP_contacts)] == 3) && (h_3->v[IDX((78), 84)] == (double)(stamp_)))) {
					world_loadTurf(X, h_3, stiffness_, rs_, dt_, PITCH_);
				}
			}
		}
		double tol_ = t_->restitutionTol;
		double least_ = t_->restitutionIterations;
		double most_ = t_->restitutionMaxIterations;
		if (!(row_)) {
			most_ = least_;
		}
		int64_t passes_ = 0;
		while ((least_ > 0.0)) {
			double dm_ = world_solve(X, (62), X->world_BOUNCE, nb_);
			passes_ = (passes_ + 1);
			if ((((double)(passes_) >= most_) || ((((double)(passes_) >= least_) && (dm_ < tol_))))) {
				break;
			}
			if ((((double)(passes_) == least_) && row_)) {
				int64_t k_ = 0;
				for (int64_t i_5 = 1, e20 = nb_; i_5 <= e20; i_5++) {
					Rec *r_6 = X->world_BOUNCE[IDX(i_5, CAP_contacts)];
					if (((r_6->a->rowStep == (double)(stamp_)) || (((r_6->v[IDX((3), 84)] == 2.0) && (r_6->b->rowStep == (double)(stamp_)))))) {
						k_ = (k_ + 1);
						X->world_BOUNCE[IDX(k_, CAP_contacts)] = r_6;
					}
				}
				nb_ = k_;
			}
		}
		w_->bouncePasses = (w_->bouncePasses + passes_);
	}
}

// core/world.lua:3647 world.stageStore
static void world_stageStore(Ctx *restrict X, World *w_, WTune *t_, int64_t stamp_, Body **bodies_, int64_t m_, int64_t nPair_, int64_t nb_, int pressure_, int useGyro_) {
	if ((((t_->contactMomentum > 0.0) && useGyro_) && (m_ > 0))) {
		for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
			Body *b_ = bodies_[IDX(i_, CAP_bodies)];
			if ((((b_->awake && (b_->cStep == (double)(stamp_))) && ((!(X->world_ISL) || (b_->inRun == (double)(stamp_))))) && same(b_->Ix, b_->Iy))) {
				double x_ = b_->oldAx;
				double y_ = b_->oldAy;
				double z_ = b_->oldAz;
				double wx_ = (b_->wx - b_->gyroX);
				double wy_ = (b_->wy - b_->gyroY);
				double wz_ = (b_->wz - b_->gyroZ);
				double d_ = (((b_->Iz - b_->Ix)) * ((((wx_ * x_) + (wy_ * y_)) + (wz_ * z_))));
				{
					struct R_body_invInertiaMul t2 = body_invInertiaMul(X, b_, ((b_->Ix * wx_) + (d_ * x_)), ((b_->Ix * wy_) + (d_ * y_)), ((b_->Ix * wz_) + (d_ * z_)));
					b_->wx = t2.v1;
					b_->wy = t2.v2;
					b_->wz = t2.v3;
				}
			}
		}
	}
	Body *proj_ = w_->projectile;
	for (int64_t i_1 = 1, e4 = m_; i_1 <= e4; i_1++) {
		Rec *r_ = X->world_REC[IDX(i_1, CAP_contacts)];
		double idx_ = r_->v[IDX((4), 84)];
		double kind_ = r_->v[IDX((3), 84)];
		if ((pressure_ && (r_->v[IDX((58), 84)] == 0.0))) {
			r_->v[IDX((61), 84)] = 0.0;
		}
		if (((kind_ == 1.0) || (kind_ == 4.0))) {
			Body *a_ = r_->a;
			int64_t k_ = X->collide_slot[IDX((int64_t)(idx_), CAP_contacts)];
			double ln_ = r_->v[IDX((58), 84)];
			double l1_ = r_->v[IDX((59), 84)];
			double l2_ = r_->v[IDX((60), 84)];
			if ((kind_ == 4.0)) {
				{
					double t5 = ((l1_ * r_->v[IDX((8), 84)]) + (l2_ * r_->v[IDX((11), 84)]));
					double t6 = ((l1_ * r_->v[IDX((9), 84)]) + (l2_ * r_->v[IDX((12), 84)]));
					l1_ = t5;
					l2_ = t6;
				}
			}
			{
				int64_t t7 = stamp_;
				double t8 = ln_;
				double t9 = l1_;
				double t10 = l2_;
				a_->gStamp[IDX(k_, CAP_slots)] = (double)(t7);
				a_->gN[IDX(k_, CAP_slots)] = t8;
				a_->gT1[IDX(k_, CAP_slots)] = t9;
				a_->gT2[IDX(k_, CAP_slots)] = t10;
			}
			if ((pressure_ && (ln_ > 0.0))) {
				if ((r_->v[IDX((55), 84)] < -(t_->restitutionSpeed))) {
					a_->impact = (double)(stamp_);
				}
				if ((r_->v[IDX((83), 84)] > a_->dig)) {
					a_->dig = r_->v[IDX((83), 84)];
				}
			}
			if (((t_->supportDrag > 0.0) && (ln_ > 0.0))) {
				if ((a_->groundImpulse == 0.0)) {
					X->world_first[IDX(a_->index, CAP_bodies)] = i_1;
				}
				X->world_last[IDX(a_->index, CAP_bodies)] = i_1;
			}
			a_->groundImpulse = (a_->groundImpulse + ln_);
			if (((w_->onContact && (a_ == proj_)) && (r_->v[IDX((61), 84)] > 0.0))) {
				ev_onContact(X, w_->time, a_, NULL, r_->v[IDX((61), 84)], ln_);
			}
			if (((w_->onGround && (r_->v[IDX((61), 84)] > 0.0)) && (r_->v[IDX((55), 84)] < -(t_->restitutionSpeed)))) {
				ev_onGround(X, w_->time, a_, r_->v[IDX((61), 84)], X->collide_px[IDX((int64_t)(idx_), CAP_contacts)], X->collide_py[IDX((int64_t)(idx_), CAP_contacts)], -(r_->v[IDX((55), 84)]));
			}
			if ((((r_->v[IDX((61), 84)] > 0.0) && (a_ == proj_)) && !((w_->firstContact) != NULL))) {
				if (!isnil(((t_->deadLanding > 0.0) ? a_->flySpin : NIL))) {
					double nose_ = -(a_->r33);
					if ((((((nose_ >= sin(lrad(t_->deadNoseMin))) && (nose_ <= sin(lrad(t_->deadNoseMax)))) && (fabs(a_->flySpin) >= t_->deadSpinMin)) && (a_->flyTurn <= t_->deadTurnMax)) && (a_->flyYaw <= sin(lrad(t_->deadYawMax))))) {
						w_->deadLanded = 1;
						double k_1 = (t_->deadSpin * a_->flySpin);
						{
							double t11 = (a_->vx * t_->deadRun);
							double t12 = (a_->vy * t_->deadRun);
							a_->vx = t11;
							a_->vy = t12;
							a_->vz = 0.0;
						}
						{
							double t13 = (k_1 * a_->r13);
							double t14 = (k_1 * a_->r23);
							double t15 = (k_1 * a_->r33);
							a_->wx = t13;
							a_->wy = t14;
							a_->wz = t15;
						}
						{
							double t16 = k_1;
							double t17 = w_->time;
							a_->dead = t16;
							a_->deadAt = t17;
						}
					}
				}
				world_noteContact(X, w_, a_, NULL, X->collide_px[IDX((int64_t)(idx_), CAP_contacts)], X->collide_py[IDX((int64_t)(idx_), CAP_contacts)], X->collide_pz[IDX((int64_t)(idx_), CAP_contacts)]);
			}
		} else if ((r_->v[IDX((61), 84)] > 0.0)) {
			Body *a_1 = r_->a;
			if ((kind_ == 3.0)) {
				a_1->restStep = (double)(stamp_);
				if ((a_1->shape == 2)) {
					if ((a_1->rrStamp != (double)(stamp_))) {
						{
							int64_t t19 = stamp_;
							a_1->rrStamp = (double)(t19);
							a_1->rrImp = 0.0;
						}
					}
					a_1->rrImp = (a_1->rrImp + r_->v[IDX((58), 84)]);
				}
			} else {
				Body *b_1 = r_->b;
				if ((a_1->shape == 2)) {
					if ((a_1->rrStamp != (double)(stamp_))) {
						{
							int64_t t20 = stamp_;
							a_1->rrStamp = (double)(t20);
							a_1->rrImp = 0.0;
						}
					}
					a_1->rrImp = (a_1->rrImp + r_->v[IDX((58), 84)]);
				}
				if ((b_1->shape == 2)) {
					if ((b_1->rrStamp != (double)(stamp_))) {
						{
							int64_t t21 = stamp_;
							b_1->rrStamp = (double)(t21);
							b_1->rrImp = 0.0;
						}
					}
					b_1->rrImp = (b_1->rrImp + r_->v[IDX((58), 84)]);
				}
				{
					int64_t t22 = stamp_;
					Body *t23 = b_1;
					a_1->propStep = (double)(t22);
					a_1->propBy = t23;
				}
				{
					int64_t t24 = stamp_;
					Body *t25 = a_1;
					b_1->propStep = (double)(t24);
					b_1->propBy = t25;
				}
				double ta_ = a_1->sleepTime;
				double tb_ = b_1->sleepTime;
				if ((a_1->mateStep != (double)(stamp_))) {
					{
						int64_t t26 = stamp_;
						double t27 = tb_;
						a_1->mateStep = (double)(t26);
						a_1->mateMin = t27;
					}
				} else if ((tb_ < a_1->mateMin)) {
					a_1->mateMin = tb_;
				}
				if ((b_1->mateStep != (double)(stamp_))) {
					{
						int64_t t28 = stamp_;
						double t29 = ta_;
						b_1->mateStep = (double)(t28);
						b_1->mateMin = t29;
					}
				} else if ((ta_ < b_1->mateMin)) {
					b_1->mateMin = ta_;
				}
			}
			Body *other_ = X->collide_B[IDX((int64_t)(idx_), CAP_contacts)];
			Body *first_ = X->collide_A[IDX((int64_t)(idx_), CAP_contacts)];
			if (w_->onContact) {
				ev_onContact(X, w_->time, first_, other_, r_->v[IDX((61), 84)], r_->v[IDX((58), 84)]);
			}
			{
				first_->touched = 1;
				other_->touched = 1;
			}
			if (!(!isnil(first_->touchT))) {
				first_->touchT = w_->time;
			}
			if (!(!isnil(other_->touchT))) {
				other_->touchT = w_->time;
			}
			if ((first_ == proj_)) {
				if (!(!isnil(other_->batonT))) {
					other_->batonT = w_->time;
				}
			} else if ((other_ == proj_)) {
				if (!(!isnil(first_->batonT))) {
					first_->batonT = w_->time;
				}
			}
			if ((((proj_) != NULL && !((w_->firstHit) != NULL)) && (((first_ == proj_) || (other_ == proj_))))) {
				world_noteContact(X, w_, proj_, ({ Body *t31 = (((first_ == proj_)) ? other_ : NULL); (t31) != NULL ? t31 : first_; }), X->collide_px[IDX((int64_t)(idx_), CAP_contacts)], X->collide_py[IDX((int64_t)(idx_), CAP_contacts)], X->collide_pz[IDX((int64_t)(idx_), CAP_contacts)]);
			}
			if ((((((w_->shield) != NULL ? proj_ : NULL)) != NULL && !((w_->shieldHit) != NULL)) && (((((first_ == proj_) && (other_ == w_->shield))) || (((first_ == w_->shield) && (other_ == proj_))))))) {
				note_shield(X, w_, X->collide_px[IDX((int64_t)(idx_), CAP_contacts)], X->collide_py[IDX((int64_t)(idx_), CAP_contacts)], X->collide_pz[IDX((int64_t)(idx_), CAP_contacts)]);
				{
					proj_->vx = 0.0;
					proj_->vy = 0.0;
					proj_->vz = 0.0;
					proj_->wx = 0.0;
					proj_->wy = 0.0;
					proj_->wz = 0.0;
				}
			}
		}
	}
	if (((t_->supportGraph > 0.0) && (nPair_ > 0))) {
		world_markSupports(X, stamp_, m_, nPair_);
	}
	if ((X->world_ISL && X->world_WARMP)) {
		for (int64_t i_2 = 1, e33 = m_; i_2 <= e33; i_2++) {
			Rec *r_1 = X->world_REC[IDX(i_2, CAP_contacts)];
			double kind_1 = r_1->v[IDX((3), 84)];
			double idx_1 = r_1->v[IDX((4), 84)];
			if (((((kind_1 == 2.0) || (kind_1 == 3.0))) && (idx_1 <= (double)(nPair_)))) {
				Body *a_2 = r_1->a;
				Pw *pw_ = (&a_2->pw);
				double *PS_ = pw_->S;
				int64_t q_ = 1;
				while (((q_ <= pw_->n) && (PS_[IDX(q_, CAP_warm)] == (double)(stamp_)))) {
					q_ = (q_ + 1);
				}
				if ((q_ > pw_->n)) {
					pw_->n = q_;
				}
				double ln_1 = r_1->v[IDX((80), 84)];
				double l1_1 = r_1->v[IDX((81), 84)];
				double l2_1 = r_1->v[IDX((82), 84)];
				{
					int64_t t35 = stamp_;
					int64_t t36 = X->collide_feat[IDX((int64_t)(idx_1), CAP_contacts)];
					Body *t37 = ({ Body *t34 = (((X->collide_A[IDX((int64_t)(idx_1), CAP_contacts)] == a_2)) ? X->collide_B[IDX((int64_t)(idx_1), CAP_contacts)] : NULL); (t34) != NULL ? t34 : X->collide_A[IDX((int64_t)(idx_1), CAP_contacts)]; });
					double t38 = ln_1;
					PS_[IDX(q_, CAP_warm)] = (double)(t35);
					pw_->F[IDX(q_, CAP_warm)] = (double)(t36);
					pw_->B[IDX(q_, CAP_warm)] = t37;
					pw_->N[IDX(q_, CAP_warm)] = t38;
				}
				pw_->X[IDX(q_, CAP_warm)] = ((l1_1 * r_1->v[IDX((8), 84)]) + (l2_1 * r_1->v[IDX((11), 84)]));
				pw_->Y[IDX(q_, CAP_warm)] = ((l1_1 * r_1->v[IDX((9), 84)]) + (l2_1 * r_1->v[IDX((12), 84)]));
				pw_->Z[IDX(q_, CAP_warm)] = ((l1_1 * r_1->v[IDX((10), 84)]) + (l2_1 * r_1->v[IDX((13), 84)]));
			}
		}
	}
}

// core/world.lua:3801 world.stageSettle
static void world_stageSettle(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, View *PATCHES_, int PITCH_, Body **bodies_, double g_, int64_t nPair_, int64_t nb_, int pressure_, double slop_, Surf *surf_) {
	w_->time = (w_->time + dt_);
	if (!(X->world_ISL)) {
		w_->steps = (stamp_ + 1);
	}
	double sinTopple_ = sin(lrad(t_->toppleDeg));
	double half_ = t_->pitchHalfWidth;
	double len_ = t_->pitchLength;
	double om_ = t_->outMargin;
	double sleepLin2_ = (t_->sleepLin * t_->sleepLin);
	double sleepAng2_ = (t_->sleepAng * t_->sleepAng);
	double sleepTime_ = t_->sleepTime;
	for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		if ((b_->awake && ((!(X->world_ISL) || (b_->inRun == (double)(stamp_)))))) {
			double gi_ = b_->groundImpulse;
			if ((gi_ <= 0.0)) {
				b_->plough = 0.0;
			}
			if ((gi_ > 0.0)) {
				double load_ = gi_;
				if ((b_->impact == (double)(stamp_))) {
					double wt_ = ((b_->m * g_) * dt_);
					if ((load_ > wt_)) {
						load_ = wt_;
					}
				}
				if ((b_->shape == 2)) {
					double ux_ = b_->r13;
					double uy_ = b_->r23;
					double uz_ = b_->r33;
					double wx_ = b_->wx;
					double wy_ = b_->wy;
					double wz_ = b_->wz;
					double wu_ = (((wx_ * ux_) + (wy_ * uy_)) + (wz_ * uz_));
					double px_ = (wx_ - (wu_ * ux_));
					double py_ = (wy_ - (wu_ * uy_));
					double pz_ = (wz_ - (wu_ * uz_));
					double i11_ = b_->i11;
					double i12_ = b_->i12;
					double i13_ = b_->i13;
					double i22_ = b_->i22;
					double i23_ = b_->i23;
					double i33_ = b_->i33;
					double gr_ = load_;
					double L_ = ((b_->dig * gi_) + ((t_->batonTurnHold * surf_->roll) * gr_));
					double p2_ = (((px_ * px_) + (py_ * py_)) + (pz_ * pz_));
					if (((L_ > 0.0) && (p2_ > 1e-12))) {
						double pn_ = sqrt(p2_);
						double ex_ = (px_ / pn_);
						double ey_ = (py_ / pn_);
						double ez_ = (pz_ / pn_);
						double ix_ = (((i11_ * ex_) + (i12_ * ey_)) + (i13_ * ez_));
						double iy_ = (((i12_ * ex_) + (i22_ * ey_)) + (i23_ * ez_));
						double iz_ = (((i13_ * ex_) + (i23_ * ey_)) + (i33_ * ez_));
						double stop_ = (pn_ / ((((ex_ * ix_) + (ey_ * iy_)) + (ez_ * iz_))));
						if ((L_ > stop_)) {
							L_ = stop_;
						}
						{
							double t2 = (wx_ - (L_ * ix_));
							double t3 = (wy_ - (L_ * iy_));
							double t4 = (wz_ - (L_ * iz_));
							wx_ = t2;
							wy_ = t3;
							wz_ = t4;
						}
					}
					L_ = ((b_->dig * gi_) + (surf_->roll * gr_));
					if (((L_ > 0.0) && (((wu_ > 1e-9) || (wu_ < -(1e-9)))))) {
						double ix_1 = (((i11_ * ux_) + (i12_ * uy_)) + (i13_ * uz_));
						double iy_1 = (((i12_ * ux_) + (i22_ * uy_)) + (i23_ * uz_));
						double iz_1 = (((i13_ * ux_) + (i23_ * uy_)) + (i33_ * uz_));
						double stop_1 = (wu_ / ((((ux_ * ix_1) + (uy_ * iy_1)) + (uz_ * iz_1))));
						if ((stop_1 < 0.0)) {
							stop_1 = -(stop_1);
						}
						if ((L_ > stop_1)) {
							L_ = stop_1;
						}
						if ((wu_ < 0.0)) {
							L_ = -(L_);
						}
						{
							double t5 = (wx_ - (L_ * ix_1));
							double t6 = (wy_ - (L_ * iy_1));
							double t7 = (wz_ - (L_ * iz_1));
							wx_ = t5;
							wy_ = t6;
							wz_ = t7;
						}
					}
					{
						double t8 = wx_;
						double t9 = wy_;
						double t10 = wz_;
						b_->wx = t8;
						b_->wy = t9;
						b_->wz = t10;
					}
				} else if ((b_->digStep == (double)(stamp_))) {
				} else if (((t_->kubbSpinHold < 1.0) && (b_->dig > 0.0))) {
					double ux_1 = b_->r13;
					double uy_1 = b_->r23;
					double uz_1 = b_->r33;
					double wx_1 = b_->wx;
					double wy_1 = b_->wy;
					double wz_1 = b_->wz;
					double wu_1 = (((wx_1 * ux_1) + (wy_1 * uy_1)) + (wz_1 * uz_1));
					{
						double t11 = (wx_1 - (wu_1 * ux_1));
						double t12 = (wy_1 - (wu_1 * uy_1));
						double t13 = (wz_1 - (wu_1 * uz_1));
						b_->wx = t11;
						b_->wy = t12;
						b_->wz = t13;
					}
					world_rollResist(X, b_, b_->dig, gi_);
					double i11_1 = b_->i11;
					double i12_1 = b_->i12;
					double i13_1 = b_->i13;
					double i22_1 = b_->i22;
					double i23_1 = b_->i23;
					double i33_1 = b_->i33;
					double L_1 = ((t_->kubbSpinHold * b_->dig) * gi_);
					if (((wu_1 > 1e-9) || (wu_1 < -(1e-9)))) {
						double ix_2 = (((i11_1 * ux_1) + (i12_1 * uy_1)) + (i13_1 * uz_1));
						double iy_2 = (((i12_1 * ux_1) + (i22_1 * uy_1)) + (i23_1 * uz_1));
						double iz_2 = (((i13_1 * ux_1) + (i23_1 * uy_1)) + (i33_1 * uz_1));
						double stop_2 = (wu_1 / ((((ux_1 * ix_2) + (uy_1 * iy_2)) + (uz_1 * iz_2))));
						if ((stop_2 < 0.0)) {
							stop_2 = -(stop_2);
						}
						if ((L_1 > stop_2)) {
							L_1 = stop_2;
						}
						if ((wu_1 < 0.0)) {
							L_1 = -(L_1);
						}
						double kx_ = ((wu_1 * ux_1) - (L_1 * ix_2));
						double ky_ = ((wu_1 * uy_1) - (L_1 * iy_2));
						double kz_ = ((wu_1 * uz_1) - (L_1 * iz_2));
						{
							double t15 = (b_->wx + kx_);
							double t16 = (b_->wy + ky_);
							double t17 = (b_->wz + kz_);
							b_->wx = t15;
							b_->wy = t16;
							b_->wz = t17;
						}
					}
				} else {
					world_rollResist(X, b_, b_->dig, gi_);
				}
				double boxRoll_ = surf_->boxRoll;
				if ((!isnil(boxRoll_) && (b_->shape != 2))) {
					world_rollResist(X, b_, boxRoll_, load_);
				}
				Tex *tex_ = surf_->texture;
				if ((tex_) != NULL) {
					int continuous_ = (t_->supportDrag > 0.0);
					double r33_ = b_->r33;
					if ((r33_ < 0.0)) {
						r33_ = -(r33_);
					}
					double hd_ = tex_->hold;
					if (((!isnil(hd_) && (b_->shape == 1)) && ((continuous_ || (r33_ > (0.866)))))) {
						double share_ = (load_ / (((b_->m * g_) * dt_)));
						if ((share_ > 1.0)) {
							share_ = 1.0;
						}
						if (continuous_) {
							share_ = (share_ * X->world_ends[IDX(i_, CAP_contacts)]);
						}
						double f_ = (1.0 - ((hd_ * share_) * dt_));
						if ((f_ < 0.0)) {
							f_ = 0.0;
						}
						if (continuous_) {
							double s_ = (((f_ - 1.0)) / (((b_->i11 * b_->i22) - (b_->i12 * b_->i12))));
							double tx_ = ((((b_->i22 * b_->wx) - (b_->i12 * b_->wy))) * s_);
							double ty_ = ((((b_->i11 * b_->wy) - (b_->i12 * b_->wx))) * s_);
							b_->wz = ((b_->wz + (b_->i13 * tx_)) + (b_->i23 * ty_));
						}
						{
							double t20 = (b_->wx * f_);
							double t21 = (b_->wy * f_);
							b_->wx = t20;
							b_->wy = t21;
						}
					}
					double vx_ = b_->vx;
					double vy_ = b_->vy;
					double v2_ = ((vx_ * vx_) + (vy_ * vy_));
					if (continuous_) {
						if (((X->world_ends[IDX(i_, CAP_contacts)] < 1.0) && ((((tex_->drag > 0.0) || (tex_->grip > 0.0)) || !isnil(tex_->plough))))) {
							double rate_ = tex_->drag;
							if ((PATCHES_) != NULL) {
								struct R_ground_stuff t22 = ground_stuff(X, PATCHES_, b_->x, b_->y);
								double __ = t22.v1;
								double th_ = t22.v2;
								rate_ = (rate_ * ((1.0 + (surf_->field->dragVar * th_))));
							}
							world_apply(X, b_, i_, tex_, rate_, gi_, dt_, g_);
						}
					} else if ((v2_ > 1e-8)) {
						if ((r33_ > (0.866))) {
							double fm_ = tex_->footMu;
							if (!isnil(fm_)) {
								double h_ = b_->z;
								double wx_2 = b_->wx;
								double wy_2 = b_->wy;
								double sx_ = (vx_ - (h_ * wy_2));
								double sy_ = (vy_ + (h_ * wx_2));
								double s2_ = ((sx_ * sx_) + (sy_ * sy_));
								if ((s2_ > (tex_->footSpeed * tex_->footSpeed))) {
									double im_ = b_->im;
									double jx_ = (-(sx_) / ((im_ + ((h_ * h_) * b_->i22))));
									double jy_ = (-(sy_) / ((im_ + ((h_ * h_) * b_->i11))));
									double j2_ = ((jx_ * jx_) + (jy_ * jy_));
									double cap_ = (fm_ * gi_);
									if ((j2_ > (cap_ * cap_))) {
										double f_1 = (cap_ / sqrt(j2_));
										{
											double t25 = (jx_ * f_1);
											double t26 = (jy_ * f_1);
											jx_ = t25;
											jy_ = t26;
										}
									}
									double tx_1 = (h_ * jy_);
									double ty_1 = (-(h_) * jx_);
									{
										double t27 = (vx_ + (im_ * jx_));
										double t28 = (vy_ + (im_ * jy_));
										b_->vx = t27;
										b_->vy = t28;
									}
									b_->wx = ((wx_2 + (b_->i11 * tx_1)) + (b_->i12 * ty_1));
									b_->wy = ((wy_2 + (b_->i12 * tx_1)) + (b_->i22 * ty_1));
									b_->wz = ((b_->wz + (b_->i13 * tx_1)) + (b_->i23 * ty_1));
								}
							}
						} else if (((b_->shape == 2) || (r33_ < 0.5))) {
							double f_2 = tex_->drag;
							if ((PATCHES_) != NULL) {
								struct R_ground_stuff t29 = ground_stuff(X, PATCHES_, b_->x, b_->y);
								double __1 = t29.v1;
								double th_1 = t29.v2;
								f_2 = (f_2 * ((1.0 + (surf_->field->dragVar * th_1))));
							}
							if ((v2_ < (tex_->gripSpeed * tex_->gripSpeed))) {
								f_2 = (f_2 + tex_->grip);
							}
							double pl_ = tex_->plough;
							if (!isnil(pl_)) {
								double d_ = (b_->plough + (sqrt(v2_) * dt_));
								b_->plough = d_;
								f_2 = (f_2 + (pl_ * d_));
							}
							double share_1 = (load_ / (((b_->m * g_) * dt_)));
							if ((share_1 > 1.0)) {
								share_1 = 1.0;
							}
							f_2 = (1.0 - ((f_2 * share_1) * dt_));
							if ((f_2 < 0.0)) {
								f_2 = 0.0;
							}
							{
								double t31 = (vx_ * f_2);
								double t32 = (vy_ * f_2);
								b_->vx = t31;
								b_->vy = t32;
							}
							{
								double t33 = (b_->wx * f_2);
								double t34 = (b_->wy * f_2);
								double t35 = (b_->wz * f_2);
								b_->wx = t33;
								b_->wy = t34;
								b_->wz = t35;
							}
						}
					}
				}
			}
			if ((b_->rrStamp == (double)(stamp_))) {
				double imp_ = b_->rrImp;
				double wt_1 = ((b_->m * g_) * dt_);
				if ((imp_ > wt_1)) {
					imp_ = wt_1;
				}
				world_rollResist(X, b_, t_->pairRoll, imp_);
			}
			if ((b_->dig > 0.0)) {
				world_decayDig(X, b_, t_, dt_, surf_, gi_);
			}
			double r33_1 = b_->r33;
			if (((((b_->shape == 1) && !(b_->toppled)) && (r33_1 <= sinTopple_)) && (r33_1 >= -(sinTopple_)))) {
				b_->toppled = 1;
				b_->toppleT = w_->time;
			}
			if (b_->seated) {
				double s_1 = b_->seatS;
				double hz_ = b_->hz;
				double ex_1 = ((b_->x - ((s_1 * hz_) * b_->r13)) - b_->seatX);
				double ey_1 = ((b_->y - ((s_1 * hz_) * b_->r23)) - b_->seatY);
				double ez_1 = ((b_->z - ((s_1 * hz_) * r33_1)) - b_->seatZ);
				double sl_ = t_->seatSlide;
				if (((b_->toppled || (((ex_1 * ex_1) + (ey_1 * ey_1)) > (sl_ * sl_))) || (ez_1 > t_->seatLift))) {
					b_->seated = 0;
				}
			}
			double x_ = b_->x;
			double y_ = b_->y;
			if (((((x_ > (half_ + om_)) || (x_ < -(((half_ + om_))))) || (y_ < -(om_))) || (y_ > (len_ + om_)))) {
				b_->leftPitch = 1;
			}
			double vx_1 = b_->vx;
			double vy_1 = b_->vy;
			double vz_ = b_->vz;
			double wx_3 = b_->wx;
			double wy_3 = b_->wy;
			double wz_2 = b_->wz;
			int held_ = ((gi_ > 0.0) || (b_->restStep == (double)(stamp_)));
			if ((t_->supportGraph > 0.0)) {
				held_ = ((gi_ > 0.0) || (b_->supportStep == (double)(stamp_)));
			} else if ((!(held_) && (b_->propStep == (double)(stamp_)))) {
				Body *p_ = b_->propBy;
				held_ = ((!(p_->awake) || (p_->groundImpulse > 0.0)) || (p_->restStep == (double)(stamp_)));
			}
			int slow_ = (((((vx_1 * vx_1) + (vy_1 * vy_1)) + (vz_ * vz_)) < sleepLin2_) && ((((wx_3 * wx_3) + (wy_3 * wy_3)) + (wz_2 * wz_2)) < sleepAng2_));
			int groundBox_ = (((b_->shape == 1) && (b_->restStep != (double)(stamp_))) && (b_->propStep != (double)(stamp_)));
			if ((((slow_ && held_) && groundBox_) && !(PITCH_))) {
				slow_ = world_boxFlat(X, b_, t_->flatTol);
			}
			if ((slow_ && held_)) {
				double st_ = (b_->sleepTime + dt_);
				b_->sleepTime = st_;
				int ready_ = (st_ >= sleepTime_);
				if (((ready_ && PITCH_) && groundBox_)) {
					ready_ = world_supported(X, b_, nPair_, slop_);
				}
				if ((((ready_ && (b_->mateStep == (double)(stamp_))) && ((pressure_ || (b_->mateMin > 0.0)))) && ((b_->mateMin + dt_) < sleepTime_))) {
					ready_ = 0;
				}
				if (ready_) {
					X->world_epoch = (X->world_epoch + 1);
					b_->awake = 0;
					if (X->world_ISL) {
						b_->runNow = (double)(-(2));
					}
					{
						b_->vx = 0.0;
						b_->vy = 0.0;
						b_->vz = 0.0;
						b_->wx = 0.0;
						b_->wy = 0.0;
						b_->wz = 0.0;
					}
					b_->dig = 0.0;
					if ((((b_->shape == 1) && !(b_->toppled)) && body_wouldFall(X, b_, NIL, NIL, NIL))) {
						b_->toppled = 1;
						b_->toppleT = w_->time;
					}
				}
			} else {
				b_->sleepTime = 0.0;
			}
		}
	}
}

// core/world.lua:4068 world.run
static void world_run_4068(Ctx *restrict X, World *w_, WTune *t_, double dt_, int64_t stamp_, Prof *P_, double cut_) {
	double invDt_ = (1.0 / dt_);
	Surf *surf_ = w_->surface;
	double stiffness_ = ((t_->supportPatch > 0.0) ? (({ double t1 = surf_->impactStiffness; !isnil(t1) ? t1 : 0.0; })) : 0.0);
	double biteFade_ = (1.0 - (dt_ / (({ double t2 = surf_->biteTime; !isnil(t2) ? t2 : 1.0; }))));
	int PITCH_ = w_->pitch;
	View *PATCHES_ = w_->patches;
	Body **bodies_ = w_->bodies;
	int64_t nb_ = w_->n;
	double pc_ = NIL;
	double pt_ = NIL;
	double g_ = ({ double t3 = ((w_->law) != NULL ? w_->law->g : NIL); !isnil(t3) ? t3 : t_->g; });
	struct R_world_stageForces t4 = world_stageForces(X, w_, t_, dt_, stamp_, bodies_, cut_, g_, nb_, surf_);
	int inAir_ = t4.v1;
	Body *proj_ = t4.v2;
	int useGyro_ = t4.v3;
	struct R_world_stagePairs t6 = world_stagePairs(X, t_, dt_, stamp_, P_, bodies_, cut_, g_, nb_);
	int anyRim_ = t6.v1;
	double tmargin_ = t6.v2;
	int64_t nPair_ = world_stageGround(X, t_, dt_, stamp_, PATCHES_, bodies_, nb_, stiffness_, surf_, tmargin_);
	struct R_world_stagePrepare t9 = world_stagePrepare(X, w_, t_, dt_, stamp_, PATCHES_, PITCH_, anyRim_, biteFade_, invDt_, nPair_, surf_);
	int64_t m_ = t9.v1;
	int pressure_ = t9.v2;
	double slop_ = t9.v3;
	int64_t groupCount_ = world_stageSolve(X, t_, stamp_, m_, pressure_);
	world_stageIntegrate(X, w_, t_, dt_, stamp_, bodies_, inAir_, nb_, proj_, useGyro_);
	world_stageRelax(X, t_, groupCount_, m_);
	world_stageRestitution(X, w_, t_, dt_, stamp_, PITCH_, m_, pressure_, stiffness_);
	world_stageStore(X, w_, t_, stamp_, bodies_, m_, nPair_, nb_, pressure_, useGyro_);
	world_stageSettle(X, w_, t_, dt_, stamp_, PATCHES_, PITCH_, bodies_, g_, nPair_, nb_, pressure_, slop_, surf_);
}

// core/world.lua:4106 world.blockArrival
static double world_blockArrival(Ctx *restrict X, Body *a_, Body *b_, double h_, double margin_, double threshold_) {
	double dx_ = (a_->x - b_->x);
	double dy_ = (a_->y - b_->y);
	double dz_ = (a_->z - b_->z);
	double reach_ = ((a_->radius + b_->radius) + margin_);
	if (((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)) >= (reach_ * reach_))) {
		{
			return h_;
		}
	}
	X->collide_n = 0;
	collide_boxBox(X, a_, b_, margin_);
	if ((X->collide_n == 0)) {
		{
			return h_;
		}
	}
	double slack_ = (dmax((a_->sideRadius - a_->endRadius), (b_->sideRadius - b_->endRadius)) * ((1.0 - cos((3.141592653589793238462643383279502884 / (double)(((int64_t)((uint64_t)(4) * (uint64_t)((6))))))))));
	double cut_ = h_;
	for (int64_t k_ = 1, e2 = X->collide_n; k_ <= e2; k_++) {
		double x_ = (X->collide_px[IDX(k_, CAP_contacts)] - a_->x);
		double y_ = (X->collide_py[IDX(k_, CAP_contacts)] - a_->y);
		double z_ = (X->collide_pz[IDX(k_, CAP_contacts)] - a_->z);
		double u_ = (X->collide_px[IDX(k_, CAP_contacts)] - b_->x);
		double v_ = (X->collide_py[IDX(k_, CAP_contacts)] - b_->y);
		double w_ = (X->collide_pz[IDX(k_, CAP_contacts)] - b_->z);
		double vx_ = (((((a_->vx + (a_->wy * z_)) - (a_->wz * y_)) - b_->vx) - (b_->wy * w_)) + (b_->wz * v_));
		double vy_ = (((((a_->vy + (a_->wz * x_)) - (a_->wx * z_)) - b_->vy) - (b_->wz * u_)) + (b_->wx * w_));
		double vz_ = (((((a_->vz + (a_->wx * y_)) - (a_->wy * x_)) - b_->vz) - (b_->wx * v_)) + (b_->wy * u_));
		double speed_ = -(((((vx_ * X->collide_nx[IDX(k_, CAP_contacts)]) + (vy_ * X->collide_ny[IDX(k_, CAP_contacts)])) + (vz_ * X->collide_nz[IDX(k_, CAP_contacts)]))));
		if (((speed_ > threshold_) && (X->collide_sep[IDX(k_, CAP_contacts)] <= (speed_ * h_)))) {
			if ((X->collide_sep[IDX(k_, CAP_contacts)] <= (2.0 * slack_))) {
				{
					return h_;
				}
			}
			cut_ = dmin(cut_, (((X->collide_sep[IDX(k_, CAP_contacts)] - slack_)) / speed_));
		}
	}
	{
		return cut_;
	}
}

// core/world.lua:4137 world.boundary
static double world_boundary(Ctx *restrict X, Body **bodies_, int64_t nb_, double h_, double g_, WTune *t_) {
	double split_ = h_;
	int fast_ = 0;
	for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		b_->contactCut = h_;
		double moving_ = (((b_->isle == (double)(X->world_ISLE)) && b_->awake) ? b_->sideRadius : NIL);
		if ((t_->blockSplit > 0.0)) {
			X->world_SPD[IDX(i_, CAP_bodies)] = 0.0;
			if (!isnil(moving_)) {
				X->world_SPD[IDX(i_, CAP_bodies)] = ((sqrt((((b_->vx * b_->vx) + (b_->vy * b_->vy)) + (b_->vz * b_->vz))) + (g_ * h_)) + (sqrt((((b_->wx * b_->wx) + (b_->wy * b_->wy)) + (b_->wz * b_->wz))) * b_->radius));
				if (((2.0 * X->world_SPD[IDX(i_, CAP_bodies)]) > t_->restitutionSpeed)) {
					fast_ = 1;
				}
			}
		}
		if ((!isnil(((t_->groundSplit > 0.0) ? moving_ : NIL)) && (b_->groundImpulse <= 0.0))) {
			double w2_ = (((b_->wx * b_->wx) + (b_->wy * b_->wy)) + (b_->wz * b_->wz));
			double reach_ = (((((sqrt(w2_) * b_->radius) - b_->vz) + (g_ * h_))) * h_);
			if ((reach_ > 0.0)) {
				double z_ = body_lowestZ(X, b_);
				if (((z_ > 0.0) && (z_ <= reach_))) {
					X->collide_n = 0;
					collide_groundBox(X, b_, reach_);
					double first_ = h_;
					double second_ = h_;
					double v1_ = 0.0;
					double v2_ = 0.0;
					for (int64_t k_ = 1, e4 = X->collide_n; k_ <= e4; k_++) {
						double close_ = ((-(b_->vz) - (b_->wx * ((X->collide_py[IDX(k_, CAP_contacts)] - b_->y)))) + (b_->wy * ((X->collide_px[IDX(k_, CAP_contacts)] - b_->x))));
						if (((close_ > t_->restitutionSpeed) && (X->collide_sep[IDX(k_, CAP_contacts)] > 0.0))) {
							double time_ = ((2.0 * X->collide_sep[IDX(k_, CAP_contacts)]) / ((close_ + sqrt(((close_ * close_) + ((2.0 * g_) * X->collide_sep[IDX(k_, CAP_contacts)]))))));
							if ((time_ < first_)) {
								{
									double t5 = time_;
									double t6 = first_;
									double t7 = close_;
									double t8 = v1_;
									first_ = t5;
									second_ = t6;
									v1_ = t7;
									v2_ = t8;
								}
							} else if ((time_ < second_)) {
								{
									double t9 = time_;
									double t10 = close_;
									second_ = t9;
									v2_ = t10;
								}
							}
						}
					}
					double errorZ_ = (((0.5 * ((g_ + (w2_ * b_->radius)))) * h_) * h_);
					if (((second_ < h_) && ((((second_ - first_)) * dmin(v1_, v2_)) > (2.0 * errorZ_)))) {
						double when_ = (first_ + (errorZ_ / v1_));
						b_->contactCut = when_;
						if ((when_ < split_)) {
							split_ = when_;
						}
					}
				}
			}
		}
	}
	if (fast_) {
		for (int64_t i_1 = 1, e11 = (nb_ - 1); i_1 <= e11; i_1++) {
			Body *a_ = bodies_[IDX(i_1, CAP_bodies)];
			if ((!isnil(a_->sideRadius) && !(a_->stat))) {
				for (int64_t j_ = (i_1 + 1), e12 = nb_; j_ <= e12; j_++) {
					Body *b_1 = bodies_[IDX(j_, CAP_bodies)];
					double speed_ = (X->world_SPD[IDX(i_1, CAP_bodies)] + X->world_SPD[IDX(j_, CAP_bodies)]);
					if (((!isnil(b_1->sideRadius) && !(b_1->stat)) && (speed_ > t_->restitutionSpeed))) {
						double cut_ = world_blockArrival(X, a_, b_1, h_, (speed_ * h_), t_->restitutionSpeed);
						if ((cut_ < h_)) {
							{
								double t14 = dmin(cut_, a_->contactCut);
								double t15 = dmin(cut_, b_1->contactCut);
								a_->contactCut = t14;
								b_1->contactCut = t15;
							}
							split_ = dmin(split_, cut_);
						}
					}
				}
			}
		}
	}
	{
		return split_;
	}
}

// core/world.lua:4213 world.splitStep
static void world_splitStep(Ctx *restrict X, World *w_, WTune *t_, double h_, double g_, Prof *P_) {
	Body **bodies_ = w_->bodies;
	int64_t nb_ = w_->n;
	for (int64_t i_ = 1, e1 = nb_; i_ <= e1; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		double v_ = 0.0;
		if (b_->awake) {
			v_ = ((sqrt((((b_->vx * b_->vx) + (b_->vy * b_->vy)) + (b_->vz * b_->vz))) + (g_ * h_)) + (sqrt((((b_->wx * b_->wx) + (b_->wy * b_->wy)) + (b_->wz * b_->wz))) * b_->radius));
		}
		b_->splitReach = (b_->radius + (v_ * h_));
	}
	int changed_ = 1;
	while (changed_) {
		changed_ = 0;
		for (int64_t i_1 = 1, e2 = nb_; i_1 <= e2; i_1++) {
			Body *a_ = bodies_[IDX(i_1, CAP_bodies)];
			if (!(a_->stat)) {
				for (int64_t j_ = (i_1 + 1), e3 = nb_; j_ <= e3; j_++) {
					Body *b_1 = bodies_[IDX(j_, CAP_bodies)];
					if ((!(b_1->stat) && !same(a_->contactCut, b_1->contactCut))) {
						double d_ = ((a_->splitReach + b_1->splitReach) + t_->margin);
						double x_ = (a_->x - b_1->x);
						double y_ = (a_->y - b_1->y);
						double z_ = (a_->z - b_1->z);
						if (((((x_ * x_) + (y_ * y_)) + (z_ * z_)) < (d_ * d_))) {
							double first_ = dmin(a_->contactCut, b_1->contactCut);
							{
								double t4 = first_;
								double t5 = first_;
								a_->contactCut = t4;
								b_1->contactCut = t5;
								changed_ = 1;
							}
						}
					}
				}
			}
		}
	}
	double start_ = w_->time;
	int64_t awake_ = 0;
	int64_t contacts_ = 0;
	int64_t resumed_ = 0;
	double *cuts_ = X->world_cuts;
	for (int64_t i_2 = alen(cuts_), e6 = 1; i_2 >= e6; i_2--) {
		cuts_[IDX(i_2, CAP_contacts)] = NIL;
	}
	for (int64_t i_3 = 1, e7 = nb_; i_3 <= e7; i_3++) {
		Body *b_2 = bodies_[IDX(i_3, CAP_bodies)];
		if ((b_2->awake && (b_2->isle == (double)(X->world_ISLE)))) {
			int64_t j_1 = 1;
			while ((!isnil(cuts_[IDX(j_1, CAP_contacts)]) && (cuts_[IDX(j_1, CAP_contacts)] < b_2->contactCut))) {
				j_1 = (j_1 + 1);
			}
			if (!same(cuts_[IDX(j_1, CAP_contacts)], b_2->contactCut)) {
				tinsert(cuts_, j_1, b_2->contactCut);
			}
		}
	}
	for (int64_t __ = 1; __ <= CAP_contacts && !isnil(cuts_[__]); __++) {
		double cut_ = cuts_[__];
		X->collide_dt = cut_;
		{
			int64_t t8 = (w_->runs + 1);
			double t9 = start_;
			w_->runs = t8;
			w_->time = t9;
		}
		world_run_4068(X, w_, t_, cut_, w_->runs, P_, cut_);
		{
			int64_t t11 = (awake_ + w_->awakeCount);
			int64_t t12 = (contacts_ + w_->contacts);
			awake_ = t11;
			contacts_ = t12;
		}
		if (same(cut_, h_)) {
			resumed_ = w_->awakeCount;
		}
	}
	for (int64_t __1 = 1; __1 <= CAP_contacts && !isnil(cuts_[__1]); __1++) {
		double cut_1 = cuts_[__1];
		if ((cut_1 < h_)) {
			X->collide_dt = (h_ - cut_1);
			{
				int64_t t13 = (w_->runs + 1);
				double t14 = (start_ + cut_1);
				w_->runs = t13;
				w_->time = t14;
			}
			world_run_4068(X, w_, t_, (h_ - cut_1), w_->runs, P_, cut_1);
			{
				int64_t t16 = (resumed_ + w_->awakeCount);
				int64_t t17 = (contacts_ + w_->contacts);
				resumed_ = t16;
				contacts_ = t17;
			}
		}
	}
	X->collide_dt = h_;
	{
		int64_t t18 = imax(awake_, resumed_);
		int64_t t19 = contacts_;
		double t20 = (start_ + h_);
		w_->awakeCount = t18;
		w_->contacts = t19;
		w_->time = t20;
	}
}

// core/world.lua:4287 world.islandStep
static World *world_islandStep(Ctx *restrict X, World *w_, WTune *t_, Prof *P_) {
	double dt_ = t_->dt;
	double g_ = ({ double t1 = ((w_->law) != NULL ? w_->law->g : NIL); !isnil(t1) ? t1 : t_->g; });
	Body **bodies_ = w_->bodies;
	int64_t nb_ = w_->n;
	if (!((w_->runs) != NILI)) {
		w_->runs = w_->steps;
	}
	X->world_ISLE = (X->world_ISLE + 1);
	double tm_ = t_->margin;
	for (int64_t i_ = 1, e2 = nb_; i_ <= e2; i_++) {
		Body *b_ = bodies_[IDX(i_, CAP_bodies)];
		if (b_->awake) {
			double vx_ = b_->vx;
			double vy_ = b_->vy;
			double vz_ = b_->vz;
			double wx_ = b_->wx;
			double wy_ = b_->wy;
			double wz_ = b_->wz;
			X->world_SPD[IDX(i_, CAP_bodies)] = ((sqrt((((vx_ * vx_) + (vy_ * vy_)) + (vz_ * vz_))) + (g_ * dt_)) + (sqrt((((wx_ * wx_) + (wy_ * wy_)) + (wz_ * wz_))) * b_->radius));
		} else {
			X->world_SPD[IDX(i_, CAP_bodies)] = 0.0;
		}
	}
	int island_ = 0;
	int rest_ = 0;
	double fast_ = 0.0;
	for (int64_t i_1 = 1, e3 = nb_; i_1 <= e3; i_1++) {
		Body *b_1 = bodies_[IDX(i_1, CAP_bodies)];
		if (b_1->awake) {
			int near_ = 0;
			double x_ = b_1->x;
			double y_ = b_1->y;
			double z_ = b_1->z;
			double r_ = b_1->radius;
			double s_ = X->world_SPD[IDX(i_1, CAP_bodies)];
			for (int64_t j_ = 1, e4 = nb_; j_ <= e4; j_++) {
				if ((j_ != i_1)) {
					Body *c_ = bodies_[IDX(j_, CAP_bodies)];
					double dx_ = (x_ - c_->x);
					double dy_ = (y_ - c_->y);
					double dz_ = (z_ - c_->z);
					double reach_ = (((r_ + c_->radius) + tm_) + (((s_ + X->world_SPD[IDX(j_, CAP_bodies)])) * dt_));
					if ((((((dx_ * dx_) + (dy_ * dy_)) + (dz_ * dz_)) < (reach_ * reach_)) && ((!(c_->fixture) || world_nearFixture(X, c_, dx_, dy_, dz_, ((r_ + tm_) + (s_ * dt_))))))) {
						near_ = 1;
						break;
					}
				}
			}
			if (((!(near_) && (t_->groundSub > 0.0)) && (body_lowestZ(X, b_1) <= (tm_ + (s_ * dt_))))) {
				near_ = 1;
			}
			if (near_) {
				b_1->isle = (double)(X->world_ISLE);
				island_ = 1;
				if ((s_ > fast_)) {
					fast_ = s_;
				}
			} else {
				rest_ = 1;
			}
		}
	}
	double t0_ = w_->time;
	int64_t awake_ = 0;
	int64_t contacts_ = 0;
	{
		X->world_ISL = 1;
		X->world_DEADOK = 1;
	}
	if (island_) {
		double n_ = t_->islands;
		double sub_ = t_->islandSub;
		if ((sub_ > 0.0)) {
			int64_t m_ = (int64_t)ceil((fast_ / sub_));
			if (((double)(m_) < n_)) {
				n_ = (double)(m_);
			}
			if ((n_ < 1.0)) {
				n_ = 1.0;
			}
		}
		double h_ = (dt_ / n_);
		X->world_SEL = 1;
		X->collide_dt = h_;
		for (int64_t s_1 = 1, e7 = (int64_t)floor(n_); s_1 <= e7; s_1++) {
			w_->time = (t0_ + ((double)(((s_1 - 1))) * h_));
			if (((((t_->groundSplit > 0.0) || (t_->blockSplit > 0.0))) && (world_boundary(X, bodies_, nb_, h_, g_, t_) < h_))) {
				world_splitStep(X, w_, t_, h_, g_, P_);
			} else {
				w_->runs = (w_->runs + 1);
				world_run_4068(X, w_, t_, h_, w_->runs, P_, NIL);
			}
			if ((w_->awakeCount > awake_)) {
				awake_ = w_->awakeCount;
			}
			contacts_ = (contacts_ + w_->contacts);
		}
	}
	int64_t na_ = awake_;
	if ((rest_ || !(island_))) {
		X->world_SEL = (island_ ? 2 : 0);
		X->collide_dt = dt_;
		w_->runs = (w_->runs + 1);
		w_->time = t0_;
		world_run_4068(X, w_, t_, dt_, w_->runs, P_, NIL);
		na_ = (na_ + w_->awakeCount);
		contacts_ = (contacts_ + w_->contacts);
	}
	{
		X->world_SEL = 0;
		X->world_ISL = 0;
	}
	w_->time = (t0_ + dt_);
	w_->steps = (w_->steps + 1);
	{
		int64_t t12 = na_;
		int64_t t13 = contacts_;
		w_->awakeCount = t12;
		w_->contacts = t13;
	}
	{
		return w_;
	}
}

// core/world.lua:4374 world.step
static World *world_step(Ctx *restrict X, World *w_) {
	WTune *t_ = (&X->world_tune);
	{
		int t1 = (t_->atTouch > 0.0);
		double t2 = t_->restitutionSpeed;
		X->world_AT_ON = t1;
		X->world_RS_IN = t2;
	}
	Prof *P_ = X->world_prof;
	if (X->world_loneFlight) {
		if ((w_->loneEpoch != X->world_epoch)) {
			world_loneRefresh(X, w_);
		}
		Body *b_ = w_->lone;
		if (((b_) != NULL && world_loneStep(X, w_, b_, t_, P_))) {
			if ((t_->islands > 0.0)) {
				b_->runNow = (double)(-(2));
			}
			{
				return w_;
			}
		}
	}
	if ((t_->islands > 0.0)) {
		X->world_WARMP = (t_->islandWarm > 0.0);
		{
			return world_islandStep(X, w_, t_, P_);
		}
	}
	X->collide_dt = t_->dt;
	world_run_4068(X, w_, t_, t_->dt, w_->steps, P_, NIL);
	{
		return w_;
	}
}

// core/world.lua:4396 world.hasAwakeBody
static int world_hasAwakeBody(Ctx *restrict X, World *w_) {
	Body **bodies_ = w_->bodies;
	int64_t h_ = w_->awakeHint;
	if (((((h_) != NILI ? bodies_[IDX(h_, CAP_bodies)] : NULL)) != NULL && bodies_[IDX(h_, CAP_bodies)]->awake)) {
		{
			return 1;
		}
	}
	for (int64_t i_ = 1, e1 = w_->n; i_ <= e1; i_++) {
		if (bodies_[IDX(i_, CAP_bodies)]->awake) {
			w_->awakeHint = i_;
			{
				return 1;
			}
		}
	}
	{
		return 0;
	}
}

// core/world.lua:4414 world.timeLimit
static double world_timeLimit(Ctx *restrict X, World *w_) {
	WTune *t_ = (&X->world_tune);
	double limit_ = t_->maxTime;
	if (((!isnil(((((t_->gravityClock == 1.0) ? w_->law : NULL)) != NULL ? w_->law->g : NIL)) && (w_->law->g > 0.0)) && (w_->law->g < t_->g))) {
		limit_ = (t_->maxTime * sqrt((t_->g / w_->law->g)));
	}
	if ((w_->blast) != NULL) {
		limit_ = (limit_ + w_->blast->t);
	}
	{
		return limit_;
	}
}

static const Fld F_Body[] = {
	{ "index", offsetof(Body, index), 'i' },
	{ "solveGroup", offsetof(Body, solveGroup), 'i' },
	{ "shape", offsetof(Body, shape), 'i' },
	{ "rimN", offsetof(Body, rimN), 'i' },
	{ "id", offsetof(Body, id), 'b' },
	{ "awake", offsetof(Body, awake), 'b' },
	{ "everAwake", offsetof(Body, everAwake), 'b' },
	{ "seated", offsetof(Body, seated), 'b' },
	{ "toppled", offsetof(Body, toppled), 'b' },
	{ "touched", offsetof(Body, touched), 'b' },
	{ "leftPitch", offsetof(Body, leftPitch), 'b' },
	{ "static", offsetof(Body, stat), 'b' },
	{ "fixture", offsetof(Body, fixture), 'b' },
	{ "isle", offsetof(Body, isle), 'n' },
	{ "runNow", offsetof(Body, runNow), 'n' },
	{ "z", offsetof(Body, z), 'n' },
	{ "hz", offsetof(Body, hz), 'n' },
	{ "radius", offsetof(Body, radius), 'n' },
	{ "vx", offsetof(Body, vx), 'n' },
	{ "vy", offsetof(Body, vy), 'n' },
	{ "vz", offsetof(Body, vz), 'n' },
	{ "wx", offsetof(Body, wx), 'n' },
	{ "wy", offsetof(Body, wy), 'n' },
	{ "wz", offsetof(Body, wz), 'n' },
	{ "aeroK", offsetof(Body, aeroK), 'n' },
	{ "Ix", offsetof(Body, Ix), 'n' },
	{ "Iy", offsetof(Body, Iy), 'n' },
	{ "groundImpulse", offsetof(Body, groundImpulse), 'n' },
	{ "plough", offsetof(Body, plough), 'n' },
	{ "qw", offsetof(Body, qw), 'n' },
	{ "qx", offsetof(Body, qx), 'n' },
	{ "qy", offsetof(Body, qy), 'n' },
	{ "qz", offsetof(Body, qz), 'n' },
	{ "r11", offsetof(Body, r11), 'n' },
	{ "r12", offsetof(Body, r12), 'n' },
	{ "r13", offsetof(Body, r13), 'n' },
	{ "r21", offsetof(Body, r21), 'n' },
	{ "r22", offsetof(Body, r22), 'n' },
	{ "r23", offsetof(Body, r23), 'n' },
	{ "r31", offsetof(Body, r31), 'n' },
	{ "r32", offsetof(Body, r32), 'n' },
	{ "r33", offsetof(Body, r33), 'n' },
	{ "iIx", offsetof(Body, iIx), 'n' },
	{ "iIy", offsetof(Body, iIy), 'n' },
	{ "iIz", offsetof(Body, iIz), 'n' },
	{ "i11", offsetof(Body, i11), 'n' },
	{ "i12", offsetof(Body, i12), 'n' },
	{ "i13", offsetof(Body, i13), 'n' },
	{ "i22", offsetof(Body, i22), 'n' },
	{ "i23", offsetof(Body, i23), 'n' },
	{ "i33", offsetof(Body, i33), 'n' },
	{ "dig", offsetof(Body, dig), 'n' },
	{ "toppleT", offsetof(Body, toppleT), 'n' },
	{ "x", offsetof(Body, x), 'n' },
	{ "y", offsetof(Body, y), 'n' },
	{ "sleepTime", offsetof(Body, sleepTime), 'n' },
	{ "dragK", offsetof(Body, dragK), 'n' },
	{ "Iz", offsetof(Body, Iz), 'n' },
	{ "hx", offsetof(Body, hx), 'n' },
	{ "hy", offsetof(Body, hy), 'n' },
	{ "sideRadius", offsetof(Body, sideRadius), 'n' },
	{ "bevel", offsetof(Body, bevel), 'n' },
	{ "rim", offsetof(Body, rim), 'n' },
	{ "ec", offsetof(Body, ec), 'n' },
	{ "rc", offsetof(Body, rc), 'n' },
	{ "hl", offsetof(Body, hl), 'n' },
	{ "r", offsetof(Body, r), 'n' },
	{ "contactCut", offsetof(Body, contactCut), 'n' },
	{ "splitReach", offsetof(Body, splitReach), 'n' },
	{ "dead", offsetof(Body, dead), 'n' },
	{ "deadAt", offsetof(Body, deadAt), 'n' },
	{ "flySpin", offsetof(Body, flySpin), 'n' },
	{ "flyTurn", offsetof(Body, flyTurn), 'n' },
	{ "flyYaw", offsetof(Body, flyYaw), 'n' },
	{ "inRun", offsetof(Body, inRun), 'n' },
	{ "runPrev", offsetof(Body, runPrev), 'n' },
	{ "dtNow", offsetof(Body, dtNow), 'n' },
	{ "dtPrev", offsetof(Body, dtPrev), 'n' },
	{ "gyroX", offsetof(Body, gyroX), 'n' },
	{ "gyroY", offsetof(Body, gyroY), 'n' },
	{ "gyroZ", offsetof(Body, gyroZ), 'n' },
	{ "wokeStep", offsetof(Body, wokeStep), 'n' },
	{ "m", offsetof(Body, m), 'n' },
	{ "cStep", offsetof(Body, cStep), 'n' },
	{ "im", offsetof(Body, im), 'n' },
	{ "impact", offsetof(Body, impact), 'n' },
	{ "bounceStep", offsetof(Body, bounceStep), 'n' },
	{ "seatLo", offsetof(Body, seatLo), 'n' },
	{ "seatHi", offsetof(Body, seatHi), 'n' },
	{ "digStep", offsetof(Body, digStep), 'n' },
	{ "oldAx", offsetof(Body, oldAx), 'n' },
	{ "oldAy", offsetof(Body, oldAy), 'n' },
	{ "oldAz", offsetof(Body, oldAz), 'n' },
	{ "rowStep", offsetof(Body, rowStep), 'n' },
	{ "restStep", offsetof(Body, restStep), 'n' },
	{ "rrStamp", offsetof(Body, rrStamp), 'n' },
	{ "rrImp", offsetof(Body, rrImp), 'n' },
	{ "propStep", offsetof(Body, propStep), 'n' },
	{ "mateStep", offsetof(Body, mateStep), 'n' },
	{ "mateMin", offsetof(Body, mateMin), 'n' },
	{ "touchT", offsetof(Body, touchT), 'n' },
	{ "batonT", offsetof(Body, batonT), 'n' },
	{ "seatS", offsetof(Body, seatS), 'n' },
	{ "seatX", offsetof(Body, seatX), 'n' },
	{ "seatY", offsetof(Body, seatY), 'n' },
	{ "seatZ", offsetof(Body, seatZ), 'n' },
	{ "supportStep", offsetof(Body, supportStep), 'n' },
	{ "endRadius", offsetof(Body, endRadius), 'n' },
	{ "rimDX", offsetof(Body, rimDX), 'n' },
	{ "rimDY", offsetof(Body, rimDY), 'n' },
	{ "rimDZ", offsetof(Body, rimDZ), 'n' },
	{ "rimShift", offsetof(Body, rimShift), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_World[] = {
	{ "n", offsetof(World, n), 'i' },
	{ "steps", offsetof(World, steps), 'i' },
	{ "runs", offsetof(World, runs), 'i' },
	{ "groundSeed", offsetof(World, groundSeed), 'i' },
	{ "contacts", offsetof(World, contacts), 'i' },
	{ "awakeCount", offsetof(World, awakeCount), 'i' },
	{ "bouncePasses", offsetof(World, bouncePasses), 'i' },
	{ "awakeHint", offsetof(World, awakeHint), 'i' },
	{ "loneEpoch", offsetof(World, loneEpoch), 'i' },
	{ "loneStep", offsetof(World, loneStep), 'i' },
	{ "deadLanded", offsetof(World, deadLanded), 'b' },
	{ "pitch", offsetof(World, pitch), 'b' },
	{ "windOn", offsetof(World, windOn), 'b' },
	{ "onContact", offsetof(World, onContact), 'b' },
	{ "onGround", offsetof(World, onGround), 'b' },
	{ "loneTop", offsetof(World, loneTop), 'n' },
	{ "time", offsetof(World, time), 'n' },
	{ "windX", offsetof(World, windX), 'n' },
	{ "windY", offsetof(World, windY), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_Frame[] = {
	{ "x", offsetof(Frame, x), 'n' },
	{ "y", offsetof(Frame, y), 'n' },
	{ "z", offsetof(Frame, z), 'n' },
	{ "i11", offsetof(Frame, i11), 'n' },
	{ "i12", offsetof(Frame, i12), 'n' },
	{ "i13", offsetof(Frame, i13), 'n' },
	{ "i22", offsetof(Frame, i22), 'n' },
	{ "i23", offsetof(Frame, i23), 'n' },
	{ "i33", offsetof(Frame, i33), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_Crown[] = {
	{ "base", offsetof(Crown, base), 'n' },
	{ "groove", offsetof(Crown, groove), 'n' },
	{ "slope", offsetof(Crown, slope), 'n' },
	{ "a", offsetof(Crown, a), 'n' },
	{ "e", offsetof(Crown, e), 'n' },
	{ "h", offsetof(Crown, h), 'n' },
	{ "r", offsetof(Crown, r), 'n' },
	{ "depth", offsetof(Crown, depth), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_Surf[] = {
	{ "impactStiffness", offsetof(Surf, impactStiffness), 'n' },
	{ "biteTime", offsetof(Surf, biteTime), 'n' },
	{ "digTime", offsetof(Surf, digTime), 'n' },
	{ "dustWork", offsetof(Surf, dustWork), 'n' },
	{ "mu", offsetof(Surf, mu), 'n' },
	{ "e", offsetof(Surf, e), 'n' },
	{ "digSpeed", offsetof(Surf, digSpeed), 'n' },
	{ "dig", offsetof(Surf, dig), 'n' },
	{ "digRamp", offsetof(Surf, digRamp), 'n' },
	{ "digLever", offsetof(Surf, digLever), 'n' },
	{ "bite", offsetof(Surf, bite), 'n' },
	{ "seatMu", offsetof(Surf, seatMu), 'n' },
	{ "roll", offsetof(Surf, roll), 'n' },
	{ "boxRoll", offsetof(Surf, boxRoll), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_Tex[] = {
	{ "digVar", offsetof(Tex, digVar), 'n' },
	{ "muVar", offsetof(Tex, muVar), 'n' },
	{ "eVar", offsetof(Tex, eVar), 'n' },
	{ "cell", offsetof(Tex, cell), 'n' },
	{ "bumpSpeed", offsetof(Tex, bumpSpeed), 'n' },
	{ "bump", offsetof(Tex, bump), 'n' },
	{ "footMu", offsetof(Tex, footMu), 'n' },
	{ "footSpeed", offsetof(Tex, footSpeed), 'n' },
	{ "hold", offsetof(Tex, hold), 'n' },
	{ "drag", offsetof(Tex, drag), 'n' },
	{ "grip", offsetof(Tex, grip), 'n' },
	{ "plough", offsetof(Tex, plough), 'n' },
	{ "dragVar", offsetof(Tex, dragVar), 'n' },
	{ "gripSpeed", offsetof(Tex, gripSpeed), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_Law[] = {
	{ "g", offsetof(Law, g), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_Blast[] = {
	{ "t", offsetof(Blast, t), 'n' },
	{ "x", offsetof(Blast, x), 'n' },
	{ "y", offsetof(Blast, y), 'n' },
	{ "r", offsetof(Blast, r), 'n' },
	{ "push", offsetof(Blast, push), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_WTune[] = {
	{ "gyro", offsetof(WTune, gyro), 'b' },
	{ "atTouch", offsetof(WTune, atTouch), 'n' },
	{ "restitutionSpeed", offsetof(WTune, restitutionSpeed), 'n' },
	{ "islands", offsetof(WTune, islands), 'n' },
	{ "islandWarm", offsetof(WTune, islandWarm), 'n' },
	{ "dt", offsetof(WTune, dt), 'n' },
	{ "maxTime", offsetof(WTune, maxTime), 'n' },
	{ "gravityClock", offsetof(WTune, gravityClock), 'n' },
	{ "g", offsetof(WTune, g), 'n' },
	{ "margin", offsetof(WTune, margin), 'n' },
	{ "groundSub", offsetof(WTune, groundSub), 'n' },
	{ "freeTurn", offsetof(WTune, freeTurn), 'n' },
	{ "flightTurns", offsetof(WTune, flightTurns), 'n' },
	{ "toppleDeg", offsetof(WTune, toppleDeg), 'n' },
	{ "pitchHalfWidth", offsetof(WTune, pitchHalfWidth), 'n' },
	{ "pitchLength", offsetof(WTune, pitchLength), 'n' },
	{ "outMargin", offsetof(WTune, outMargin), 'n' },
	{ "islandSub", offsetof(WTune, islandSub), 'n' },
	{ "groundSplit", offsetof(WTune, groundSplit), 'n' },
	{ "blockSplit", offsetof(WTune, blockSplit), 'n' },
	{ "supportPatch", offsetof(WTune, supportPatch), 'n' },
	{ "airSplit", offsetof(WTune, airSplit), 'n' },
	{ "releaseDig", offsetof(WTune, releaseDig), 'n' },
	{ "deadLanding", offsetof(WTune, deadLanding), 'n' },
	{ "deadHold", offsetof(WTune, deadHold), 'n' },
	{ "deadFlat", offsetof(WTune, deadFlat), 'n' },
	{ "deadRoll", offsetof(WTune, deadRoll), 'n' },
	{ "contactMomentum", offsetof(WTune, contactMomentum), 'n' },
	{ "wakeLin", offsetof(WTune, wakeLin), 'n' },
	{ "wakeAng", offsetof(WTune, wakeAng), 'n' },
	{ "contactOnPressure", offsetof(WTune, contactOnPressure), 'n' },
	{ "supportDrag", offsetof(WTune, supportDrag), 'n' },
	{ "slop", offsetof(WTune, slop), 'n' },
	{ "pushRate", offsetof(WTune, pushRate), 'n' },
	{ "maxPush", offsetof(WTune, maxPush), 'n' },
	{ "warm", offsetof(WTune, warm), 'n' },
	{ "pairMu", offsetof(WTune, pairMu), 'n' },
	{ "pairE", offsetof(WTune, pairE), 'n' },
	{ "warmClosing", offsetof(WTune, warmClosing), 'n' },
	{ "blockPatch", offsetof(WTune, blockPatch), 'n' },
	{ "coupledDig", offsetof(WTune, coupledDig), 'n' },
	{ "contactFrame", offsetof(WTune, contactFrame), 'n' },
	{ "contactIterations", offsetof(WTune, contactIterations), 'n' },
	{ "iterations", offsetof(WTune, iterations), 'n' },
	{ "relaxIterations", offsetof(WTune, relaxIterations), 'n' },
	{ "restitutionTol", offsetof(WTune, restitutionTol), 'n' },
	{ "restitutionIterations", offsetof(WTune, restitutionIterations), 'n' },
	{ "restitutionMaxIterations", offsetof(WTune, restitutionMaxIterations), 'n' },
	{ "deadNoseMin", offsetof(WTune, deadNoseMin), 'n' },
	{ "deadNoseMax", offsetof(WTune, deadNoseMax), 'n' },
	{ "deadSpinMin", offsetof(WTune, deadSpinMin), 'n' },
	{ "deadTurnMax", offsetof(WTune, deadTurnMax), 'n' },
	{ "deadYawMax", offsetof(WTune, deadYawMax), 'n' },
	{ "deadSpin", offsetof(WTune, deadSpin), 'n' },
	{ "deadRun", offsetof(WTune, deadRun), 'n' },
	{ "supportGraph", offsetof(WTune, supportGraph), 'n' },
	{ "sleepLin", offsetof(WTune, sleepLin), 'n' },
	{ "sleepAng", offsetof(WTune, sleepAng), 'n' },
	{ "sleepTime", offsetof(WTune, sleepTime), 'n' },
	{ "batonTurnHold", offsetof(WTune, batonTurnHold), 'n' },
	{ "kubbSpinHold", offsetof(WTune, kubbSpinHold), 'n' },
	{ "pairRoll", offsetof(WTune, pairRoll), 'n' },
	{ "seatSlide", offsetof(WTune, seatSlide), 'n' },
	{ "seatLift", offsetof(WTune, seatLift), 'n' },
	{ "flatTol", offsetof(WTune, flatTol), 'n' },
	{ "pairDisk", offsetof(WTune, pairDisk), 'n' },
	{ "groundDisk", offsetof(WTune, groundDisk), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_BTune[] = {
	{ "rounded", offsetof(BTune, rounded), 'n' },
	{ "recoverContact", offsetof(BTune, recoverContact), 'n' },
	{ "rimExact", offsetof(BTune, rimExact), 'n' },
	{ NULL, 0, 0 }
};
static const Fld F_CTune[] = {
	{ "batonRound", offsetof(CTune, batonRound), 'n' },
	{ "prismSweep", offsetof(CTune, prismSweep), 'n' },
	{ NULL, 0, 0 }
};
