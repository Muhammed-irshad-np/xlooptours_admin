/// Maintenance records point at their maintenance type by name: each record
/// stores the type's name in `serviceType`, and extension audit rows store
/// `Extension: <name>`. Renaming a type must therefore rename these too, or
/// the type loses its history and alerts.
class MaintenanceServiceType {
  MaintenanceServiceType._();

  static const String extensionPrefix = 'Extension:';

  static const Set<String> _engineOilNames = {
    'engine oil',
    'engine oil change',
    'oil filter',
    'engine oil & filter',
    'engine_oil',
  };

  /// Whether a record's [serviceType] belongs to the type named [typeName].
  /// Same rules the alert checker and extensions use: case and surrounding
  /// spaces ignored, spaces and underscores equal, and the old engine-oil
  /// names all count as one type.
  static bool matches(String serviceType, String typeName) {
    final s = serviceType.toLowerCase().trim();
    final t = typeName.toLowerCase().trim();
    if (s == t) return true;
    if (_engineOilNames.contains(s) && _engineOilNames.contains(t)) {
      return true;
    }
    return s.replaceAll(' ', '_') == t.replaceAll(' ', '_');
  }

  /// The `serviceType` a record should carry after the type [oldName] is
  /// renamed to [newName], or null when the record belongs to another type.
  static String? renamed(String serviceType, String oldName, String newName) {
    final trimmed = serviceType.trim();
    if (trimmed.startsWith(extensionPrefix)) {
      final category = trimmed.substring(extensionPrefix.length);
      return matches(category, oldName) ? '$extensionPrefix ${newName.trim()}' : null;
    }
    return matches(trimmed, oldName) ? newName.trim() : null;
  }

  /// Renames the records of type [oldName] in a vehicle's stored
  /// `maintenanceHistory` list. Returns the updated list, or null when no
  /// record changed.
  static List<dynamic>? renameInHistory(
    List<dynamic>? history,
    String oldName,
    String newName,
  ) {
    if (history == null || history.isEmpty) return null;
    var changed = false;
    final updated = history.map((raw) {
      if (raw is! Map) return raw;
      final type = raw['serviceType'];
      if (type is! String || type.isEmpty) return raw;
      final next = renamed(type, oldName, newName);
      if (next == null || next == type) return raw;
      changed = true;
      return Map<String, dynamic>.from(raw)..['serviceType'] = next;
    }).toList();
    return changed ? updated : null;
  }
}
