DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Why a tafweed with these dates can't be saved, or null when they are fine.
String? tafweedDatesError(DateTime issued, DateTime expiry) =>
    _day(expiry).isAfter(_day(issued))
    ? null
    : 'The Tafweed expiry date must be after the issue date.';
