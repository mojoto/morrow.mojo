"""Work weeks and caller-supplied exceptions, expressed in local calendar dates."""

from std.collections import Set

from ._calendar import MAX_ORDINAL
from ._values import MorrowDate
from .morrow import Morrow


struct BusinessCalendar(Copyable, Movable):
    var _mask: Int
    var _weekly: Int
    var _week_prefix: Array[Int, 7]
    var _closed: Set[Int]
    var _open: Set[Int]
    var _dates: List[Int]
    var _adjustments: List[Int]

    def __init__(
        out self,
        weekdays: List[Int] = [0, 1, 2, 3, 4],
        holidays: List[MorrowDate] = [],
        workdays: List[MorrowDate] = [],
    ) raises:
        self._mask = 0
        self._weekly = 0
        self._week_prefix = Array[Int, 7](fill=0)
        self._closed = Set[Int]()
        self._open = Set[Int]()
        self._dates = List[Int]()
        self._adjustments = List[Int]()
        for day in weekdays:
            if day < 0 or day > 6:
                raise Error("weekdays must be in 0..6 (Monday..Sunday)")
            if not (self._mask & (1 << day)):
                self._mask |= 1 << day
                self._weekly += 1
        if not self._weekly:
            raise Error("at least one working weekday is required")
        for i in range(1, 7):
            self._week_prefix[i] = self._week_prefix[i - 1] + Int(
                self._regular(i)
            )
        for date in holidays:
            self._closed.add(date.toordinal())
        for date in workdays:
            var day = date.toordinal()
            if day in self._closed:
                raise Error("date is both a holiday and a workday")
            self._open.add(day)
        # Index only dates that change the regular week. The sets above
        # deduplicate input and retain O(1) single-day membership checks.
        self._dates.reserve(len(self._closed) + len(self._open))
        for day in self._closed:
            if self._regular(day):
                self._dates.append(day)
        for day in self._open:
            if not self._regular(day):
                self._dates.append(day)
        if self._dates:
            sort(self._dates)
            self._adjustments.reserve(len(self._dates))
            var delta = 0
            for day in self._dates:
                delta += -1 if self._regular(day) else 1
                self._adjustments.append(delta)

    def _regular(self, ordinal: Int) -> Bool:
        return (self._mask & (1 << ((ordinal - 1) % 7))) != 0

    def _working(self, ordinal: Int) -> Bool:
        return ordinal in self._open or (
            self._regular(ordinal) and ordinal not in self._closed
        )

    def is_business_day(self, date: MorrowDate) raises -> Bool:
        return self._working(date.toordinal())

    def is_business_day(self, date: Morrow) -> Bool:
        return self._working(date.toordinal())

    def _before(self, ordinal: Int) -> Int:
        """Count working days strictly before ordinal, starting on Monday 1."""
        var weeks = (ordinal - 1) // 7
        var total = weeks * self._weekly + self._week_prefix[(ordinal - 1) % 7]
        var low = 0
        var high = len(self._dates)
        while low < high:
            var mid = (low + high) // 2
            if self._dates[mid] < ordinal:
                low = mid + 1
            else:
                high = mid
        return total + self._adjustments[low - 1] if low else total

    def _count(self, start: Int, end: Int) -> Int:
        return self._before(end) - self._before(start)

    def count(self, start: MorrowDate, end: MorrowDate) raises -> Int:
        return self._count(start.toordinal(), end.toordinal())

    def count(self, start: Morrow, end: Morrow) raises -> Int:
        return self._count(
            start.toordinal(), start._in_my_zone(end).toordinal()
        )

    def _offset(self, start: Int, days: Int) raises -> Int:
        if days == 0:
            return 0
        if days < -MAX_ORDINAL or days > MAX_ORDINAL:
            raise Error("business day out of range")
        var direction = 1 if days > 0 else -1
        var low = abs(days)
        var high = MAX_ORDINAL - start if days > 0 else start - 1
        # Probe nearby days directly. Bound the scan even for long closures.
        if low <= 5:
            var remaining = low
            for distance in range(1, min(high, 14) + 1):
                if self._working(start + direction * distance):
                    remaining -= 1
                    if remaining == 0:
                        return direction * distance
        # Even if all closures fall here, these full weeks suffice.
        high = min(
            high,
            7 * ((low + len(self._closed) + self._weekly - 1) // self._weekly),
        )
        # Forward counts (start, result], backward counts [result, start).
        # Only the destination changes during the binary search.
        var anchor = self._before(start + Int(days > 0))
        while low < high:
            var mid = (low + high) // 2
            var found = self._before(
                start + mid + 1
            ) - anchor if days > 0 else anchor - self._before(start - mid)
            if found < abs(days):
                low = mid + 1
            else:
                high = mid
        var result = start + direction * low
        if low > high or not self._working(result):
            raise Error("business day out of range")
        if self._before(result + Int(days > 0)) - anchor != days:
            raise Error("business day out of range")
        return direction * low

    def shift(self, date: Morrow, days: Int) raises -> Morrow:
        return date.shift(
            days=self._offset(date.toordinal(), days)
        ) if days else date

    def shift(self, date: MorrowDate, days: Int) raises -> MorrowDate:
        return date.shift(days=self._offset(date.toordinal(), days))

    def next_business_day(self, date: Morrow) raises -> Morrow:
        return self.shift(date, 1)

    def next_business_day(self, date: MorrowDate) raises -> MorrowDate:
        return self.shift(date, 1)

    def previous_business_day(self, date: Morrow) raises -> Morrow:
        return self.shift(date, -1)

    def previous_business_day(self, date: MorrowDate) raises -> MorrowDate:
        return self.shift(date, -1)
