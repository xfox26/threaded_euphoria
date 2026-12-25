/*
 * Compatibility shim for linking prebuilt Euphoria 4.1/4.2 single-thread
 * Linux runtime archives (OldBin/linux-x86|linux-x64/bin/eu.a) against
 * glibc 2.31+ where __*_finite libm aliases were removed.
 */
#include <math.h>

double __log_finite(double x) {
	return log(x);
}

double __pow_finite(double x, double y) {
	return pow(x, y);
}

long double __powl_finite(long double x, long double y) {
	return powl(x, y);
}
