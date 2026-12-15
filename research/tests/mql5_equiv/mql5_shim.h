// Minimal C++ stand-ins for the MQL5 built-ins used by the registry modules
// (src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Include/TickScalperModules). Only
// used by the Python<->MQL5 equivalence test; never part of the EA.
#pragma once
#include <cmath>
typedef unsigned long ulong;
typedef unsigned int uint;
inline double MathAbs(double x) { return std::fabs(x); }
inline double MathMax(double a, double b) { return a > b ? a : b; }
inline double MathMin(double a, double b) { return a < b ? a : b; }
inline double MathSqrt(double x) { return std::sqrt(x); }
inline double MathFloor(double x) { return std::floor(x); }
inline double MathMod(double a, double b) { return std::fmod(a, b); }
inline bool MathIsValidNumber(double x) { return std::isfinite(x); }
