"""Five reproducible samples; timings are informational, not a CI threshold."""
from std.time import perf_counter_ns
from morrow import (
    BusinessCalendar,
    DateTimeFormat,
    Locale,
    Morrow,
    MorrowDate,
    Recurrence,
    TimeZone,
)


def report(
    name: String, sample: Int, started: Int, checksum: Int, n: Int = 1000
):
    var elapsed = perf_counter_ns() - started
    print(
        name,
        sample,
        n,
        elapsed,
        checksum,
        n * 1000000000 // max(1, elapsed),
        sep=",",
    )


def batches(n: Int) raises:
    var base = Morrow(2024, 1, 1)
    var fmt = "YYYY-MM-DD HH:mm:ss"
    var plan = DateTimeFormat(fmt)
    var dates = List[Morrow](capacity=n)
    for i in range(n):
        dates.append(base.shift(seconds=i))
    var texts = plan.format_many(dates)
    for sample in range(5):
        var started = perf_counter_ns()
        var checksum = 0
        for text in texts:
            checksum += (
                Morrow.parse_exact(text, fmt).timestamp_us()
                - base.timestamp_us()
            )
        report("scalar_parse", sample, started, checksum, n)
        started = perf_counter_ns()
        var values = plan.parse_many(texts)
        checksum = 0
        for dt in values:
            checksum += dt.timestamp_us() - base.timestamp_us()
        report("compiled_parse", sample, started, checksum, n)
        for workers in [1, 4]:
            started = perf_counter_ns()
            var stamps = plan.parse_timestamps_us(texts, workers=workers)
            checksum = 0
            for stamp in stamps:
                checksum += stamp - base.timestamp_us()
            report(
                "timestamps_" + String(workers), sample, started, checksum, n
            )
        started = perf_counter_ns()
        checksum = 0
        for date in dates:
            checksum += date.format(fmt).byte_length()
        report("scalar_format", sample, started, checksum, n)
        started = perf_counter_ns()
        var formatted = plan.format_many(dates)
        checksum = 0
        for text in formatted:
            checksum += text.byte_length()
        report("compiled_format", sample, started, checksum, n)


def calendar_and_parsing() raises:
    var base = Morrow(2024, 1, 1)
    var fr = Locale("fr")
    var fmt = "DD MMMM YYYY"
    var french = List[String]()
    var iso = List[String]()
    var starts = List[MorrowDate]()
    var holidays = List[MorrowDate]()
    for i in range(1024):
        var value = base.shift(days=i)
        starts.append(value.date())
        holidays.append(base.shift(days=13 * i + 1).date())
        french.append(value.format(fmt, locale=fr))
        iso.append(value.format("YYYY-MM-DDTHH:mm:ss") + ".123456+08:00")
    var calendar = BusinessCalendar(holidays=holidays)
    var rule = Recurrence(Morrow(2024, 2, 29), "year", count=512)
    for sample in range(5):
        var checksum = 0
        var started = perf_counter_ns()
        for text in iso:
            checksum += Morrow.fromisoformat(text).timestamp_s()
        report("iso_fraction_offset", sample, started, checksum, len(iso))
        checksum = 0
        started = perf_counter_ns()
        for text in french:
            checksum += Morrow.parse_exact(text, fmt, locale=fr).toordinal()
        report("parse_month_fr", sample, started, checksum, len(french))
        checksum = 0
        started = perf_counter_ns()
        for date in starts:
            checksum += calendar.next_business_day(date).toordinal()
        report("next_business_day", sample, started, checksum, len(starts))
        checksum = 0
        started = perf_counter_ns()
        for point in rule:
            checksum += point.year
        report("leap_day", sample, started, checksum, 512)


def main() raises:
    var base = Morrow(2024, 1, 1)
    var ny = TimeZone.from_name("America/New_York")
    print("case,sample,iterations,elapsed_ns,checksum,rows_per_second")
    batches(128)
    batches(32768)
    calendar_and_parsing()
    for sample in range(5):
        var checksum = 0
        var started = perf_counter_ns()
        for i in range(1000):
            checksum += base.shift(seconds=i).second
        report("utc_shift", sample, started, checksum)
        checksum = 0
        started = perf_counter_ns()
        for i in range(1000):
            var date = base.shift(days=i)
            checksum += Morrow.fromisoformat(date.isoformat()).day
        report("iso_round_trip", sample, started, checksum)
        checksum = 0
        started = perf_counter_ns()
        for i in range(1000):
            checksum += base.shift(days=i).to(ny).hour
        report("iana_conversion", sample, started, checksum)
        checksum = 0
        started = perf_counter_ns()
        for point in Morrow.iter_range("second", base, limit=1000):
            checksum += point.second
        report("lazy_range", sample, started, checksum)
