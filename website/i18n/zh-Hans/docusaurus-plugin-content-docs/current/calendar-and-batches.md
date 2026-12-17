# 日历、区间和批处理

下列 API 随 1.2 源码提供。在仓库根目录运行 `make install`，然后打开 Mojo REPL 即可试用。

## 精确导入时间数据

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

整数秒、毫秒和微秒分别用 `from_timestamp_s`、`from_timestamp_ms` 和 `from_timestamp_us` 读取。可以传入目标 `TimeZone`，默认使用 UTC。对应的整数输出向下取整，包括 1970 年以前的时刻。原有的 `int_timestamp()` 仍向零截断。`get`、`fromtimestamp` 和 `x` 标记保留原有单位推断规则。微秒时间戳需要无损往返时，配对使用 `timestamp_us()` 和 `from_timestamp_us()`。

`Morrow.parse_exact(text)` 调用 ISO 解析器。指定格式时，整串输入都要匹配。解析失败时，`Morrow.try_parse` 返回空的 `Optional`。从长文本中提取日期仍用 `Morrow.get(text, fmt)`。整串匹配保留原有标记语义，包括可变宽度字段和小数秒舍入。

`DateTimeFormat(fmt, locale="en")` 接受语言名称或 `Locale` 值。字段宽度和字面量只需解析一次。与格式标记重名的字面量用方括号包裹。没有上下午标记的语言建议使用 24 小时制的 `HH`。单值操作包括 `parse`、`try_parse` 和 `format`，解析时要求整串匹配。构造时会拒绝不支持的宽度（如 `Y`、`dd`）、未闭合的方括号和嵌在其他字段中的时间戳标记。

批处理保留输入顺序。`parse_many` 和 `parse_timestamps_us` 会报告第一条错误的下标，下标从 0 开始。`try_parse_many` 为每行保留一个可选结果。整数微秒输出接受 1 至 64 的线程数上限，默认为 1。短批次会自动减少线程数，避免启动线程的开销。建议在循环外创建并复用格式对象，只需要时间戳时直接使用整数输出。公历年份配合 `YYYY-MM-DD HH:mm:ss`、`YYYY-MM-DDTHH:mm:ss` 或 `YYYY-MM-DDTHH:mm:ss[Z]` 时走 SIMD 数字校验。方括号内的 Z 是字面量，格式化前请自行把时间转换到 UTC。

## 日历运算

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

日期按日历单位偏移，时间跨过午夜后从零点继续。`combine` 沿用时间携带的时区。没有偏移量的时间会合成为无时区值。为兼容已有构造方法，直接创建的日期和时间视图会在转换或执行日历操作时校验。

`diff` 在较早时刻的时区内计算完整的年、季度、月、周和日，保留方向。目标月份过短时取月末。小时及更小单位按实际经过时间计算。`age` 返回带符号的年、月、日以及剩余的 `TimeDelta`。`is_same` 将另一个值换算到调用方时区后比较时间单位的起点。混合有时区和无时区的值会报错。判断今天、昨天和明天时，使用调用方时区，无时区值使用主机本地时钟。

分桶以当地 0001 年 1 月 1 日（周一）为起点。步长必须为正。`round` 选距离最近的边界，等距时向后一个边界舍入。超出可表示年份的边界会报错。固定 ISO 时长允许正负号，支持单独的周，或日与时、分、秒的组合，小数秒最多六位。年和月的实际长度需要参考日期，请用 `shift`。

## 区间运算

```mojo
from morrow import Morrow, MorrowSpan

var day = Morrow(2026, 1, 2)
var a = MorrowSpan(day.replace(hour=9), day.replace(hour=12))
var b = MorrowSpan(day.replace(hour=11), day.replace(hour=14))
print(a.intersection(b).value().duration())  # 1:00:00
print(a.union(b)[0].duration())              # 5:00:00
print(len(a.split("minute", step=40)))       # 5
```

直接构造的区间默认左闭右开。传入 `end_inclusive=True` 可包含终点。原有的 `span`、`span_range` 和 `interval` 已经把开放边界向内调整一微秒，返回的区间包含存储的终点。`duration()` 会计入这一微秒，也能正确处理夏令时切换时的 23 或 25 小时。两个首尾相接的半开区间没有交集，求并集时会合并。交集返回可选区间，并集和差集返回按时间排序的非空区间列表。拆分从指定起点开始，末段截到原终点。反向区间和混用有时区及无时区值会报错。

## 工作日与周期规则

```mojo
from morrow import BusinessCalendar, Morrow, MorrowDate, Recurrence

var calendar = BusinessCalendar(
    weekdays=[0, 1, 2, 3, 4],
    holidays=[MorrowDate(2026, 1, 1)],
    workdays=[MorrowDate(2026, 1, 4)],
)
var base = Morrow(2026, 1, 1, 9)
print(calendar.shift(base, days=2))  # 1 月 4 日 09:00
for point in Recurrence.from_rrule(base, "FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4"):
    print(point)
```

周一至周日依次为 0 到 6，默认周一至周五为工作日。节假日和调休补班日期由调用方提供，同一天不能同时出现在两份列表中。`shift` 从起点之后或之前开始计数，偏移零天保留原值。`count` 按起点时区内的本地日期计算左闭右开区间，允许反向计数。两个接口都支持日期或日期时间，起止参数须同类型。

`Recurrence(start, "month", count=3)` 惰性生成当地时间。频率可选 `day`、`week`、`month` 或 `year`。步长 `interval` 为正数，次数 `count` 和包含终点的 `until` 二选一。可以用 `byweekday`、`bymonthday`、`bymonth` 列表筛选。负数月日从月底倒数。每周从周一开始。每月 31 日的规则会跳过不足 31 天的月份。夏令时跳过的本地时间不计入次数，重复时间沿用起点的 `fold`。未指定上限时，序列可延伸到 9999 年。

支持 iCalendar 的部分 RRULE 字段。可选前缀为 `RRULE:`。使用大写的 `FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`、`INTERVAL`、`COUNT`、`UNTIL`、`BYDAY`（MO 至 SU）、`BYMONTHDAY`（周规则除外）和 `BYMONTH`。`UNTIL` 使用本地日期时间或以 Z 结尾的 UTC 时间，单独日期表示零点。未知字段、带序号的星期和重复字段会报错。
