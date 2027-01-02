--****
-- # Math Constants
--
-- Common mathematical constants, conversion factors, and IEEE-754 infinities.
-- Re-exported automatically when you include `std/math.e`.
--
-- - **Namespace:** `mathcons`
-- - **Include:** `include std/mathcons.e`
-- - **Thread-Safety:** Thread-safe (immutable constants)
--
-- > [!NOTE]
-- > Constant precision depends on the platform's `eudouble` representation:
-- > 64-bit builds use C `long double` (80-bit x87 extended precision on x86-64,
-- > or `binary128` on `linux-arm64`), whereas 32-bit builds use 64-bit IEEE-754
-- > `double`. Values are rounded to the target hardware precision at compile/load time.

namespace mathcons

constant M_INFINITY = 102

--****
-- ## Constants

public constant
--**
-- Ratio of a circle's circumference to its diameter (`C / D`).
	PI        = 3.14159_26535_89793_23846,
--**
-- Quarter of `PI` (`PI / 4`).
	QUARTPI   = 0.78539_81633_97448_30962,
--**
-- Half of `PI` (`PI / 2`).
	HALFPI    = 1.57079_63267_94896_61923,
--**
-- Two times `PI` (`2 * PI`, also known as tau).
	TWOPI     = 6.28318_53071_79586_47692,
--**
-- `PI` squared (`PI * PI`).
	PISQR     = 9.86960_44010_89358_61883,
--**
-- Inverse square root of `2 * PI`: `1 / sqrt(2 * PI)`.
	INVSQ2PI  = 0.39894_22804_01433_67794,
--**
-- Golden Ratio (`phi = (1 + sqrt(5)) / 2`).
	PHI       = 1.61803_39887_49894_84820,
--**
-- Euler's number (`e`), the base of the natural logarithm.
	E            = 2.71828_18284_59045_23536,
--**
-- Natural logarithm of 2 (`ln(2)`).
	LN2       = 0.69314_71805_59945_30941,
--**
-- Reciprocal of `LN2` (`1 / ln(2)`).
	INVLN2    = 1.44269_50408_88963_40736,
--**
-- Natural logarithm of 10 (`ln(10)`).
	LN10      = 2.30258_50929_94045_68401,
--**
-- Reciprocal of `LN10` (`1 / ln(10)`).
	INVLN10   = 0.43429_44819_03251_82765,
--**
-- Square root of 2 (`sqrt(2)`).
	SQRT2     = 1.41421_35623_73095_04880,
--**
-- Half the square root of 2 (`sqrt(2) / 2`).
	HALFSQRT2 = 0.70710_67811_86547_52440,
--**
-- Square root of 3 (`sqrt(3)`).
	SQRT3     = 1.73205_08075_68877_29353,
--**
-- Conversion factor from degrees to radians (`PI / 180`).
	DEGREES_TO_RADIANS  = 0.01745_32925_19943_29576,
--**
-- Conversion factor from radians to degrees (`180 / PI`).
	RADIANS_TO_DEGREES   = 57.29577_95130_82320_90712,
--**
-- Euler-Mascheroni constant (`gamma`).
	EULER_GAMMA  = 0.57721_56649_01532_86061,
--**
-- Square root of Euler's number (`sqrt(e)`).
	SQRTE        = 1.64872_12707_00128_14684,
	$
	
ifdef EU4_0 then
	public constant
--**
-- Positive infinity (`+inf`).
		PINF     = 1E308 * 1000
elsedef
	public constant
--**
-- Positive infinity (`+inf`).
		PINF     = machine_func( M_INFINITY, {})
end ifdef

public constant
--**
-- Negative infinity (`-inf`).
		MINF     = - PINF,
--**
-- Square root of 5 (`sqrt(5)`).
		SQRT5 = 2.23606_79774_99789_69641

