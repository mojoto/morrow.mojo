"""Standard-library imports shared by the supported compiler versions."""

# std.hashlib became std.hash in 1.2. Dict imports the same Hasher trait
# on all three compilers, so no build flags or generated sources are needed.
from std.collections.dict import Hasher
