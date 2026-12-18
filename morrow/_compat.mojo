"""Standard-library compatibility across supported compiler versions."""

# Dict imports Hasher on both sides of the std.hashlib to std.hash rename.
from std.collections.dict import Hasher

# Int.MIN/MAX became Int.min/max in 1.3. Clear the sign bit at compile time.
comptime INT_MAX = Int(~UInt(0) >> 1)
comptime INT_MIN = ~INT_MAX
