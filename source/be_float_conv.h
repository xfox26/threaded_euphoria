#ifndef BE_FLOAT_CONV_H_
#define BE_FLOAT_CONV_H_

/*
 * Portable, bit-exact floating-point format conversions between:
 *   - x87 80-bit extended (little-endian, 10 bytes: 64-bit explicit mantissa, 15-bit exp + sign)
 *   - IEEE 754 binary128 (little-endian, 16 bytes: 112-bit implicit mantissa, 15-bit exp + sign)
 *   - IEEE 754 binary64 (double, 8 bytes)
 *
 * Used by be_decompress.c (F10B/F16B IL tags) and be_machine.c (atom_to_float80/float_to_atom)
 * so that non-x87 platforms (especially linux-arm64 / binary128 and linux-arm / binary64)
 * never perform partial memcpy into an uninitialized long double or OOB union reads.
 */

#include <float.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

static inline uint64_t eu_fc_read_le64(const unsigned char *p)
{
	uint64_t v;
	memcpy(&v, p, sizeof(v));
	return v;
}

static inline uint16_t eu_fc_read_le16(const unsigned char *p)
{
	uint16_t v;
	memcpy(&v, p, sizeof(v));
	return v;
}

static inline void eu_fc_write_le64(unsigned char *p, uint64_t v)
{
	memcpy(p, &v, sizeof(v));
}

static inline void eu_fc_write_le16(unsigned char *p, uint16_t v)
{
	memcpy(p, &v, sizeof(v));
}

/* Convert x87 80-bit extended (10 bytes LE) -> IEEE 754 binary128 (16 bytes LE). Lossless. */
static inline void eu_f80_to_f128_bytes(const unsigned char in[10], unsigned char out[16])
{
	uint64_t m = eu_fc_read_le64(in);
	uint16_t es = eu_fc_read_le16(in + 8);
	uint64_t sign = (uint64_t)(es >> 15);
	int32_t exp = (int32_t)(es & 0x7FFFU);
	uint64_t hi = 0;
	uint64_t lo = 0;

	if (exp == 0x7FFF) {
		uint64_t frac63 = m & 0x7FFFFFFFFFFFFFFFULL;
		hi = (sign << 63) | (0x7FFFULL << 48);
		if (frac63 != 0) {
			/* Quiet NaN preserving payload bits */
			hi |= (1ULL << 47) | (frac63 >> 15);
			lo = frac63 << 49;
		}
	} else if (exp == 0) {
		if (m == 0) {
			hi = sign << 63;
			lo = 0;
		} else {
			/* x87 subnormal/pseudo-denormal: value = (-1)^s * m * 2^(-16382 - 63)
			 * binary128 subnormal: value = (-1)^s * f * 2^(-16382 - 112)
			 * Exact shift left by 49 bits (handle bit 63 set = pseudo-denormal -> normal exp=1) */
			uint64_t frac = m & 0x7FFFFFFFFFFFFFFFULL;
			if (m & 0x8000000000000000ULL) {
				hi = (sign << 63) | (1ULL << 48) | (frac >> 15);
				lo = frac << 49;
			} else {
				hi = (sign << 63) | (m >> 15);
				lo = m << 49;
			}
		}
	} else {
		/* Normal (or unnormal): normalize explicit integer bit 63 */
		if (m == 0) {
			hi = sign << 63;
			lo = 0;
		} else {
			while ((m & 0x8000000000000000ULL) == 0 && exp > 0) {
				m <<= 1;
				exp--;
			}
			if (exp <= 0) {
				/* Shift into binary128 subnormal */
				hi = (sign << 63) | (m >> 15);
				lo = m << 49;
			} else {
				uint64_t frac63 = m & 0x7FFFFFFFFFFFFFFFULL;
				hi = (sign << 63) | ((uint64_t)exp << 48) | (frac63 >> 15);
				lo = frac63 << 49;
			}
		}
	}

	eu_fc_write_le64(out, lo);
	eu_fc_write_le64(out + 8, hi);
}

/* Convert IEEE 754 binary128 (16 bytes LE) -> x87 80-bit extended (10 bytes LE). Round-to-nearest-even. */
static inline void eu_f128_to_f80_bytes(const unsigned char in[16], unsigned char out[10])
{
	uint64_t lo = eu_fc_read_le64(in);
	uint64_t hi = eu_fc_read_le64(in + 8);
	uint16_t sign = (uint16_t)(hi >> 63);
	int32_t exp = (int32_t)((hi >> 48) & 0x7FFFULL);
	uint64_t hi_frac = hi & 0x0000FFFFFFFFFFFFULL;
	uint64_t m = 0;
	uint16_t es = 0;

	if (exp == 0x7FFF) {
		es = (uint16_t)((sign << 15) | 0x7FFFU);
		if (hi_frac == 0 && lo == 0) {
			m = 0x8000000000000000ULL; /* infinity */
		} else {
			/* Quiet NaN preserving payload */
			m = 0xC000000000000000ULL | (hi_frac << 15) | (lo >> 49);
		}
	} else if (exp == 0) {
		if (hi_frac == 0 && lo == 0) {
			es = (uint16_t)(sign << 15);
			m = 0;
		} else {
			/* Subnormal: round 112-bit fraction right by 49 bits */
			uint64_t frac63 = (hi_frac << 15) | (lo >> 49);
			uint64_t rem = lo & ((1ULL << 49) - 1ULL);
			uint64_t half = 1ULL << 48;
			if (rem > half || (rem == half && (frac63 & 1ULL))) {
				frac63++;
			}
			if (frac63 & 0x8000000000000000ULL) {
				es = (uint16_t)((sign << 15) | 1U);
			} else {
				es = (uint16_t)(sign << 15);
			}
			m = frac63;
		}
	} else {
		uint64_t frac63 = (hi_frac << 15) | (lo >> 49);
		uint64_t rem = lo & ((1ULL << 49) - 1ULL);
		uint64_t half = 1ULL << 48;
		if (rem > half || (rem == half && (frac63 & 1ULL))) {
			frac63++;
			if (frac63 & 0x8000000000000000ULL) {
				frac63 = 0;
				exp++;
			}
		}
		if (exp >= 0x7FFF) {
			es = (uint16_t)((sign << 15) | 0x7FFFU);
			m = 0x8000000000000000ULL; /* overflow to infinity */
		} else {
			es = (uint16_t)((sign << 15) | (uint16_t)exp);
			m = 0x8000000000000000ULL | frac63;
		}
	}

	eu_fc_write_le64(out, m);
	eu_fc_write_le16(out + 8, es);
}

/* Convert x87 80-bit extended (10 bytes LE) -> IEEE 754 double (64-bit). */
static inline double eu_f80_to_f64(const unsigned char in[10])
{
	uint64_t m = eu_fc_read_le64(in);
	uint16_t es = eu_fc_read_le16(in + 8);
	uint64_t sign = (uint64_t)(es >> 15);
	int32_t exp80 = (int32_t)(es & 0x7FFFU);
	uint64_t bits = 0;
	double out;

	if (exp80 == 0x7FFF) {
		uint64_t frac63 = m & 0x7FFFFFFFFFFFFFFFULL;
		bits = (sign << 63) | (0x7FFULL << 52);
		if (frac63 != 0) {
			bits |= (1ULL << 51) | (frac63 >> 11);
		}
	} else if (m == 0) {
		bits = sign << 63;
	} else {
		/* Normalize if subnormal/unnormal */
		if (exp80 == 0) {
			exp80 = 1;
		}
		while ((m & 0x8000000000000000ULL) == 0 && exp80 > -1075) {
			m <<= 1;
			exp80--;
		}
		int32_t exp64 = (exp80 - 0x3FFF) + 0x3FF;
		if (exp64 >= 0x7FF) {
			bits = (sign << 63) | (0x7FFULL << 52); /* infinity */
		} else if (exp64 > 0) {
			uint64_t frac63 = m & 0x7FFFFFFFFFFFFFFFULL;
			uint64_t frac52 = frac63 >> 11;
			uint64_t rem = frac63 & 0x7FFULL;
			if (rem > 0x400ULL || (rem == 0x400ULL && (frac52 & 1ULL))) {
				frac52++;
				if (frac52 & (1ULL << 52)) {
					frac52 = 0;
					exp64++;
				}
			}
			if (exp64 >= 0x7FF) {
				bits = (sign << 63) | (0x7FFULL << 52);
			} else {
				bits = (sign << 63) | ((uint64_t)exp64 << 52) | frac52;
			}
		} else {
			/* Subnormal or underflow to zero */
			int32_t shift = 12 - exp64; /* total right shift from 64-bit m */
			if (shift >= 64) {
				bits = sign << 63;
			} else if (shift == 63) {
				uint64_t frac52 = (m > 0x8000000000000000ULL) ? 1ULL : 0ULL;
				bits = (sign << 63) | frac52;
			} else {
				uint64_t frac52 = m >> shift;
				uint64_t rem = m & ((1ULL << shift) - 1ULL);
				uint64_t half = 1ULL << (shift - 1);
				if (rem > half || (rem == half && (frac52 & 1ULL))) {
					frac52++;
				}
				bits = (sign << 63) | frac52;
			}
		}
	}

	memcpy(&out, &bits, sizeof(out));
	return out;
}

/* Convert IEEE 754 double (64-bit) -> x87 80-bit extended (10 bytes LE). Lossless. */
static inline void eu_f64_to_f80_bytes(double d, unsigned char out[10])
{
	uint64_t bits;
	memcpy(&bits, &d, sizeof(bits));
	uint16_t sign = (uint16_t)(bits >> 63);
	int32_t exp64 = (int32_t)((bits >> 52) & 0x7FFULL);
	uint64_t frac52 = bits & 0x000FFFFFFFFFFFFFULL;
	uint64_t m = 0;
	uint16_t es = 0;

	if (exp64 == 0x7FF) {
		es = (uint16_t)((sign << 15) | 0x7FFFU);
		if (frac52 == 0) {
			m = 0x8000000000000000ULL;
		} else {
			m = 0xC000000000000000ULL | (frac52 << 11);
		}
	} else if (exp64 == 0) {
		if (frac52 == 0) {
			es = (uint16_t)(sign << 15);
			m = 0;
		} else {
			int32_t exp80 = (1 - 0x3FF) + 0x3FFF;
			uint64_t sig = frac52;
			while ((sig & (1ULL << 52)) == 0) {
				sig <<= 1;
				exp80--;
			}
			es = (uint16_t)((sign << 15) | (uint16_t)exp80);
			m = sig << 11;
		}
	} else {
		int32_t exp80 = (exp64 - 0x3FF) + 0x3FFF;
		es = (uint16_t)((sign << 15) | (uint16_t)exp80);
		m = 0x8000000000000000ULL | (frac52 << 11);
	}

	eu_fc_write_le64(out, m);
	eu_fc_write_le16(out + 8, es);
}

/* Convert x87 80-bit extended (10 bytes LE) -> native long double. */
static inline long double eu_f80_bytes_to_ld(const unsigned char in[10])
{
#if LDBL_MANT_DIG == 64
	long double ld = 0.0L;
	memcpy(&ld, in, 10);
	return ld;
#elif LDBL_MANT_DIG == 113 && defined(__SIZEOF_LONG_DOUBLE__) && (__SIZEOF_LONG_DOUBLE__ == 16)
	unsigned char b16[16];
	long double ld = 0.0L;
	eu_f80_to_f128_bytes(in, b16);
	memcpy(&ld, b16, 16);
	return ld;
#else
	return (long double)eu_f80_to_f64(in);
#endif
}

/* Convert native long double -> x87 80-bit extended (10 bytes LE). */
static inline void eu_ld_to_f80_bytes(long double ld, unsigned char out[10])
{
#if LDBL_MANT_DIG == 64
	memcpy(out, &ld, 10);
#elif LDBL_MANT_DIG == 113 && defined(__SIZEOF_LONG_DOUBLE__) && (__SIZEOF_LONG_DOUBLE__ == 16)
	unsigned char b16[16];
	memcpy(b16, &ld, 16);
	eu_f128_to_f80_bytes(b16, out);
#else
	eu_f64_to_f80_bytes((double)ld, out);
#endif
}

/* Convert IEEE 754 binary128 (16 bytes LE) -> native long double. */
static inline long double eu_f128_bytes_to_ld(const unsigned char in[16])
{
#if LDBL_MANT_DIG == 113 && defined(__SIZEOF_LONG_DOUBLE__) && (__SIZEOF_LONG_DOUBLE__ == 16)
	long double ld = 0.0L;
	memcpy(&ld, in, 16);
	return ld;
#else
	unsigned char b10[10];
	eu_f128_to_f80_bytes(in, b10);
	return eu_f80_bytes_to_ld(b10);
#endif
}

#endif /* BE_FLOAT_CONV_H_ */
