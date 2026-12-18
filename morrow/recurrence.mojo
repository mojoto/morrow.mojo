"""Lazy, local-time recurrences. Invalid dates and DST gaps do not consume count."""

from std.collections import Set

from ._calendar import MAX_ORDINAL, days_in_month, ord2ymd, ymd2ord
from ._ranges import _RangeIterator
from ._text import find_byte, is_digit
from .morrow import Morrow


def _number(text: String) raises -> Int:
    if not text or text.byte_length() > 9:
        raise Error("invalid recurrence number")
    for c in text.as_bytes():
        if not is_digit(Int(c)):
            raise Error("invalid recurrence number")
    return Int(text)


def _weekday(text: String) raises -> Int:
    var names: List[String] = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
    for i in range(7):
        if names[i] == text:
            return i
    raise Error("invalid BYDAY weekday")


struct Recurrence(Copyable, _RangeIterator):
    """A reusable series of local wall times, beginning no earlier than start.
    """

    comptime Item = Morrow

    var _start: Morrow
    var _unit: String
    var _interval: Int
    var _remaining: Int
    var _until: Optional[Morrow]
    var _last_day: Int
    var _weekdays: Int
    var _monthdays: List[Int]
    var _months: Int
    var _ordinal: Int
    var _month_cursor: Int
    var _month_step: Int

    def __init__(
        out self,
        start: Morrow,
        frequency: String,
        *,
        interval: Int = 1,
        count: Optional[Int] = None,
        until: Optional[Morrow] = None,
        byweekday: List[Int] = [],
        bymonthday: List[Int] = [],
        bymonth: List[Int] = [],
    ) raises:
        if interval < 1 or interval > MAX_ORDINAL:
            raise Error("invalid recurrence interval")
        if count and (count.value() < 1 or until):
            raise Error("use a positive count or until, not both")
        if (
            frequency != "day"
            and frequency != "week"
            and frequency != "month"
            and frequency != "year"
        ):
            raise Error("expected day, week, month or year")
        self._start = start
        self._unit = frequency
        self._interval = interval
        self._remaining = count.value() if count else -1
        self._until = until
        self._last_day = start._in_my_zone(
            until.value()
        ).toordinal() if until else MAX_ORDINAL
        self._weekdays = 0
        self._monthdays = bymonthday.copy()
        self._months = 0
        self._ordinal = start.toordinal()
        self._month_cursor = start.year * 12 + start.month - 1
        self._month_step = 0
        for weekday in byweekday:
            if weekday < 0 or weekday > 6:
                raise Error("weekday must be in 0..6")
            self._weekdays |= 1 << weekday
        for day in bymonthday:
            if day == 0 or day < -31 or day > 31 or frequency == "week":
                raise Error("invalid month day for recurrence")
        for month in bymonth:
            if month < 1 or month > 12:
                raise Error("month must be in 1..12")
            self._months |= 1 << month
        if frequency == "week" and not self._weekdays:
            self._weekdays = 1 << start.weekday()
        if (
            (frequency == "year" or frequency == "month")
            and not self._weekdays
            and not self._monthdays
        ):
            self._monthdays.append(start.day)
            if frequency == "year" and not self._months:
                self._months = 1 << start.month
        if self._months and self._monthdays:
            # Even in a leap year some combinations (e.g. February 31)
            # cannot occur. Check once instead of scanning until year 9999.
            var possible = False
            for month in range(1, 13):
                if self._months & (1 << month):
                    for day in self._monthdays:
                        if abs(day) <= days_in_month(2000, month):
                            possible = True
                    if frequency == "year" and self._months == 1 << month:
                        self._month_cursor = start.year * 12 + month - 1
                        if len(self._monthdays) == 1:
                            self._month_step = interval * 12
            if not possible:
                self._remaining = 0
        if frequency == "month" and len(self._monthdays) == 1:
            self._month_step = interval

    @staticmethod
    def from_rrule(start: Morrow, rule: String) raises -> Self:
        """Recognize a bounded subset of RRULE, rejecting unknown components."""
        var freq = String("")
        var interval = 1
        var count = Optional[Int]()
        var until = Optional[Morrow]()
        var weekdays = List[Int]()
        var monthdays = List[Int]()
        var months = List[Int]()
        var seen = Set[String]()
        var body = String(rule[byte=6:]) if rule.startswith("RRULE:") else rule
        for item in body.split(";"):
            var pair = String(item).split("=")
            if len(pair) != 2 or not pair[1]:
                raise Error("invalid recurrence component")
            var key = String(pair[0])
            var value = String(pair[1])
            if key in seen:
                raise Error("duplicate recurrence component")
            seen.add(key)
            if key == "FREQ":
                if value == "DAILY":
                    freq = "day"
                elif value == "WEEKLY":
                    freq = "week"
                elif value == "MONTHLY":
                    freq = "month"
                elif value == "YEARLY":
                    freq = "year"
                else:
                    raise Error("unsupported recurrence frequency")
            elif key == "INTERVAL":
                interval = _number(value)
            elif key == "COUNT":
                count = _number(value)
            elif key == "UNTIL":
                var end = Morrow.fromisoformat(value)
                # Reject offsets rather than discarding them when attaching the start zone.
                var length = value.byte_length()
                var clock = find_byte(value, ord("T"), 0, length)
                for i in range(clock + 1, length):
                    var char = Int(value.as_bytes()[i])
                    if char == ord("+") or char == ord("-"):
                        raise Error("UNTIL must be local or UTC with Z")
                if value.endswith("Z"):
                    if start.tz.is_none():
                        raise Error("UTC UNTIL requires an aware start")
                elif start.tz.is_none():
                    end = end.naive()
                else:
                    end = end.replace(tzinfo=start.tz)
                until = end
            elif key == "BYDAY":
                for name in value.split(","):
                    weekdays.append(_weekday(String(name)))
            elif key == "BYMONTHDAY" or key == "BYMONTH":
                for part in value.split(","):
                    var text = String(part)
                    if key == "BYMONTH":
                        months.append(_number(text))
                    elif text.startswith("-"):
                        monthdays.append(-_number(String(text[byte=1:])))
                    else:
                        monthdays.append(_number(text))
            else:
                raise Error("unsupported RRULE component: " + key)
        return Self(
            start,
            freq,
            interval=interval,
            count=count,
            until=until,
            byweekday=weekdays,
            bymonthday=monthdays,
            bymonth=months,
        )

    def __iter__(self) -> Self:
        return self.copy()

    def _matches(self, year: Int, month: Int, day: Int, weekday: Int) -> Bool:
        if self._months and not (self._months & (1 << month)):
            return False
        if self._weekdays and not (self._weekdays & (1 << weekday)):
            return False
        if not self._monthdays:
            return True
        for n in self._monthdays:
            if n == day or n == day - days_in_month(year, month) - 1:
                return True
        return False

    def _advance(mut self, year: Int, month: Int, day: Int, weekday: Int):
        # Jump over inactive periods. Scan only dates within an active period.
        if self._unit == "day":
            self._ordinal += self._interval
        elif self._unit == "week":
            # Skip unselected weekdays and whole inactive weeks.
            var next_day = weekday + 1
            while not (self._weekdays & (1 << (next_day % 7))):
                next_day += 1
            self._ordinal += next_day - weekday
            if next_day >= 7:
                self._ordinal += (self._interval - 1) * 7
        elif self._unit == "month" and day == days_in_month(year, month):
            var index = year * 12 + month - 1 + self._interval
            self._ordinal = ymd2ord(index // 12, index % 12 + 1, 1)
        elif self._unit == "year" and month == 12 and day == 31:
            self._ordinal = ymd2ord(year + self._interval, 1, 1)
        else:
            self._ordinal += 1

    # Inlining this method in a loop over a borrowed recurrence crashes on Mojo 1.3.
    @no_inline
    def next_value(mut self) raises -> Optional[Morrow]:
        while self._remaining != 0 and self._ordinal <= self._last_day:
            var year: Int
            var month: Int
            var day: Int
            if self._month_step:
                # One candidate per active month. Keep the original phase
                # when a month is too short or the local time is missing.
                year = self._month_cursor // 12
                month = self._month_cursor % 12 + 1
                self._month_cursor += self._month_step
                if year > 9999 or ymd2ord(year, month, 1) > self._last_day:
                    break
                if self._months and not (self._months & (1 << month)):
                    continue
                var length = days_in_month(year, month)
                day = self._monthdays[0]
                if day < 0:
                    day += length + 1
                if day < 1 or day > length:
                    continue
                var ordinal = ymd2ord(year, month, day)
                if ordinal < self._ordinal or ordinal > self._last_day:
                    continue
                if self._weekdays and not (
                    self._weekdays & (1 << ((ordinal - 1) % 7))
                ):
                    continue
            else:
                var date = ord2ymd(self._ordinal)
                year = date[0]
                month = date[1]
                day = date[2]
                var weekday = (self._ordinal - 1) % 7
                self._advance(year, month, day, weekday)
                if not self._matches(year, month, day, weekday):
                    continue
            var point = self._start.replace(year=year, month=month, day=day)
            if point.imaginary():
                continue
            if self._until and point > self._until.value():
                break
            if self._remaining > 0:
                self._remaining -= 1
            return point
        self._remaining = 0
        return None
