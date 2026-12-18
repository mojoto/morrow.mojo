---
sidebar_position: 8
---

# API 参考

本页汇总公开 API。精确行为请参考仓库中的单元测试。

## 1.2 新增 API

语义、默认值和可运行示例见[日历、区间和批处理](./calendar-and-batches.md)。

| 类型 | API |
| --- | --- |
| `Morrow` | `from_timestamp_s(value, tz)`, `from_timestamp_ms(value, tz)`, `from_timestamp_us(value, tz)`, `timestamp_s()`, `timestamp_ms()`, `timestamp_us()`, `parse_exact(text[, fmt])`, `try_parse(text[, fmt])`, `combine(date, time)` |
| `Morrow` | `is_leap_year()`, `days_in_month()`, `days_in_year()`, `day_of_year()`, `is_weekend()`, `is_month_start()`, `is_month_end()` |
| `Morrow` | `is_today()`, `is_yesterday()`, `is_tomorrow()`, `is_past()`, `is_future()`, `is_same(other, frame)`, `is_same_day(other)`, `is_same_month(other)`, `is_same_year(other)` |
| `Morrow` | `bucket(frame, step=1)`, `round(frame, step=1)`, `diff(other, frame)`, `in_months(other)`, `in_years(other)`, `age(other)` |
| `CalendarDelta` | `years`, `months`, `days`, `remainder` |
| `MorrowDate` | `fromisoformat(text)`, `isoformat()`, `shift(...)`, `weekday()`, `toordinal()`, `format(fmt, locale="en")` |
| `MorrowTime` | `fromisoformat(text)`, `isoformat()`, `shift(...)` |
| `MorrowSpan` | `MorrowSpan(start, end, end_inclusive=False)`, `duration()`, `contains(value)`, `overlaps(other)`, `intersection(other)`, `union(other)`, `difference(other)`, `split(frame, step=1)` |
| `TimeDelta` | `fromisoformat(text)`, `isoformat()` |
| `BusinessCalendar` | `is_business_day(date)`, `next_business_day(date)`, `previous_business_day(date)`, `shift(date, days)`, `count(start, end)` |
| `Recurrence` | `Recurrence(start, frequency, interval=1, count=None, until=None, byweekday=[], bymonthday=[], bymonth=[])`, `from_rrule(start, rule)` |
| `DateTimeFormat` | `DateTimeFormat(fmt, locale="en")`, `parse(text)`, `try_parse(text)`, `format(value)`, `parse_many(texts)`, `try_parse_many(texts)`, `format_many(values)`, `parse_timestamps_us(texts, workers=1)` |

## Morrow

构造：

- `Morrow(...)`
- `Morrow.now()`、`Morrow.now(tz)`、`Morrow.utcnow()`
- `Morrow.fromtimestamp(...)`、`Morrow.utcfromtimestamp(...)`
- `Morrow.get(...)`
- `Morrow.fromisoformat(...)`
- `Morrow.strptime(...)`
- `Morrow.fromdate(...)`、`Morrow.fromdatetime(...)`
- `Morrow.fromordinal(...)`、`Morrow.fromisocalendar(...)`
- `Morrow.get(time_tuple)`：以 UTC 解释 `MorrowTimeTuple`

格式化和转换：

- `format(fmt, locale="en")`；`locale` 也接受 `Locale`
- `strftime(fmt)`
- `isoformat(sep="T", timespec="auto")`
- `for_json()`
- `timestamp()`、`float_timestamp()`、`int_timestamp()`
- `to(tz)`、`astimezone(tz)`、`naive()`

日期时间操作：

- `replace(...)`
- `shift(...)`, `shift_weekday(weekday, nth=1)`
- `floor(frame)`、`ceil(frame)`、`span(frame)`
- `range(...)`、`span_range(...)`、`interval(...)`
- `iter_range(...)`、`iter_span_range(...)`、`iter_interval(...)`
- `is_between(start, end, bounds="()")`

范围迭代器和 `Recurrence` 都提供 `next_value()`。正常结束时返回 `None`，
日期计算失败时抛出异常。惰性遍历时可用它区分溢出和正常结束。
返回列表的 `range`、`span_range` 和 `interval` 会直接抛出计算异常。

视图和日历字段：

- `date()`、`time()`、`timetz()`、`datetime()`
- `weekday()`、`isoweekday()`、`isocalendar()`
- `timetuple()`、`utctimetuple()`
- `quarter()`、`week()`、`ctime()`
- `fold()`、`ambiguous()`、`imaginary()`、`dst()`
- `tzname()`、`tz_abbreviation()`、`utcoffset()`

相对时间：

- `humanize(...)`
- `dehumanize(input_string, locale="en")`

比较和哈希：

- `==` 和 `!=` 比较时刻；无时区值与有时区值永不相等
- `Morrow` 实现 `Hashable` 和 `Equatable`，可以作为 `Dict` 的键和 `Set` 的元素
- 无时区值与有时区值混合排序（`<`、`<=`、`>`、`>=`）会报错

## Locale

- `Locale(name)` 加载 81 种内置语言之一，见[语言](./locales.md)
- `Locale.available()`、`Locale.aliases(name)`
- 公开字段：`name`、`month_names`、`month_abbreviations`、`day_names`、`day_abbreviations`、`meridians`、`past`、`future`、`and_word`、`separator`、`plural_rule`、`relative_rule`、`multi_rule`、`instantly`、`year_offset`、`ordinals`、`ordinal_digits`、`timeframes`、`distance_timeframes`
- `month_name(month)`、`month_abbreviation(month)`、`day_name(isoweekday)`、`day_abbreviation(isoweekday)`
- `meridian(hour, token)`、`ordinal_number(n)`、`year_full(year)`、`year_abbreviation(year)`
- `set_timeframe(frame, form)`、`set_timeframe(frame, keys, forms)`、`has_timeframe(frame)`
- `describe(frame, delta=0, only_distance=False)`、`describe_multi(frames, deltas, only_distance=False)`

## TimeFrame

- `TimeFrame(form)`、`TimeFrame(keys, forms)`
- `is_missing()`、`is_plain()`、`has_key(key)`、`form(key)`、`keys()`、`forms()`

## TimeZone

- `TimeZone(offset, name="")`
- `TimeZone.none()`
- `TimeZone.local()`, `TimeZone.local(timestamp)`
- `TimeZone.from_name(name)`
- `TimeZone.from_utc(value)`
- `format(sep=":")`
- `is_none()`

## TimeDelta

- `TimeDelta(days=0, seconds=0, microseconds=0, milliseconds=0, minutes=0, hours=0, weeks=0)`
- `total_seconds()`、`divmod(other)`
- `+`、`-`，乘以 `Int` 或 `Float64`，除以（`/`、`//`）`TimeDelta`、`Int` 或 `Float64`，`%`
- 实现 `Comparable`、`Equatable` 和 `Hashable`；支持布尔和字符串转换
- 乘以浮点数和除以数字时，结果四舍六入五成双到微秒
