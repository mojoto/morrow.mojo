---
sidebar_position: 9
---

# Migration Guide

## Upgrading to 1.2

Existing timestamp inference, token extraction and span endpoints are preserved. Use explicit integer units and `parse_exact` for exact imports. Direct `MorrowSpan(start, end)` construction defaults to a half-open interval. Existing span producers include their already adjusted end, so call `duration()` directly.

See [Calendars, intervals and batches](./calendar-and-batches.md) for working days, recurrence, batch parsing and other additions.

## Upgrading to 1.1

Version 1.1 is additive; documented 1.0 behavior is unchanged, including English and Chinese output.

- 78 new built-in locales match Arrow 1.4.0; see [Locales](./locales.md). Locale names now ignore case and accept `_` or `-`, so names such as `EN` or `zh_TW` that raised in 1.0 are accepted.
- Every `locale` argument also accepts a `Locale` value. Load one once in loops, or edit its fields to define a custom locale.
- `Morrow` is `Hashable` and `Equatable`, so it works as a `Dict` key and in a `Set`. `==`, `!=` and `toordinal()` no longer raise; existing `try` blocks still compile.
- `tz_abbreviation()` returns tzdata abbreviations such as `EDT`. `tzname()` and `ZZZ` still return the region identifier.
- `TimeDelta` adds `/`, `//`, `divmod()`, float scaling and hashing.
- `Morrow.get` accepts a `MorrowTimeTuple`.
- Named and local zones read the system tzdata in pure Mojo and fall back to ICU only when a zone file is missing. Each zone is parsed once per process, so the IANA benchmark drops from 23 µs to 0.3 µs per conversion, including when a region name is passed. `dst()` is inferred from tzdata and can differ from ICU in a few historical periods; offsets are unchanged.

## Upgrading to 1.0

Version 1.0 retains the documented 0.9 API and behavior. Release archives now pass an isolated consumer test. See the [stability contract](./stability.md) for supported compilers, binary compatibility, and distribution checks.

## Upgrading to 0.9

Named and local timezones now use ICU. Install the ICU runtime on Linux. Hours and smaller shifts, and TimeDelta arithmetic, use elapsed time; calendar-day shifts preserve wall time. Existing fixed-offset results remain unchanged. UTF-8 literals are now supported throughout token parsing and formatting.

## Upgrading to 0.8

### Construction and errors

`Morrow(...)` now validates all date/time fields and the UTC offset, and defaults to UTC. Constructors and helpers that create dates can now raise; propagate errors with `raises` or handle them with `try/except`.

For a wall time with no timezone, pass `tz=TimeZone.none()` or call `.naive()`. `now()` and `fromtimestamp()` retain their local-time behavior; `get()` and `utcnow()` use UTC.

Equality between a naive and an aware value is false. Ordering, subtraction, relative humanization, and interval membership reject mixed awareness. Use `.to(...)` to convert aware instants, or `.replace(tzinfo=...)` to attach a timezone to wall fields explicitly.

Calendar values outside years 1–9999 raise. Individual shift arguments larger than the supported calendar are rejected before integer multiplication, even if other arguments could cancel them. Overflow while producing an unrepresentable span also raises; use `limit` to stop before that boundary.

### Lazy ranges

Existing `range`, `span_range`, and `interval` return lists. Their new `iter_range`, `iter_span_range`, and `iter_interval` counterparts generate one result at a time, using constant auxiliary memory. They share the same algorithms and boundary semantics.

```text
for point in Morrow.iter_range("second", start, end, limit=10):
    print(point)

for span in Morrow.iter_interval("month", start, end, interval=3, exact=True):
    print(span)
```

`iter_range(frame, start, limit=...)` also supports an omitted end. Span iterators require an end. To apply a timezone before iteration, explicitly convert or replace the start and end first. Iterators return values, and iteration starts from a copy of their current state.

### Weekdays

`shift_weekday(weekday, nth=1)` uses Monday=0 through Sunday=6. Positive `nth` selects the nth occurrence on or after the current day; negative selects on or before it. Today is included when it matches. Zero is invalid. Existing `shift(weekday=...)` is unchanged.
