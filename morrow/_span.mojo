"""Interval algebra on the discrete microsecond timeline."""

from ._calendar import MAX_ORDINAL
from .morrow import Morrow, _frame_unit, _unit_us
from .timedelta import TimeDelta


struct MorrowSpan(Copyable, ImplicitlyCopyable, Movable, Writable):
    var start: Morrow
    var end: Morrow
    var end_inclusive: Bool

    def __init__(
        out self, start: Morrow, end: Morrow, *, end_inclusive: Bool = False
    ):
        self.start = start
        self.end = end
        self.end_inclusive = end_inclusive

    def _stop(self) raises -> Int:
        """An exclusive integer bound also works one tick beyond Morrow.max()."""
        self.start._check_awareness(self.end)
        var stop = self.end.timestamp_us() + Int(self.end_inclusive)
        if stop < self.start.timestamp_us():
            raise Error("span end precedes start")
        return stop

    def duration(self) raises -> TimeDelta:
        return TimeDelta(microseconds=self._stop() - self.start.timestamp_us())

    def contains(self, value: Morrow) raises -> Bool:
        self.start._check_awareness(value)
        var stop = self._stop()
        return self.start <= value and value.timestamp_us() < stop

    def overlaps(self, other: Self) raises -> Bool:
        self.start._check_awareness(other.start)
        return max(self.start.timestamp_us(), other.start.timestamp_us()) < min(
            self._stop(), other._stop()
        )

    def intersection(self, other: Self) raises -> Optional[Self]:
        if not self.overlaps(other):
            return None
        var first = self.start if self.start >= other.start else other.start
        var last = self if self._stop() <= other._stop() else other
        return Self(first, last.end, end_inclusive=last.end_inclusive)

    def union(self, other: Self) raises -> List[Self]:
        """Return zero, one or two nonempty spans in chronological order."""
        if self.start > other.start:
            return other.union(self)
        var result = List[Self]()
        var left = self._stop()
        var right = other._stop()
        if left == self.start.timestamp_us():
            if right != other.start.timestamp_us():
                result.append(other)
        elif right == other.start.timestamp_us() or left >= right:
            result.append(self)
        elif left < other.start.timestamp_us():
            result.append(self)
            result.append(other)
        else:
            result.append(
                Self(self.start, other.end, end_inclusive=other.end_inclusive)
            )
        return result^

    def difference(self, other: Self) raises -> List[Self]:
        var result = List[Self]()
        if not self.overlaps(other):
            if self._stop() != self.start.timestamp_us():
                result.append(self)
            return result^
        if self.start < other.start:
            result.append(Self(self.start, other.start))
        if other._stop() < self._stop():
            var first = other.end + TimeDelta(
                microseconds=Int(other.end_inclusive)
            )
            result.append(
                Self(first, self.end, end_inclusive=self.end_inclusive)
            )
        return result^

    def split(self, frame: String, step: Int = 1) raises -> List[Self]:
        """Partition from start, preserving the original day across short months."""
        var unit = _frame_unit(frame)
        if step < 1:
            raise Error("step must be positive")
        var result = List[Self]()
        var stop = self._stop()
        var first = self.start
        var months = (
            12 if unit
            == "year" else 3 if unit
            == "quarter" else 1 if unit
            == "month" else 0
        )
        var elapsed = not months and unit != "day" and unit != "week"
        var offset = 0
        while first.timestamp_us() < stop:
            # Clip a final partial period even when its next natural boundary
            # would be outside the calendar. Never multiply an unchecked step.
            var remaining = stop - first.timestamp_us()
            if (
                (elapsed and step > (remaining - 1) // _unit_us(unit))
                or (
                    months
                    and step
                    > ((9999 - first.year) * 12 + 12 - first.month) // months
                )
                or (
                    not elapsed
                    and not months
                    and step
                    > (MAX_ORDINAL - first.toordinal())
                    // (7 if unit == "week" else 1)
                )
            ):
                result.append(
                    Self(first, self.end, end_inclusive=self.end_inclusive)
                )
                break
            offset += step
            var next = self.start._shift_unit(unit, offset)
            if next <= first:
                # A skipped calendar date can normalize to the following
                # midnight, making two successive grid points coincide.
                if unit == "day" and next == first:
                    continue
                raise Error("split must advance")
            if next.timestamp_us() >= stop:
                result.append(
                    Self(first, self.end, end_inclusive=self.end_inclusive)
                )
                break
            result.append(Self(first, next))
            first = next
        return result^

    def __str__(self) -> String:
        return self.to_string()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.to_string())

    def to_string(self) -> String:
        return (
            "MorrowSpan(start="
            + self.start._isoformat_auto()
            + ", end="
            + self.end._isoformat_auto()
            + ")"
        )
