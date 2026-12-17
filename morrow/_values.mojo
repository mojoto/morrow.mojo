"""Calendar differences, standalone dates and times, and calendar tuples."""

from std.format import Writable, Writer

from ._text import pad
from .morrow import Morrow
from .timezone import TimeZone
from .timedelta import TimeDelta


@fieldwise_init
struct CalendarDelta(Copyable, ImplicitlyCopyable, Movable, Writable):
    """Whole calendar components followed by the elapsed remainder."""

    var years: Int
    var months: Int
    var days: Int
    var remainder: TimeDelta

    def write_to(self, mut writer: Some[Writer]):
        writer.write(
            self.years,
            "y ",
            self.months,
            "mo ",
            self.days,
            "d ",
            self.remainder,
        )


struct MorrowIsoCalendar(Copyable, ImplicitlyCopyable, Movable, Writable):
    var year: Int
    var week: Int
    var weekday: Int

    def __init__(out self, year: Int, week: Int, weekday: Int):
        self.year = year
        self.week = week
        self.weekday = weekday

    def __str__(self) -> String:
        return self.to_string()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.to_string())

    def to_string(self) -> String:
        return (
            "MorrowIsoCalendar(year="
            + String(self.year)
            + ", week="
            + String(self.week)
            + ", weekday="
            + String(self.weekday)
            + ")"
        )


struct MorrowDate(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    var year: Int
    var month: Int
    var day: Int

    def __init__(out self, year: Int, month: Int, day: Int):
        self.year = year
        self.month = month
        self.day = day

    @staticmethod
    def fromisoformat(text: String) raises -> Self:
        if text.byte_length() != 10:
            raise Error("expected YYYY-MM-DD")
        return Morrow.parse_exact(text, "YYYY-MM-DD").date()

    def isoformat(self) raises -> String:
        _ = self.toordinal()
        return self.to_string()

    def toordinal(self) raises -> Int:
        return Morrow.fromdate(self).toordinal()

    def weekday(self) raises -> Int:
        return Morrow.fromdate(self).weekday()

    def shift(
        self, years: Int = 0, months: Int = 0, weeks: Int = 0, days: Int = 0
    ) raises -> Self:
        return (
            Morrow.fromdate(self)
            .shift(years=years, months=months, weeks=weeks, days=days)
            .date()
        )

    def format(self, fmt: String, *, locale: String = "en") raises -> String:
        return Morrow.fromdate(self).format(fmt, locale=locale)

    def __eq__(self, other: Self) -> Bool:
        return (
            self.year == other.year
            and self.month == other.month
            and self.day == other.day
        )

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def __str__(self) -> String:
        return self.to_string()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.to_string())

    def to_string(self) -> String:
        return (
            pad(self.year, 4)
            + "-"
            + pad(self.month, 2)
            + "-"
            + pad(self.day, 2)
        )


struct MorrowTime(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    var hour: Int
    var minute: Int
    var second: Int
    var microsecond: Int
    var tz: TimeZone

    def __init__(
        out self,
        hour: Int,
        minute: Int = 0,
        second: Int = 0,
        microsecond: Int = 0,
        tz: TimeZone = TimeZone.none(),
    ):
        self.hour = hour
        self.minute = minute
        self.second = second
        self.microsecond = microsecond
        self.tz = tz

    @staticmethod
    def fromisoformat(text: String) raises -> Self:
        if text.byte_length() < 5 or Int(text.as_bytes()[2]) != ord(":"):
            raise Error("expected HH:mm[:ss[.ffffff]][offset]")
        var end = text.byte_length()
        var zone = TimeZone.none()
        for i in range(5, end):
            var c = Int(text.as_bytes()[i])
            if c == ord("+") or c == ord("-") or c == ord("Z"):
                zone = TimeZone.from_utc(String(text[byte=i:]))
                end = i
                break
        var value = Morrow.fromisoformat(
            "2000-01-01T" + String(text[byte=0:end])
        )
        if value.day != 1:
            raise Error("time exceeds one day")
        return Self(
            value.hour, value.minute, value.second, value.microsecond, zone
        )

    def __eq__(self, other: Self) -> Bool:
        # No date is available to resolve a region into an instant.
        return (
            self.hour == other.hour
            and self.minute == other.minute
            and self.second == other.second
            and self.microsecond == other.microsecond
            and self.tz.is_none() == other.tz.is_none()
            and self.tz.offset == other.tz.offset
            and self.tz.zone == other.tz.zone
            and self.tz.fold_value == other.tz.fold_value
        )

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def isoformat(self) raises -> String:
        Morrow._validate_fields(
            2000, 1, 1, self.hour, self.minute, self.second, self.microsecond
        )
        if self.tz.offset <= -86400 or self.tz.offset >= 86400:
            raise Error("UTC offset must be within 24 hours")
        return self.to_string()

    def shift(
        self,
        hours: Int = 0,
        minutes: Int = 0,
        seconds: Int = 0,
        microseconds: Int = 0,
    ) raises -> Self:
        """Wrap the wall clock at midnight without assuming a calendar date."""
        Morrow._validate_day_time_args(0, hours, minutes, seconds, microseconds)
        var base = Morrow(
            2000, 1, 1, self.hour, self.minute, self.second, self.microsecond
        )
        var delta = TimeDelta(
            hours=hours,
            minutes=minutes,
            seconds=seconds,
            microseconds=microseconds,
        )
        var clock = (
            base
            + TimeDelta(seconds=delta.seconds, microseconds=delta.microseconds)
        ).time()
        clock.tz = self.tz
        return clock

    def __str__(self) -> String:
        return self.to_string()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.to_string())

    def to_string(self) -> String:
        var result = (
            pad(self.hour, 2)
            + ":"
            + pad(self.minute, 2)
            + ":"
            + pad(self.second, 2)
            + "."
            + pad(self.microsecond, 6)
        )
        if not self.tz.is_none():
            result += self.tz.format()
        return result


struct MorrowTimeTuple(Copyable, ImplicitlyCopyable, Movable, Writable):
    var year: Int
    var mon: Int
    var mday: Int
    var hour: Int
    var min: Int
    var sec: Int
    var wday: Int
    var yday: Int
    var isdst: Int

    def __init__(
        out self,
        year: Int,
        mon: Int,
        mday: Int,
        hour: Int,
        min: Int,
        sec: Int,
        wday: Int,
        yday: Int,
        isdst: Int,
    ):
        self.year = year
        self.mon = mon
        self.mday = mday
        self.hour = hour
        self.min = min
        self.sec = sec
        self.wday = wday
        self.yday = yday
        self.isdst = isdst

    def __str__(self) -> String:
        return self.to_string()

    def write_to(self, mut writer: Some[Writer]):
        writer.write(self.to_string())

    def to_string(self) -> String:
        return (
            "MorrowTimeTuple(year="
            + String(self.year)
            + ", mon="
            + String(self.mon)
            + ", mday="
            + String(self.mday)
            + ", hour="
            + String(self.hour)
            + ", min="
            + String(self.min)
            + ", sec="
            + String(self.sec)
            + ", wday="
            + String(self.wday)
            + ", yday="
            + String(self.yday)
            + ", isdst="
            + String(self.isdst)
            + ")"
        )
