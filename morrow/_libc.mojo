"""Thin wrappers over the libc time functions Morrow calls."""

from std.ffi import external_call
from std.memory import Pointer


comptime c_char = UInt8
comptime c_int = Int32
comptime c_long = Int64


struct CTimeval(TrivialRegisterPassable):
    """Represents the C struct timeval."""

    var tv_sec: Int  # Seconds
    var tv_usec: Int  # Microseconds

    def __init__(out self, tv_sec: Int = 0, tv_usec: Int = 0):
        self.tv_sec = tv_sec
        self.tv_usec = tv_usec


struct CTm(Movable):
    """Represents the C struct tm for date and time information."""

    var tm_sec: c_int  # Seconds
    var tm_min: c_int  # Minutes
    var tm_hour: c_int  # Hour
    var tm_mday: c_int  # Day of the month
    var tm_mon: c_int  # Month
    var tm_year: c_int  # Year minus 1900
    var tm_wday: c_int  # Day of the week
    var tm_yday: c_int  # Day of the year
    var tm_isdst: c_int  # Daylight savings flag
    var tm_gmtoff: c_long  # localtime zone offset seconds
    var tm_zone: Optional[Pointer[c_char, MutUntrackedOrigin]]  # timezone name

    def __init__(out self):
        self.tm_sec = 0
        self.tm_min = 0
        self.tm_hour = 0
        self.tm_mday = 0
        self.tm_mon = 0
        self.tm_year = 0
        self.tm_wday = 0
        self.tm_yday = 0
        self.tm_isdst = 0
        self.tm_gmtoff = 0
        self.tm_zone = None


@always_inline
def c_gettimeofday() -> CTimeval:
    """Wrapper for the C function gettimeofday."""
    var tv = CTimeval()
    external_call["gettimeofday", NoneType](Pointer(to=tv), 0)
    return tv


@always_inline
def c_localtime(tv_sec: Int) -> CTm:
    """Wrapper for the C function localtime."""
    var tv_sec_ = tv_sec
    var tm = CTm()
    _ = external_call["localtime_r", Pointer[CTm, MutUntrackedOrigin]](
        Pointer(to=tv_sec_), Pointer(to=tm)
    )
    return tm^


@always_inline
def _strptime(time_str: String, time_format: String, mut tm: CTm) raises -> Int:
    var text = time_str + "\x00"
    var format = time_format + "\x00"
    var end_addr = external_call["strptime", Int](
        text.as_bytes().unsafe_ptr(),
        format.as_bytes().unsafe_ptr(),
        Pointer(to=tm),
    )
    if end_addr == 0:
        raise Error("time data does not match format")
    return end_addr - Int(text.as_bytes().unsafe_ptr())


@always_inline
def c_strptime(time_str: String, time_format: String) raises -> CTm:
    """Wrapper for the C function strptime."""
    var tm = CTm()
    if _strptime(time_str, time_format, tm) != time_str.byte_length():
        raise Error("unconverted data remains")
    return tm^


@always_inline
def c_strptime_consumed(time_str: String, time_format: String) raises -> Int:
    """Return the number of bytes consumed by strptime for a prefix format."""
    var tm = CTm()
    return _strptime(time_str, time_format, tm)


@always_inline
def c_gmtime(tv_sec: Int) -> CTm:
    """Wrapper for the C function gmtime."""
    var tv_sec_ = tv_sec
    var tm = CTm()
    _ = external_call["gmtime_r", Pointer[CTm, MutUntrackedOrigin]](
        Pointer(to=tv_sec_), Pointer(to=tm)
    )
    return tm^
