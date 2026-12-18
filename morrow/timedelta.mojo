"""TimeDelta, a duration normalized to days, seconds and microseconds."""

from std.format import Writable, Writer

from ._compat import Hasher, INT_MAX
from ._text import is_digit, pad


comptime SECONDS_OF_DAY = 24 * 3600


struct TimeDelta(
    Comparable,
    Copyable,
    Equatable,
    Hashable,
    ImplicitlyCopyable,
    Movable,
    Writable,
):
    """
    Represents a duration of time.
    """

    var days: Int
    var seconds: Int
    var microseconds: Int

    def __init__(
        out self,
        days: Int = 0,
        seconds: Int = 0,
        microseconds: Int = 0,
        milliseconds: Int = 0,
        minutes: Int = 0,
        hours: Int = 0,
        weeks: Int = 0,
    ):
        """
        Initialize a TimeDelta object.
        """
        self.days = 0
        self.seconds = 0
        self.microseconds = 0

        var days_ = days
        var seconds_ = seconds
        var microseconds_ = microseconds

        # Normalize everything to days, seconds, microseconds.
        days_ += weeks * 7
        seconds_ += minutes * 60 + hours * 3600
        microseconds_ += milliseconds * 1000

        self.days = days_
        days_ = seconds_ // SECONDS_OF_DAY
        seconds_ = seconds_ % SECONDS_OF_DAY
        self.days += days_
        self.seconds += seconds_

        seconds_ = microseconds_ // 1000000
        microseconds_ = microseconds_ % 1000000
        days_ = seconds_ // SECONDS_OF_DAY
        seconds_ = seconds_ % SECONDS_OF_DAY
        self.days += days_
        self.seconds += seconds_

        seconds_ = microseconds_ // 1000000
        self.microseconds = microseconds_ % 1000000
        self.seconds += seconds_
        days_ = self.seconds // SECONDS_OF_DAY
        self.seconds = self.seconds % SECONDS_OF_DAY
        self.days += days_

    def __init__(out self, *, copy: Self):
        """
        Copy constructor for TimeDelta.
        """
        self.days = copy.days
        self.seconds = copy.seconds
        self.microseconds = copy.microseconds

    def __str__(self) -> String:
        return self.to_string()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.to_string())

    def to_string(self) -> String:
        var mm = self.seconds // 60
        var ss = self.seconds % 60
        var hh = mm // 60
        mm = mm % 60
        var result = String("")
        if self.days != 0:
            if abs(self.days) != 1:
                result += String(self.days) + " days, "
            else:
                result += String(self.days) + " day, "

        result += String(hh) + ":" + pad(mm, 2) + ":" + pad(ss, 2)
        if self.microseconds != 0:
            result += "." + pad(self.microseconds, 6)
        return result

    @staticmethod
    def fromisoformat(text: String) raises -> Self:
        """Parse a signed fixed duration (weeks or days and time, up to 6 decimals)."""
        var n = text.byte_length()
        var negative = text.startswith("-")
        var pos = Int(negative or text.startswith("+"))
        if pos >= n or Int(text.as_bytes()[pos]) != ord("P"):
            raise Error("expected ISO duration beginning with P")
        pos += 1
        var result = Self()
        var in_time = False
        var last = 0
        while pos < n:
            if Int(text.as_bytes()[pos]) == ord("T"):
                if in_time or pos + 1 == n:
                    raise Error("invalid duration time separator")
                in_time = True
                pos += 1
            var start = pos
            var value = 0
            while pos < n and is_digit(Int(text.as_bytes()[pos])):
                var digit = Int(text.as_bytes()[pos]) - ord("0")
                if value > (INT_MAX - digit) // 10:
                    raise Error("duration field too large")
                value = value * 10 + digit
                pos += 1
            if pos == start or pos == n:
                raise Error("missing ISO duration field or unit")
            var fraction = 0
            var c = Int(text.as_bytes()[pos])
            if c == ord(".") or c == ord(","):
                pos += 1
                var digits = pos
                while pos < n and is_digit(Int(text.as_bytes()[pos])):
                    if pos - digits >= 6:
                        raise Error("duration exceeds microsecond precision")
                    fraction = (
                        fraction * 10 + Int(text.as_bytes()[pos]) - ord("0")
                    )
                    pos += 1
                if (
                    digits == pos
                    or pos == n
                    or Int(text.as_bytes()[pos]) != ord("S")
                ):
                    raise Error("expected fractional seconds")
                for _ in range(6 - (pos - digits)):
                    fraction *= 10
                c = ord("S")
            pos += 1
            if not in_time and c == ord("W") and last == 0 and pos == n:
                if value > INT_MAX // 7:
                    raise Error("duration weeks too large")
                result = Self(weeks=value)
                last = 1
            elif not in_time and c == ord("D") and last == 0:
                result = Self(days=value)
                last = 1
            elif in_time and (c == ord("H") or c == ord("M") or c == ord("S")):
                var order = 2 if c == ord("H") else 3 if c == ord("M") else 4
                if order <= last:
                    raise Error("duplicate or unordered duration field")
                last = order
                var scale = 3600 if order == 2 else 60 if order == 3 else 1
                if value > INT_MAX // scale:
                    raise Error("duration time too large")
                var part = Self(seconds=value * scale, microseconds=fraction)
                if result.days > INT_MAX - part.days - Int(
                    result.seconds + part.seconds >= SECONDS_OF_DAY
                ):
                    raise Error("duration days too large")
                result = result + part
            else:
                raise Error("expected fixed ISO duration units W, D, H, M or S")
        if last == 0:
            raise Error("empty ISO duration")
        return -result if negative else result

    def isoformat(self) raises -> String:
        """Canonical signed duration, with weeks normalized to days."""
        var value = self.__abs__()
        var text = String("-P" if self.days < 0 else "P")
        if value.days:
            text += String(value.days) + "D"
        if value.seconds or value.microseconds or not value.days:
            text += "T"
            if value.seconds >= 3600:
                text += String(value.seconds // 3600) + "H"
            if value.seconds // 60 % 60:
                text += String(value.seconds // 60 % 60) + "M"
            if value.seconds % 60 or value.microseconds or not value.seconds:
                text += String(value.seconds % 60)
                if value.microseconds:
                    text += "." + pad(value.microseconds, 6)
                text += "S"
        return text

    def total_seconds(self) -> Float64:
        """
        Calculate the total number of seconds in the TimeDelta.
        """
        return (
            Float64(
                (self.days * 86400 + self.seconds) * 10**6 + self.microseconds
            )
            / 1000000.0
        )

    @always_inline
    def __add__(self, other: Self) -> Self:
        """
        Add two TimeDelta objects.
        """
        return Self(
            self.days + other.days,
            self.seconds + other.seconds,
            self.microseconds + other.microseconds,
        )

    def __radd__(self, other: Self) -> Self:
        """
        Reverse add operation for TimeDelta.
        """
        return self.__add__(other)

    def __sub__(self, other: Self) -> Self:
        """
        Subtract one TimeDelta from another.
        """
        return Self(
            self.days - other.days,
            self.seconds - other.seconds,
            self.microseconds - other.microseconds,
        )

    def __rsub__(self, other: Self) -> Self:
        """
        Reverse subtract operation for TimeDelta.
        """
        return Self(
            other.days - self.days,
            other.seconds - self.seconds,
            other.microseconds - self.microseconds,
        )

    def __neg__(self) -> Self:
        """
        Negate the TimeDelta.
        """
        return Self(-self.days, -self.seconds, -self.microseconds)

    def __pos__(self) -> Self:
        """
        Return a positive TimeDelta (self).
        """
        return self

    def __abs__(self) -> Self:
        """
        Return the absolute value of the TimeDelta.
        """
        if self.days < 0:
            return -self
        else:
            return self

    @always_inline
    def __mul__(self, other: Int) -> Self:
        """
        Multiply the TimeDelta by an integer.
        """
        return Self(
            self.days * other,
            self.seconds * other,
            self.microseconds * other,
        )

    def __rmul__(self, other: Int) -> Self:
        """
        Reverse multiply operation for TimeDelta.
        """
        return self.__mul__(other)

    def _to_microseconds(self) -> Int:
        """
        Convert the TimeDelta to microseconds.
        """
        return (
            self.days * SECONDS_OF_DAY + self.seconds
        ) * 1000000 + self.microseconds

    def __mul__(self, other: Float64) -> Self:
        """
        Multiply by a float, rounding to the nearest microsecond (ties to even).
        """
        return Self(
            0, 0, _round_half_even(Float64(self._to_microseconds()) * other)
        )

    def __rmul__(self, other: Float64) -> Self:
        return self.__mul__(other)

    def __truediv__(self, other: Self) raises -> Float64:
        """
        Return the ratio of two durations.
        """
        var divisor = other._to_microseconds()
        if divisor == 0:
            raise Error("division by zero duration")
        return Float64(self._to_microseconds()) / Float64(divisor)

    def __truediv__(self, other: Int) raises -> Self:
        """
        Divide by an integer, rounding to the nearest microsecond (ties to even).
        """
        if other == 0:
            raise Error("division by zero")
        var numerator = self._to_microseconds()
        var denominator = other
        if denominator < 0:
            numerator = -numerator
            denominator = -denominator
        var quotient = numerator // denominator
        var remainder = numerator - quotient * denominator
        if remainder * 2 > denominator or (
            remainder * 2 == denominator and quotient % 2 != 0
        ):
            quotient += 1
        return Self(0, 0, quotient)

    def __truediv__(self, other: Float64) raises -> Self:
        """
        Divide by a float, rounding to the nearest microsecond (ties to even).
        """
        if other == 0:
            raise Error("division by zero")
        return Self(
            0, 0, _round_half_even(Float64(self._to_microseconds()) / other)
        )

    def __floordiv__(self, other: Self) raises -> Int:
        """
        Return how many whole `other` durations fit, rounding toward negative infinity.
        """
        var divisor = other._to_microseconds()
        if divisor == 0:
            raise Error("division by zero duration")
        return self._to_microseconds() // divisor

    def __floordiv__(self, other: Int) raises -> Self:
        """
        Divide by an integer, rounding toward negative infinity.
        """
        if other == 0:
            raise Error("division by zero")
        return Self(0, 0, self._to_microseconds() // other)

    def divmod(self, other: Self) raises -> Tuple[Int, Self]:
        """
        Return floor quotient and remainder, as Python's divmod.
        """
        var divisor = other._to_microseconds()
        if divisor == 0:
            raise Error("division by zero duration")
        var value = self._to_microseconds()
        return (value // divisor, Self(0, 0, value % divisor))

    def __hash__[H: Hasher](self, mut hasher: H):
        self._to_microseconds().__hash__(hasher)

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def __mod__(self, other: Self) -> Self:
        """
        Calculate the remainder of dividing this TimeDelta by another.
        """
        var r = self._to_microseconds() % other._to_microseconds()
        return Self(0, 0, r)

    def __eq__(self, other: Self) -> Bool:
        """
        Check if two TimeDelta objects are equal.
        """
        return (
            self.days == other.days
            and self.seconds == other.seconds
            and self.microseconds == other.microseconds
        )

    @always_inline
    def __le__(self, other: Self) -> Bool:
        """
        Check if this TimeDelta is less than or equal to another.
        """
        if self.days < other.days:
            return True
        elif self.days == other.days:
            if self.seconds < other.seconds:
                return True
            elif (
                self.seconds == other.seconds
                and self.microseconds <= other.microseconds
            ):
                return True
        return False

    @always_inline
    def __lt__(self, other: Self) -> Bool:
        """
        Check if this TimeDelta is less than another.
        """
        if self.days < other.days:
            return True
        elif self.days == other.days:
            if self.seconds < other.seconds:
                return True
            elif (
                self.seconds == other.seconds
                and self.microseconds < other.microseconds
            ):
                return True
        return False

    def __ge__(self, other: Self) -> Bool:
        """
        Check if this TimeDelta is greater than or equal to another.
        """
        return not self.__lt__(other)

    def __gt__(self, other: Self) -> Bool:
        """
        Check if this TimeDelta is greater than another.
        """
        return not self.__le__(other)

    def __bool__(self) -> Bool:
        """
        Check if the TimeDelta is non-zero.
        """
        return self.days != 0 or self.seconds != 0 or self.microseconds != 0


def _round_half_even(value: Float64) -> Int:
    var floor = Int(value)
    if Float64(floor) > value:
        floor -= 1
    var fraction = value - Float64(floor)
    if fraction > 0.5 or (fraction == 0.5 and floor % 2 != 0):
        return floor + 1
    return floor


comptime Min = TimeDelta(-99999999)
comptime Max = TimeDelta(days=99999999)
comptime Resolution = TimeDelta(microseconds=1)
