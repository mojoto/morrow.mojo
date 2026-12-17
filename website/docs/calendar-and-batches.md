# Calendars, intervals and batches

These APIs are available in the 1.2 source tree. Run the examples in a REPL opened at the repository root after `make install`.

## Exact data import

```mojo
from morrow import Morrow, DateTimeFormat

var instant = Morrow.from_timestamp_us(-1)
print(instant.timestamp_us())  # -1
print(instant.timestamp_ms())  # -1
var fmt = DateTimeFormat("YYYY-MM-DD HH:mm:ss")
var rows: List[String] = ["2026-01-01 09:00:00", "2026-01-02 09:00:00"]
var values = fmt.parse_many(rows)
print(fmt.format_many(values))
print(fmt.parse_timestamps_us(rows, workers=2))
```

Use `from_timestamp_s`, `from_timestamp_ms` or `from_timestamp_us` for integer seconds, milliseconds or microseconds. They accept an optional target `TimeZone` and default to UTC. The matching getters floor to the unit, including before 1970. Existing `int_timestamp()` truncates toward zero. The legacy auto-detection rules for `get`, `fromtimestamp` and the `x` token remain in effect. For lossless microsecond storage, pair `timestamp_us()` with `from_timestamp_us()`.

`Morrow.parse_exact(text)` uses the ISO parser. With a format, it matches tokens against the entire input. `Morrow.try_parse` returns an empty `Optional` for an invalid input. Keep using `Morrow.get(text, fmt)` to extract a date from surrounding text. Complete matching retains the token grammar, including variable-width fields and fraction rounding.

`DateTimeFormat(fmt, locale="en")` accepts a locale name or a `Locale` value. It compiles token widths and literals once. Use brackets around literal token letters. Use `HH` for a 24-hour clock in locales without AM/PM markers. Single-value methods are `parse`, `try_parse` and `format`. The parser consumes the whole input. The constructor rejects unsupported widths such as `Y` and `dd`, unclosed brackets and embedded timestamp tokens.

Batches keep input order. `parse_many` and `parse_timestamps_us` raise with the first invalid zero-based index. `try_parse_many` keeps an optional result per row. The integer output path accepts a worker limit of 1–64 and defaults to 1. It reduces the number of workers for short batches to avoid thread startup costs. Reuse a plan outside the loop. Use integer output when you only need timestamps. The fixed patterns `YYYY-MM-DD HH:mm:ss`, `YYYY-MM-DDTHH:mm:ss` and `YYYY-MM-DDTHH:mm:ss[Z]` use SIMD digit validation for Gregorian years. A bracketed Z is literal text and does not convert a value to UTC.

## Calendar arithmetic

```mojo
from morrow import Morrow, MorrowDate, MorrowTime, TimeDelta

var date = MorrowDate.fromisoformat("2024-02-29")
var clock = MorrowTime.fromisoformat("15:45:00+08:00")
var start = Morrow.combine(date, clock)
var end = start.shift(months=14, days=5)
print(end.diff(start, "month"))  # 14
print(end.age(start).days)       # 5
print(start.bucket("hour", step=6))
print(start.round("minute", step=30))
print(TimeDelta.fromisoformat("-PT1.25S").isoformat())
```

The date shifts by calendar fields and the clock wraps at midnight. `combine` takes the clock's zone. A time without an offset remains naive. For the existing view constructors, validation occurs when converting or performing calendar operations.

`diff` counts signed whole years, quarters, months, weeks and days in the earlier instant's zone. Short months clamp to the last day. Hours and smaller units measure elapsed time. `age` gives signed years, months, days and a remaining `TimeDelta`. `is_same` compares frame starts in the receiver's zone. Mixed naive and aware comparisons raise. The current-day predicates use that zone, or the host wall clock for naive values.

Buckets align to local 0001-01-01, a Monday. Steps must be positive. `round` selects the nearer boundary and rounds ties forward. An unrepresentable boundary raises. Fixed ISO durations accept an optional sign, weeks alone or days and a time part with hours, minutes and seconds. Seconds allow up to six decimal places. Calendar years and months require a reference date, so use `shift` for them.

## Interval operations

```mojo
from morrow import Morrow, MorrowSpan

var day = Morrow(2026, 1, 2)
var a = MorrowSpan(day.replace(hour=9), day.replace(hour=12))
var b = MorrowSpan(day.replace(hour=11), day.replace(hour=14))
print(a.intersection(b).value().duration())  # 1:00:00
print(a.union(b)[0].duration())              # 5:00:00
print(len(a.split("minute", step=40)))       # 5
```

Direct spans include the start and exclude the end by default. Pass `end_inclusive=True` for a closed end. Existing `span`, `span_range` and `interval` results already adjust open bounds by one microsecond and include the stored end. `duration()` accounts for this, including 23- and 25-hour days. Touching half-open spans merge in a union and have no overlap. Intersection returns an optional span. Union and difference return ordered lists of nonempty spans. Splitting starts at the given instant and clips the final piece. Operations reject reversed bounds and mixed zone awareness.

## Working days and recurrence

```mojo
from morrow import BusinessCalendar, Morrow, MorrowDate, Recurrence

var calendar = BusinessCalendar(
    weekdays=[0, 1, 2, 3, 4],
    holidays=[MorrowDate(2026, 1, 1)],
    workdays=[MorrowDate(2026, 1, 4)],
)
var base = Morrow(2026, 1, 1, 9)
print(calendar.shift(base, days=2))  # January 4 at 09:00
for point in Recurrence.from_rrule(base, "FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4"):
    print(point)
```

Weekdays run from Monday 0 to Sunday 6. The default work week is Monday through Friday. Supply your own holidays and exceptional workdays. A date cannot be in both lists. `shift` excludes the start when moving and leaves zero unchanged. `count` uses the half-open local date range in the start zone and permits reversed ranges. Both operations accept dates or datetimes of the same kind.

`Recurrence(start, "month", count=3)` yields local times lazily. The frequency is `day`, `week`, `month` or `year`. Use positive `interval`, either `count` or inclusive `until`, and optional `byweekday`, `bymonthday` or `bymonth` lists. Negative month days count back from the end. Weeks start on Monday. A monthly series starting on the 31st skips shorter months. Nonexistent wall times are skipped and repeated times use the start's fold. Without a limit the series can extend to year 9999.

The RRULE reader accepts the optional `RRULE:` prefix, uppercase `FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`, `INTERVAL`, `COUNT`, `UNTIL`, `BYDAY` (MO–SU), `BYMONTHDAY` (except weekly) and `BYMONTH`. Use local date-times or UTC with Z for UNTIL. A date alone means midnight. Unknown fields, numbered weekdays and duplicate keys raise. This is a subset of iCalendar.
