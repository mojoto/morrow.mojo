from std.testing import TestSuite, assert_equal, assert_raises, assert_true
from morrow import DateTimeFormat, Locale, Morrow, TimeZone


def test_numeric_batches() raises:
    var plan = DateTimeFormat("YYYY-MM-DD HH:mm:ss")
    var inputs: List[String] = [
        "1969-12-31 23:59:59",
        "1970-01-01 00:00:00",
        "2024-02-29 03:04:05",
    ]
    var values = plan.parse_many(inputs)
    assert_equal(len(values), 3)
    assert_true(values[2] == Morrow(2024, 2, 29, 3, 4, 5))
    assert_equal(plan.format_many(values), inputs)
    var stamps = plan.parse_timestamps_us(inputs)
    assert_equal(stamps[0], -1000000)
    assert_equal(stamps[1], 0)
    assert_equal(plan.parse_timestamps_us(inputs, workers=4), stamps)
    assert_equal(len(plan.parse_many([])), 0)
    assert_equal(len(plan.format_many([])), 0)
    assert_equal(len(plan.parse_timestamps_us([], workers=3)), 0)
    inputs[1] = "2023-02-29 12:00:00"
    inputs[2] = "invalid"
    with assert_raises(contains="index 1"):
        _ = plan.parse_many(inputs)
    with assert_raises(contains="index 1"):
        _ = plan.parse_timestamps_us(inputs, workers=3)
    with assert_raises():
        _ = plan.parse_timestamps_us(inputs, workers=0)
    var maybe = plan.try_parse_many(inputs)
    assert_true(maybe[0].value() == values[0])
    assert_true(not maybe[1] and not maybe[2])


def test_integer_batch_matches_calendar_boundaries() raises:
    for pattern in [
        "YYYY-MM-DD HH:mm:ss",
        "YYYY-MM-DDTHH:mm:ss",
        "YYYY-MM-DDTHH:mm:ss[Z]",
    ]:
        var plan = DateTimeFormat(pattern)
        var rows = List[String]()
        var expected = List[Int]()
        for dt in [
            Morrow.min(),
            Morrow(1969, 12, 31, 23, 59, 59),
            Morrow(2000, 2, 29),
            Morrow.max().floor("second"),
        ]:
            rows.append(plan.format(dt))
            expected.append(dt.timestamp_us())
        rows.append(
            plan.format(Morrow(2024, 2, 29)).replace("00:00:00", "24:00:00")
        )
        expected.append(Morrow(2024, 3, 1).timestamp_us())
        assert_equal(plan.parse_timestamps_us(rows), expected)
        rows.append(
            plan.format(Morrow(9999, 12, 31)).replace("00:00:00", "24:00:00")
        )
        with assert_raises(contains="index 5"):
            _ = plan.parse_timestamps_us(rows)


def test_compiled_tokens_and_locales() raises:
    var value = Morrow(2024, 2, 29, 15, 4, 5, 123456)
    for name in ["fr", "zh-CN", "th", "en"]:
        # Some locales (including French) have no AM/PM markers.
        var clock = (
            "hh:mm:ss.SSSSSS A" if name == "zh-CN"
            or name == "en" else "HH:mm:ss.SSSSSS"
        )
        var fmt = "dddd DD MMMM YYYY [🌙] " + clock + " ZZ"
        var plan = DateTimeFormat(fmt, locale=name)
        var text = value.format(fmt, locale=name)
        assert_equal(plan.format(value), text)
        assert_true(plan.parse(text) == value, name + " " + text)
    var fr = Locale("fr")
    var ordinal = DateTimeFormat("Do MMMM YYYY", locale=fr)
    assert_true(ordinal.parse(ordinal.format(value)) == value.floor("day"))
    for fmt in [
        "YYYY年MM月DD日",
        "YYYY-DDDD",
        "W",
        "X",
        "x",
        "YYYY-M-D H:m:s",
        "YYYY-MM-DDTHH:mm:ss[Z]",
        "YYYY-MM-DDTHH:mm:ss",
    ]:
        var plan = DateTimeFormat(fmt)
        var text = value.format(fmt)
        assert_equal(plan.format(value), text)
        assert_true(plan.parse(text) == Morrow.parse_exact(text, fmt))
    for bad in ["", "Y", "dd", "[missing", "X/YYYY"]:
        with assert_raises():
            _ = DateTimeFormat(bad)


def test_simd_bounds_and_invalid_input() raises:
    var plan = DateTimeFormat("YYYY-MM-DDTHH:mm:ss[Z]")
    var text = "2024-02-29T03:04:05Z"
    assert_true(plan.parse(text) == Morrow.fromisoformat(text))
    assert_true(plan.parse("2024-02-29T24:00:00Z") == Morrow(2024, 3, 1))
    for i in range(text.byte_length()):
        var truncated = String(text[byte=0:i])
        assert_true(not plan.try_parse(truncated))
        var corrupt = truncated + "!" + String(text[byte = i + 1 :])
        assert_true(not plan.try_parse(corrupt))
    for bad in [
        "2024-02-30T00:00:00Z",
        "2024-02-29T24:01:00Z",
        "2024-02-29T00:00:60Z",
        "2024-02-29T00:00:00Z!",
    ]:
        with assert_raises():
            _ = Morrow.fromisoformat(bad)


def test_ordered_parallel_conversion() raises:
    var inputs = List[String]()
    var plan = DateTimeFormat("YYYY-MM-DD HH:mm:ss")
    for i in range(16387):
        inputs.append(plan.format(Morrow(2024, 1, 1).shift(seconds=i)))
    var serial = plan.parse_timestamps_us(inputs)
    for workers in [2, 3, 8]:
        assert_equal(plan.parse_timestamps_us(inputs, workers=workers), serial)
    inputs[16386] = "bad"
    inputs[4097] = "bad"
    with assert_raises(contains="index 4097"):
        _ = plan.parse_timestamps_us(inputs, workers=8)
    with assert_raises():
        _ = plan.parse_timestamps_us([], workers=65)


def test_parallel_variable_width_dates() raises:
    var fmt = DateTimeFormat("D MMMM YYYY HH:mm ZZ", locale="fr")
    var rows = List[String]()
    for i in range(1281):
        rows.append(fmt.format(Morrow(2024, 1, 1).shift(days=i).to("+05:30")))
    assert_equal(
        fmt.parse_timestamps_us(rows, workers=5), fmt.parse_timestamps_us(rows)
    )
    rows[1056] = "bad"
    rows[27] = "bad"
    with assert_raises(contains="index 27"):
        _ = fmt.parse_timestamps_us(rows, workers=5)


def test_fixed_rendering_and_timezone_override() raises:
    var zone = TimeZone.from_name("America/New_York")
    for year in [1, 9, 99, 999, 2000, 9999]:
        var value = Morrow(year, 1, 2, 3, 4, 5, 123)
        var prefix = value.strftime("%Y-%m-%d")
        for pattern in [
            "YYYY-MM-DD HH:mm:ss",
            "YYYY-MM-DDTHH:mm:ss",
            "YYYY-MM-DDTHH:mm:ss[Z]",
        ]:
            var fmt = DateTimeFormat(pattern)
            var expected = (
                prefix
                + (" " if pattern == "YYYY-MM-DD HH:mm:ss" else "T")
                + "03:04:05"
            )
            if pattern.endswith("[Z]"):
                expected += "Z"
            assert_equal(value.format(pattern), expected)
            assert_equal(fmt.format(value), expected)
            assert_true(fmt.parse(expected) == value.floor("second"))
    var text = "2024-03-10 24:00:00"
    var numeric = "YYYY-MM-DD HH:mm:ss"
    assert_true(
        Morrow.parse_exact(text, numeric, tz=zone)
        == Morrow(2024, 3, 11, tz=zone)
    )
    var thai = DateTimeFormat(numeric, locale="th")
    assert_equal(thai.format(Morrow(2024, 1, 1)), "2567-01-01 00:00:00")
    assert_equal(thai.parse("2567-01-01 00:00:00").year, 2024)


def test_locale_match_longest_ties_and_unicode() raises:
    var locale = Locale("fr")
    locale.month_names[0] = "MARS"
    locale.month_names[1] = "mar"
    locale.month_names[2] = "mars"
    var fmt = DateTimeFormat("DD MMMM YYYY", locale=locale)
    assert_equal(fmt.parse("01 mars 2024").month, 1)
    assert_equal(fmt.parse("01 mar 2024").month, 2)
    var french = DateTimeFormat("DD MMMM YYYY", locale="fr")
    assert_equal(french.parse("01 FÉVRIER 2024").month, 2)
    assert_true(not french.try_parse("01 FÉ🌙 2024"))
    var chinese = DateTimeFormat("DD MMMM YYYY", locale="zh-CN")
    assert_equal(chinese.parse("01 十一月 2024").month, 11)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
