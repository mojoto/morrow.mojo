---
sidebar_position: 1
---

# Morrow.mojo

Morrow is a Mojo library for date and time work. It provides a date-time API for constructing, parsing, formatting, shifting, comparing, and humanizing date-time values.

Morrow defaults to UTC, supports IANA and fixed-offset zones, and stores microseconds. A calendar day can span 23 or 25 hours across a daylight-saving transition.

## Core capabilities

- [Parse](./parsing.md) ISO dates, Unix timestamps and custom formats. Choose whole-input validation or extraction from longer text.
- [Format](./formatting.md) dates with tokens or Python-style `strftime` and [describe relative times](./humanize.md) in 81 languages.
- [Convert time zones](./timezones.md) and handle repeated or missing local times.
- [Shift and iterate](./ranges.md) calendar points and spans, including lazy sequences.
- [Work with intervals, business calendars and recurring dates](./calendar-and-batches.md), or convert a batch of records using a single compiled pattern.
