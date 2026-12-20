import 'package:elastic_dashboard/services/nt4_type.dart';

/// Declarative compatibility matcher used by `NTWidgetRegistry` to discover
/// compatible widgets for single topics, Sendable display groups, and subtables.
class WidgetMatcher {
  final Set<NT4DataType> dataTypes;
  final bool includeNumbers;
  final bool includeViewable;
  final bool? isArray;
  final Set<String> structSchemas;
  final Set<String> sendableTypes;
  final String? displayGroup;
  final List<String> requiredSubtopics;
  final List<String> anyOfSubtopics;
  final bool Function(NT4Type type)? customTypePredicate;

  const WidgetMatcher({
    this.dataTypes = const {},
    this.includeNumbers = false,
    this.includeViewable = false,
    this.isArray,
    this.structSchemas = const {},
    this.sendableTypes = const {},
    this.displayGroup,
    this.requiredSubtopics = const [],
    this.anyOfSubtopics = const [],
    this.customTypePredicate,
  });

  bool get isGenericViewableFallback =>
      includeViewable &&
      dataTypes.isEmpty &&
      !includeNumbers &&
      structSchemas.isEmpty &&
      customTypePredicate == null;

  bool matchesSingleTopic(NT4Type type) {
    if (isArray != null && type.isArray != isArray) {
      return false;
    }

    if (customTypePredicate != null) {
      return customTypePredicate!(type);
    }

    if (dataTypes.contains(type.dataType)) {
      return true;
    }

    if (includeNumbers && type.dataType.isNumber) {
      return true;
    }

    if (type.isStruct && structSchemas.contains(type.name)) {
      return true;
    }

    if (includeViewable && type.isViewable) {
      return true;
    }

    return false;
  }

  bool matchesUntypedTable(bool Function(String rowName) hasRow) {
    if (requiredSubtopics.isEmpty && anyOfSubtopics.isEmpty) {
      return false;
    }

    for (final requiredRow in requiredSubtopics) {
      if (!hasRow(requiredRow)) {
        return false;
      }
    }

    if (anyOfSubtopics.isNotEmpty && !anyOfSubtopics.any(hasRow)) {
      return false;
    }

    return true;
  }
}
