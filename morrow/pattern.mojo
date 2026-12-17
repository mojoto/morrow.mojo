"""Reusable token plans for strict parsing and ordered batch conversion."""

from std.ffi import external_call

from ._calendar import epoch_seconds, US_PER_SECOND
from ._parser import (
    _Fields,
    _parse_token,
    _parse_timestamp_token,
    _resolve,
    _run_length,
    _take_int,
    fixed_pattern_fields,
)
from ._text import find_byte, starts_at, utf8_width, fixed_pattern
from .formatter import _format_token, _ordinal, _token_max_length, format_fixed
from .locale import Locale
from .morrow import Morrow
from .timezone import TimeZone


@fieldwise_init
struct _Part(Copyable, Movable):
    var code: Int
    var width: Int
    var text: String


def _compile(fmt: String) raises -> List[_Part]:
    var parts = List[_Part]()
    var n = fmt.byte_length()
    if not n:
        raise Error("empty date format")
    var pos = 0
    while pos < n:
        var c = Int(fmt.as_bytes()[pos])
        var limit = _token_max_length(c)
        if c == ord("["):
            var end = find_byte(fmt, ord("]"), pos + 1, n)
            if end == n:
                raise Error("unclosed format literal")
            var literal = String(fmt[byte = pos + 1 : end])
            if literal == "\\s+" or literal == "\\s?" or literal == "\\s*":
                parts.append(_Part(c, 0, String(fmt[byte = pos : end + 1])))
            else:
                parts.append(_Part(0, 0, literal^))
            pos = end + 1
        elif not limit:
            var start = pos
            while pos < n:
                var byte = Int(fmt.as_bytes()[pos])
                if byte == ord("[") or _token_max_length(byte):
                    break
                pos += utf8_width(fmt, pos)
            parts.append(_Part(0, 0, String(fmt[byte=start:pos])))
        else:
            var width = _run_length(fmt, pos, limit)
            if c == ord("D") and starts_at(fmt, pos, "Do"):
                width = 2
            if c == ord("Y") and width != 2 and width != 4:
                raise Error("year must be YY or YYYY")
            if c == ord("d") and width == 2:
                raise Error("weekday must be d, ddd or dddd")
            if (c == ord("X") or c == ord("x")) and n != 1:
                raise Error("timestamp must be the full format")
            parts.append(_Part(c, width, String(fmt[byte = pos : pos + width])))
            pos += width
    return parts^


@always_inline
def _parse_fixed(text: String, pattern: Int) raises -> Morrow:
    var f = fixed_pattern_fields(text, pattern)
    if f[3] == 24 and f[4] == 0 and f[5] == 0:
        return Morrow(f[0], f[1], f[2]).shift(days=1)
    return Morrow(f[0], f[1], f[2], f[3], f[4], f[5])


struct DateTimeFormat(Copyable, Movable):
    """Compile literals, field widths and locale data once per pattern."""

    var _parts: List[_Part]
    var _locale: Locale
    var _fast: Int

    def __init__(out self, fmt: String, *, locale: String = "en") raises:
        self = Self(fmt, locale=Morrow._locale_for(locale))

    def __init__(out self, fmt: String, *, locale: Locale) raises:
        self._locale = locale.copy()
        self._fast = fixed_pattern(fmt) if not locale.year_offset else 0
        self._parts = List[_Part]() if self._fast else _compile(fmt)

    @always_inline
    def parse(self, text: String) raises -> Morrow:
        if self._fast:
            return _parse_fixed(text, self._fast)
        return self._parse_parts(text)

    def _parse_parts(self, text: String) raises -> Morrow:
        var fields = _Fields(0)
        for part in self._parts:
            var c = part.code
            if not c:
                if not starts_at(text, fields.pos, part.text):
                    raise Error("date string does not match format literal")
                fields.pos += part.text.byte_length()
            elif c == ord("X") or c == ord("x"):
                return _parse_timestamp_token(text, c == ord("X"))
            elif c == ord("Y") and part.width == 4:
                fields.year = (
                    _take_int(fields, text, 4, True) - self._locale.year_offset
                )
                fields.has_year = True
            elif c == ord("M") and part.width <= 2:
                fields.month = _take_int(fields, text, 2, part.width == 2)
                fields.has_month = True
            elif c == ord("D") and part.width <= 2 and part.text != "Do":
                fields.day = _take_int(fields, text, 2, part.width == 2)
                fields.has_day = True
            elif c == ord("H") or c == ord("h"):
                fields.hour = _take_int(fields, text, 2, part.width == 2)
            elif c == ord("m"):
                fields.minute = _take_int(fields, text, 2, part.width == 2)
            elif c == ord("s"):
                fields.second = _take_int(fields, text, 2, part.width == 2)
            else:
                _ = _parse_token(fields, text, part.text, 0, self._locale)
        if fields.pos != text.byte_length():
            raise Error("date string has trailing data")
        return _resolve(fields, TimeZone.none())

    def try_parse(self, text: String) -> Optional[Morrow]:
        try:
            return self.parse(text)
        except:
            return None

    def format(self, value: Morrow) raises -> String:
        if self._fast:
            return format_fixed(value, self._fast)
        var weekday = value.isoweekday()
        var result = String("")
        var english = self._locale.is_fast_english()
        for part in self._parts:
            var c = part.code
            if not c:
                result += part.text
            elif c == ord("["):
                result += part.text[byte=1:4]
            elif part.text == "Do":
                result += _ordinal(
                    value.day
                ) if english else self._locale.ordinal_number(value.day)
            elif not english and (c == ord("a") or c == ord("A")):
                result += self._locale.meridian(value.hour, part.text)
            elif not english and c == ord("M") and part.width >= 3:
                result += self._locale.month_name(
                    value.month
                ) if part.width == 4 else self._locale.month_abbreviation(
                    value.month
                )
            elif not english and c == ord("d") and part.width >= 3:
                result += self._locale.day_name(
                    weekday
                ) if part.width == 4 else self._locale.day_abbreviation(weekday)
            elif c == ord("Y") and self._locale.year_offset:
                result += self._locale.year_full(
                    value.year
                ) if part.width == 4 else self._locale.year_abbreviation(
                    value.year
                )
            else:
                result += _format_token(value, weekday, c, part.width)
        return result

    def parse_many(self, texts: List[String]) raises -> List[Morrow]:
        var result = List[Morrow](capacity=len(texts))
        for i in range(len(texts)):
            try:
                result.append(self.parse(texts[i]))
            except err:
                raise Error(
                    "invalid date at index " + String(i) + ": " + String(err)
                )
        return result^

    def try_parse_many(self, texts: List[String]) -> List[Optional[Morrow]]:
        var result = List[Optional[Morrow]](capacity=len(texts))
        for text in texts:
            result.append(self.try_parse(text))
        return result^

    def _timestamp_us(self, text: String) raises -> Int:
        if self._fast:
            var f = fixed_pattern_fields(text, self._fast)
            # The three fixed patterns are UTC. Keep 24:00 on the ordinary
            # date rollover path, including the upper calendar boundary.
            if f[3] != 24:
                Morrow._validate_fields(f[0], f[1], f[2], f[3], f[4], f[5], 0)
                return (
                    epoch_seconds(f[0], f[1], f[2], f[3], f[4], f[5])
                    * US_PER_SECOND
                )
        return self.parse(text).timestamp_us()

    def parse_timestamps_us(
        self, texts: List[String], *, workers: Int = 1
    ) raises -> List[Int]:
        if workers < 1 or workers > 64:
            raise Error("workers must be in 1..64")
        if workers > 1:
            # Thread creation dominates small batches, especially when SIMD
            # has already reduced per-row work. Treat workers as an upper bound.
            var chunk = 2048 if self._fast else 256
            var active = min(workers, len(texts) // chunk)
            if active > 1:
                return _parallel_timestamps(self, texts, active)
        var result = List[Int](capacity=len(texts))
        for i in range(len(texts)):
            try:
                result.append(self._timestamp_us(texts[i]))
            except err:
                raise Error(
                    "invalid date at index " + String(i) + ": " + String(err)
                )
        return result^

    def format_many(self, values: List[Morrow]) raises -> List[String]:
        var result = List[String](capacity=len(values))
        for value in values:
            result.append(self.format(value))
        return result^


@fieldwise_init
struct _Batch(Movable):
    var plan: Pointer[DateTimeFormat, ImmUntrackedOrigin]
    var inputs: Pointer[String, ImmUntrackedOrigin]
    var output: Pointer[Int, MutUntrackedOrigin]
    var first: Int
    var stop: Int
    var failed: Int


def _run_batch(batch: Pointer[_Batch, MutUntrackedOrigin]) -> Int:
    for i in range(batch[].first, batch[].stop):
        try:
            batch[].output[unsafe_offset=i] = (
                batch[].plan[]._timestamp_us(batch[].inputs[unsafe_offset=i])
            )
        except:
            batch[].failed = i
            break
    return 0


def _parallel_timestamps(
    plan: DateTimeFormat, texts: List[String], workers: Int
) raises -> List[Int]:
    """One disjoint output slice per worker. Join all workers before raising."""
    var output = List[Int](length=len(texts), fill=0)
    var batches = List[_Batch](capacity=workers)
    var threads = List[Int](capacity=workers - 1)
    # These pointers remain valid until the last join. The plan and strings are
    # borrowed read-only, and neither list changes size after starting a thread.
    for i in range(workers):
        batches.append(
            _Batch(
                Pointer(to=plan).unsafe_origin_cast[ImmUntrackedOrigin](),
                texts.unsafe_ptr().unsafe_origin_cast[ImmUntrackedOrigin](),
                output.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
                len(texts) * i // workers,
                len(texts) * (i + 1) // workers,
                -1,
            )
        )
    for i in range(workers):
        var batch = Pointer(to=batches[i]).unsafe_origin_cast[
            MutUntrackedOrigin
        ]()
        var thread = 0
        if (
            i + 1 == workers
            or external_call["pthread_create", Int32](
                Pointer(to=thread), 0, _run_batch, batch
            )
            != 0
        ):
            _ = _run_batch(batch)
        else:
            threads.append(thread)
    for thread in threads:
        _ = external_call["pthread_join", Int32](thread, 0)
    for i in range(workers):
        if batches[i].failed >= 0:
            raise Error("invalid date at index " + String(batches[i].failed))
    return output^
