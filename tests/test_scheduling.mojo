from std.testing import TestSuite, assert_equal, assert_true, assert_raises
from morrow import Morrow, MorrowDate, TimeZone, BusinessCalendar, Recurrence


def test_workday_exceptions_and_count() raises:
    var cal = BusinessCalendar(
        weekdays=[0, 1, 2, 3, 4, 4],
        holidays=[MorrowDate(2026, 1, 1)],
        workdays=[MorrowDate(2026, 1, 4)],
    )
    var jan = Morrow(2026, 1, 1, 9)
    assert_true(not cal.is_business_day(jan))
    assert_true(cal.is_business_day(jan.shift(days=3).date()))
    assert_equal(cal.next_business_day(jan).day, 2)
    assert_equal(cal.shift(jan, days=2).day, 4)
    assert_equal(cal.previous_business_day(jan.shift(days=4).date()).day, 4)
    assert_true(cal.shift(jan.date(), 0) == jan.date())
    assert_equal(cal.count(jan, jan.shift(days=7)), 5)
    assert_equal(cal.count(jan.shift(days=7).date(), jan.date()), -5)
    assert_equal(cal.count(jan, jan), 0)
    for i in range(-60, 60):
        var dt = cal.shift(jan, i)
        if i > 0:
            assert_equal(cal.count(jan.shift(days=1), dt.shift(days=1)), i)
        elif i < 0:
            assert_equal(cal.count(dt, jan), -i)


def test_workday_bounds_and_dst() raises:
    var cal = BusinessCalendar()
    var ny = TimeZone.from_name("America/New_York")
    var friday = Morrow(2024, 3, 8, 9, tz=ny)
    var monday = cal.next_business_day(friday)
    assert_equal(monday.hour, 9)
    assert_equal(monday.diff(friday, "hour"), 71)
    assert_true(cal.previous_business_day(monday) == friday)
    assert_true(cal.next_business_day(friday.date()) == monday.date())
    with assert_raises():
        _ = BusinessCalendar(weekdays=[])
    with assert_raises():
        _ = BusinessCalendar(weekdays=[7])
    with assert_raises():
        _ = BusinessCalendar(holidays=[friday.date()], workdays=[friday.date()])
    with assert_raises():
        _ = cal.shift(Morrow.min(), -1)
    with assert_raises():
        _ = cal.shift(Morrow.max(), 1)


def collect(rule: Recurrence) raises -> List[Morrow]:
    var result = List[Morrow]()
    for dt in rule:
        result.append(dt)
        if len(result) > 30:
            raise Error("unexpectedly long recurrence")
    return result^


def test_months_skip_missing_days() raises:
    var base = Morrow(2024, 1, 31, 9)
    var rule = Recurrence(base, "month", count=3)
    var dates = collect(rule)
    assert_equal(len(dates), 3)
    assert_equal(dates[1].month, 3)
    assert_equal(dates[2].month, 5)
    assert_true(collect(rule)[0] == base)
    var ends = collect(
        Recurrence.from_rrule(base, "FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3")
    )
    assert_true(ends[1] == Morrow(2024, 2, 29, 9))
    var years = collect(Recurrence(Morrow(2024, 2, 29), "year", count=2))
    assert_equal(years[1].year, 2028)
    var yearly = collect(
        Recurrence.from_rrule(
            base, "FREQ=YEARLY;BYMONTH=6;BYMONTHDAY=2;COUNT=2"
        )
    )
    assert_true(yearly[1] == Morrow(2025, 6, 2, 9))


def test_weekly_and_until() raises:
    var start = Morrow(2024, 1, 1, 9)
    var rule = Recurrence.from_rrule(
        start, "RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;UNTIL=20240117T090000Z"
    )
    var dates = collect(rule)
    assert_equal(len(dates), 4)
    assert_equal(dates[1].day, 3)
    assert_equal(dates[2].day, 15)
    assert_equal(dates[3].day, 17)
    var last = Morrow.max()
    assert_equal(len(collect(Recurrence(last, "day", count=2))), 1)
    var local = start.naive()
    assert_equal(
        len(collect(Recurrence(local, "day", until=local.shift(days=2)))), 3
    )


def test_gap_is_not_an_occurrence() raises:
    var ny = TimeZone.from_name("America/New_York")
    var base = Morrow(2024, 3, 9, 2, 30, tz=ny)
    var dates = collect(Recurrence.from_rrule(base, "FREQ=DAILY;COUNT=2"))
    assert_true(dates[1] == Morrow(2024, 3, 11, 2, 30, tz=ny))


def test_invalid_rule() raises:
    var start = Morrow(2024, 1, 1)
    for rule in [
        "",
        "FREQ=DAILY;COUNT=0",
        "FREQ=DAILY;COUNT=2;UNTIL=20240103",
        "FREQ=WEEKLY;BYDAY=ABC",
        "FREQ=YEARLY;BYMONTH=13",
        "FREQ=MONTHLY;BYMONTHDAY=0",
        "FREQ=DAILY;INTERVAL=0",
        "FREQ=DAILY;BYHOUR=9",
        "FREQ=DAILY;FREQ=WEEKLY",
    ]:
        with assert_raises():
            _ = Recurrence.from_rrule(start, rule)


def test_recurrence_zone_and_business_week() raises:
    var base = Morrow(2024, 1, 1, 9, tz=TimeZone.from_name("Asia/Shanghai"))
    var dates = collect(
        Recurrence.from_rrule(base, "FREQ=DAILY;UNTIL=20240102T010000Z")
    )
    assert_equal(len(dates), 2)
    with assert_raises():
        _ = Recurrence.from_rrule(base, "FREQ=DAILY;UNTIL=20240102T090000+0800")
    var weekly = BusinessCalendar(weekdays=[6])
    assert_equal(weekly.shift(base, 1000).diff(base, "day"), 6999)
    assert_equal(weekly.shift(base, -1000).diff(base, "day"), -6994)


def test_indexed_exceptions_match_day_by_day() raises:
    var base = Morrow(2024, 1, 1)
    var holidays = List[MorrowDate]()
    var workdays = List[MorrowDate]()
    # Unsorted, duplicated exceptions, including changes that have no effect.
    for i in range(500):
        var day = base.shift(days=(499 - i) * 3)
        holidays.append(day.date())
        workdays.append(day.shift(days=1).date())
    holidays.append(holidays[0])
    workdays.append(workdays[1])
    var cal = BusinessCalendar(
        weekdays=[0, 2, 3, 6], holidays=holidays, workdays=workdays
    )
    for start in [-10, 0, 1, 2, 733, 1499]:
        var origin = base.shift(days=start)
        var count = 0
        for i in range(1510):
            var point = origin.shift(days=i)
            if i < 10 or i % 37 == 0:
                assert_equal(cal.count(origin, point), count)
                assert_equal(cal.count(point, origin), -count)
            count += Int(cal.is_business_day(point))
        for direction in [-1, 1]:
            var point = origin
            for distance in range(1, 201):
                point = point.shift(days=direction)
                while not cal.is_business_day(point):
                    point = point.shift(days=direction)
                assert_true(cal.shift(origin, direction * distance) == point)


def test_long_closure_and_calendar_extremes() raises:
    var start = Morrow(2024, 1, 1)
    var closures = List[MorrowDate]()
    for i in range(1, 70):
        closures.append(start.shift(days=i).date())
    var cal = BusinessCalendar(holidays=closures)
    var finish = start.shift(days=70)
    assert_true(cal.next_business_day(start) == finish)
    assert_true(cal.previous_business_day(finish) == start)
    assert_equal(cal.count(start, finish), 1)
    assert_equal(cal.count(finish, finish), 0)
    with assert_raises():
        _ = cal.shift(Morrow.max().shift(days=-2), 5)
    with assert_raises():
        _ = cal.shift(Morrow.min().shift(days=2), -5)


def test_sparse_rules_keep_start_phase_and_bounds() raises:
    var start = Morrow(2024, 6, 20, 8)
    var years = collect(
        Recurrence(
            start, "year", interval=2, count=2, bymonth=[2], bymonthday=[-1]
        )
    )
    assert_true(years[0] == Morrow(2026, 2, 28, 8))
    assert_true(years[1] == Morrow(2028, 2, 29, 8))
    var monthly = Recurrence(
        start,
        "month",
        interval=2,
        bymonthday=[1],
        until=Morrow(2024, 10, 1, 7, 59),
    )
    var dates = collect(monthly)
    assert_equal(len(dates), 1)
    assert_true(dates[0] == Morrow(2024, 8, 1, 8))
    var fri = collect(
        Recurrence(start, "month", bymonthday=[13], byweekday=[4], count=2)
    )
    assert_true(fri[0] == Morrow(2024, 9, 13, 8))
    assert_true(fri[1] == Morrow(2024, 12, 13, 8))
    var empty = Recurrence(
        start, "year", bymonth=[2], bymonthday=[-30, 31], count=1
    )
    assert_equal(len(collect(empty)), 0)
    var last = Morrow(9999, 12, 31)
    for unit in ["month", "year", "week"]:
        assert_equal(len(collect(Recurrence(last, unit, count=3))), 1)
    var leap = collect(Recurrence(Morrow(2096, 2, 29), "year", count=2))
    assert_equal(leap[1].year, 2104)


def test_sparse_rules_dst_and_multiple_filters() raises:
    var ny = TimeZone.from_name("America/New_York")
    var start = Morrow(2024, 2, 10, 2, 30, tz=ny)
    var monthly = collect(Recurrence(start, "month", count=2))
    assert_true(monthly[1] == Morrow(2024, 4, 10, 2, 30, tz=ny))
    var repeated = Morrow(2024, 11, 3, 1, 30, tz=ny, fold=1)
    var annual = collect(Recurrence(repeated, "year", count=2))
    assert_equal(annual[0].fold(), 1)
    var rule = Recurrence(
        Morrow(2024, 1, 30), "year", bymonth=[2, 4], bymonthday=[1, -1], count=4
    )
    var dates = collect(rule)
    assert_true(dates[0] == Morrow(2024, 2, 1))
    assert_true(dates[1] == Morrow(2024, 2, 29))
    assert_true(dates[2] == Morrow(2024, 4, 1))
    assert_true(dates[3] == Morrow(2024, 4, 30))
    var weekly = collect(
        Recurrence(
            Morrow(2024, 1, 4), "week", interval=2, byweekday=[0, 2], count=2
        )
    )
    assert_true(weekly[0] == Morrow(2024, 1, 15))
    assert_true(weekly[1] == Morrow(2024, 1, 17))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
