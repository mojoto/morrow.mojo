from std.testing import TestSuite, assert_equal, assert_true, assert_raises
from morrow import (
    Morrow,
    MorrowDate,
    MorrowTime,
    MorrowSpan,
    TimeDelta,
    TimeZone,
    Locale,
)


def test_unit_round_trips() raises:
    for stamp in [
        -62135596800000000,
        -1000001,
        -1,
        0,
        1,
        1000000,
        17091758451234567,
        253402300799999999,
    ]:
        assert_equal(Morrow.from_timestamp_us(stamp).timestamp_us(), stamp)
    for stamp in [-1, 0, 1000, 32503737601]:
        assert_equal(Morrow.from_timestamp_ms(stamp).timestamp_ms(), stamp)
        assert_equal(Morrow.from_timestamp_s(stamp).timestamp_s(), stamp)
    assert_equal(Morrow.from_timestamp_us(-1).timestamp_ms(), -1)
    assert_equal(Morrow.from_timestamp_us(-1).timestamp_s(), -1)
    assert_equal(Morrow.from_timestamp_us(-1).int_timestamp(), 0)
    var ny = TimeZone.from_name("America/New_York")
    var late = Morrow(2024, 11, 3, 1, 15, tz=ny, fold=1)
    assert_equal(Morrow.from_timestamp_us(late.timestamp_us(), ny).fold(), 1)
    for stamp in [-9223372036854775807, 9223372036854775807]:
        with assert_raises():
            _ = Morrow.from_timestamp_ms(stamp)
        with assert_raises():
            _ = Morrow.from_timestamp_s(stamp)
        with assert_raises():
            _ = Morrow.from_timestamp_us(stamp)


def test_full_match() raises:
    var fmt = "YYYY-MM-DD"
    var noisy = "date: 2024-02-29 done"
    var dt = Morrow(2024, 2, 29)
    assert_true(Morrow.get(noisy, fmt) == dt)
    with assert_raises():
        _ = Morrow.parse_exact(noisy, fmt)
    assert_true(not Morrow.try_parse(noisy, fmt))
    assert_true(not Morrow.try_parse("2023-02-29"))
    assert_true(Morrow.try_parse("2024-02-29").value() == dt)
    assert_true(Morrow.parse_exact("2024-02-29", fmt) == dt)
    var fr = Locale("fr")
    var text = dt.format("DD MMMM YYYY", locale=fr)
    assert_true(Morrow.try_parse(text, "DD MMMM YYYY", locale=fr).value() == dt)
    assert_true(Morrow.parse_exact(text, "DD MMMM YYYY", locale="fr") == dt)
    with assert_raises():
        _ = Morrow.parse_exact("", "")


def test_date_time_and_predicates() raises:
    var dt = Morrow(2024, 2, 29)
    assert_true(dt.is_month_end() and dt.is_leap_year() and not dt.is_weekend())
    assert_equal(dt.days_in_month(), 29)
    assert_equal(dt.days_in_year(), 366)
    assert_equal(dt.day_of_year(), 60)
    assert_true(dt.is_same_day(dt.to("-07:00")))
    assert_true(dt.is_same_month(dt.shift(days=-1)))
    assert_true(dt.is_same_year(dt.shift(months=3)))
    assert_true(dt.is_same(dt.shift(days=1), "quarter"))
    assert_true(Morrow(2000, 1, 1).is_past() and Morrow.max().is_future())
    var now = Morrow.utcnow()
    assert_true(now.is_today() and now.shift(days=1).is_tomorrow())
    assert_true(now.shift(days=-1).is_yesterday())
    assert_true(dt.date().shift(months=12) == MorrowDate(2025, 2, 28))
    var date = MorrowDate.fromisoformat("2024-02-29")
    assert_equal(date.weekday(), 3)
    assert_equal(date.isoformat(), "2024-02-29")
    assert_equal(date.format("YYYYMMDD"), "20240229")
    var time = MorrowTime.fromisoformat("23:45:00.123456+05:30")
    assert_equal(time.shift(minutes=20).isoformat(), "00:05:00.123456+05:30")
    assert_true(
        Morrow.combine(date, time)
        == Morrow.get("2024-02-29T23:45:00.123456+05:30")
    )
    assert_true(Morrow.combine(date, MorrowTime(3)).tz.is_none())
    assert_equal(MorrowTime(0).shift(microseconds=-1).hour, 23)
    with assert_raises():
        _ = MorrowTime.fromisoformat("24:00")
    with assert_raises():
        _ = MorrowDate.fromisoformat("2023-02-29")


def test_calendar_diff_and_rounding() raises:
    var start = Morrow(2024, 1, 15)
    var end = Morrow(2025, 3, 20)
    assert_equal(end.diff(start, "day"), 430)
    assert_equal(end.in_months(start), 14)
    assert_equal(start.in_years(end), -1)
    var age = end.shift(hours=2).age(start)
    assert_equal(age.years, 1)
    assert_equal(age.months, 2)
    assert_equal(age.days, 5)
    assert_true(age.remainder == TimeDelta(hours=2))
    assert_equal(start.age(end).days, -5)
    assert_equal(Morrow(2024, 2, 29).diff(Morrow(2024, 1, 31), "month"), 1)
    var dt = Morrow(2026, 1, 1, 10, 23, 45)
    assert_equal(dt.round("minute", step=15).minute, 30)
    assert_equal(dt.bucket("minute", step=15).minute, 15)
    assert_equal(dt.bucket("hour", step=6).hour, 6)
    assert_true(
        dt.replace(minute=30, second=0).round("hour") == Morrow(2026, 1, 1, 11)
    )
    assert_equal(dt.replace(month=12).bucket("quarter").month, 10)
    var ny = TimeZone.from_name("America/New_York")
    var before = Morrow(2024, 3, 9, 12, tz=ny)
    var after = before.shift(days=1)
    assert_equal(after.diff(before, "days"), 1)
    assert_equal(after.diff(before, "hours"), 23)
    assert_equal(
        Morrow(2024, 11, 3, 1, 40, tz=ny, fold=1).bucket("hour").fold(), 1
    )
    assert_equal(
        Morrow(2024, 11, 3, 1, 40, tz=ny, fold=0).round("hour").fold(), 1
    )
    assert_equal(Morrow(2024, 3, 10, 5, tz=ny).round("hour", 6).hour, 6)
    with assert_raises():
        _ = dt.bucket("minute", 0)
    with assert_raises():
        _ = dt.diff(dt.naive(), "year")


def test_interval_algebra() raises:
    var day = Morrow(2024, 3, 10, tz=TimeZone.from_name("America/New_York"))
    assert_true(day.span("day").duration() == TimeDelta(hours=23))
    var a = MorrowSpan(day.replace(hour=9), day.replace(hour=12))
    var b = MorrowSpan(day.replace(hour=11), day.replace(hour=14))
    assert_true(a.contains(a.start) and not a.contains(a.end))
    assert_true(a.overlaps(b))
    assert_true(a.intersection(b).value().duration() == TimeDelta(hours=1))
    assert_true(b.union(a)[0].duration() == TimeDelta(hours=5))
    assert_true(a.difference(b)[0].duration() == TimeDelta(hours=2))
    var parts = a.split("minute", 40)
    assert_equal(len(parts), 5)
    assert_true(parts[4].duration() == TimeDelta(minutes=20))
    assert_true(not parts[0].intersection(parts[1]))
    assert_equal(len(parts[0].union(parts[1])), 1)
    assert_equal(len(parts[0].union(parts[2])), 2)
    assert_equal(len(a.difference(parts[1])), 2)
    assert_equal(len(a.difference(a)), 0)
    var closed = MorrowSpan(Morrow.max(), Morrow.max(), end_inclusive=True)
    assert_true(closed.split("day")[0].duration() == TimeDelta(microseconds=1))
    var months = MorrowSpan(Morrow(2023, 12, 31), Morrow(2024, 6, 1)).split(
        "month", 2
    )
    assert_equal(months[2].start.day, 30)
    var tiny = MorrowSpan(day, day + TimeDelta(microseconds=3))
    assert_equal(len(tiny.split("microsecond", 2)), 2)
    with assert_raises():
        _ = a.overlaps(MorrowSpan(day.naive(), day.naive()))
    with assert_raises():
        _ = MorrowSpan(a.end, a.start).duration()


def test_iso_duration() raises:
    for value in [
        TimeDelta(),
        TimeDelta(weeks=2),
        TimeDelta(hours=35, minutes=4, microseconds=125),
        TimeDelta(microseconds=-1),
        TimeDelta(days=-1, seconds=3),
    ]:
        assert_true(TimeDelta.fromisoformat(value.isoformat()) == value)
    assert_true(
        TimeDelta.fromisoformat("-PT1M0,5S")
        == TimeDelta(seconds=-60, milliseconds=-500)
    )
    assert_equal(TimeDelta.fromisoformat("P2W").isoformat(), "P14D")
    assert_equal(TimeDelta().isoformat(), "PT0S")
    for text in [
        "",
        "P",
        "P1M",
        "P1Y",
        "PT",
        "P1DT",
        "P1W2D",
        "PT1S1H",
        "PT1.1234567S",
        "PT1H2H",
        "PT9223372036854775808S",
    ]:
        with assert_raises():
            _ = TimeDelta.fromisoformat(text)


def test_skipped_day_and_fall_back() raises:
    var apia = TimeZone.from_name("Pacific/Apia")
    var start = Morrow(2011, 12, 29, tz=apia)
    var end = Morrow(2012, 1, 2, tz=apia)
    var pieces = MorrowSpan(start, end).split("day")
    assert_equal(len(pieces), 3)
    assert_equal(pieces[1].start.day, 31)
    var ny = TimeZone.from_name("America/New_York")
    var day = Morrow(2024, 11, 3, tz=ny).span("day")
    assert_true(day.duration() == TimeDelta(hours=25))
    var hours = day.split("hour")
    assert_equal(len(hours), 25)
    assert_equal(hours[1].start.fold(), 0)
    assert_equal(hours[2].start.fold(), 1)
    assert_true(hours[24].contains(day.end))


def test_time_precision_and_range() raises:
    for text in ["09:01", "00:00:00Z", "23:59:59.999999-01:30:15"]:
        var time = MorrowTime.fromisoformat(text)
        assert_true(MorrowTime.fromisoformat(time.isoformat()) == time)
    assert_true(MorrowTime(9) != MorrowTime(9, tz=TimeZone(0)))
    with assert_raises():
        _ = MorrowTime(9, tz=TimeZone(86400)).isoformat()


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
