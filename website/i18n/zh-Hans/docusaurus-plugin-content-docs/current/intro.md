---
sidebar_position: 1
---

# Morrow.mojo

Morrow 是用于日期时间处理的 Mojo 库。它提供日期时间 API，用于构造、解析、格式化、偏移、比较和人性化展示日期时间值。

Morrow 默认使用 UTC，支持 IANA 和固定偏移时区，精度为微秒。遇到夏令时切换，一个日历日可能有 23 或 25 小时。

## 核心能力

- [解析](./parsing.md) ISO 日期、Unix 时间戳和自定义格式。可以校验完整输入，也可以从长文本中提取日期。
- 用日期时间标记或 Python 风格的 `strftime` [格式化](./formatting.md)，并用 81 种语言[描述相对时间](./humanize.md)。
- [转换时区](./timezones.md)，处理重复和不存在的本地时间。
- [偏移和遍历](./ranges.md)日期与区间，支持惰性迭代。
- [计算区间、工作日和周期日期](./calendar-and-batches.md)，以及使用预编译格式批量处理数据。
