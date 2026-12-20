import 'package:flutter_test/flutter_test.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/services/nt4_type.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/widget_matcher.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';

class _TestCustomWidget extends NTWidget {
  const _TestCustomWidget({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    NTWidgetRegistry.unregister('Custom Number Gauge');
    NTWidgetRegistry.unregister('Custom Pose Card');
    NTWidgetRegistry.unregister('Custom Subtable View');
  });

  test('Built-in display types preserve exact canonical priority order', () {
    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
        dataType: NT4Type.boolean(),
        currentType: 'Boolean Box',
      ),
      [
        'Boolean Box',
        'Toggle Switch',
        'Toggle Button',
        'Text Display',
        'Large Text Display',
      ],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
        dataType: NT4Type.double(),
        currentType: 'Number Bar',
      ),
      [
        'Number Bar',
        'Number Slider',
        'Voltage View',
        'Radial Gauge',
        'Graph',
        'Match Time',
        'Text Display',
        'Large Text Display',
      ],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
        dataType: NT4Type.string(),
        currentType: 'Text Display',
      ),
      ['Single Color View', 'Text Display', 'Large Text Display'],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
        dataType: NT4Type.array(NT4Type.string()),
        currentType: 'Text Display',
      ),
      ['Multi Color View', 'Text Display', 'Large Text Display'],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
        dataType: null,
        currentType: 'Boolean Box',
      ),
      ['Boolean Box'],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic(
        'Dropdown Chooser',
      ),
      ['Dropdown Chooser', 'Split Button Chooser'],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic(
        'ComboBox Chooser',
      ),
      ['Dropdown Chooser', 'Split Button Chooser'],
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic('Field'),
      ['Field'],
    );
  });

  test('canonicalName resolves widget aliases to primary widget type', () {
    expect(NTWidgetRegistry.canonicalName('Simple Dial'), 'Radial Gauge');
    expect(NTWidgetRegistry.canonicalName('Text View'), 'Text Display');
    expect(
      NTWidgetRegistry.canonicalName('YAGSL Swerve Drive'),
      'SwerveDrive',
    );
    expect(
      NTWidgetRegistry.canonicalName('String Chooser'),
      'Dropdown Chooser',
    );
    expect(NTWidgetRegistry.canonicalName('Unknown Custom'), 'Unknown Custom');
  });

  test('Dynamic WidgetMatcher registrations and unregister lifecycle', () {
    NTWidgetRegistry.registerWithoutModel(
      name: 'Custom Number Gauge',
      aliases: const {'NumGauge'},
      widget: _TestCustomWidget.new,
      matcher: const WidgetMatcher(includeNumbers: true, isArray: false),
    );

    final numTypes = NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
      dataType: NT4Type.double(),
      currentType: 'Number Bar',
    );
    expect(numTypes, contains('Custom Number Gauge'));
    expect(
      numTypes.indexOf('Custom Number Gauge'),
      lessThan(numTypes.indexOf('Text Display')),
    );
    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
        dataType: NT4Type.array(NT4Type.double()),
        currentType: 'Text Display',
      ),
      isNot(contains('Custom Number Gauge')),
    );

    NTWidgetRegistry.registerWithoutModel(
      name: 'Custom Pose Card',
      widget: _TestCustomWidget.new,
      matcher: const WidgetMatcher(structSchemas: {'Pose2d'}),
    );
    expect(
      NTWidgetRegistry.matchPrimarySingleTopicWidgetType(
        NT4Type.struct('Pose2d'),
      ),
      'Custom Pose Card',
    );

    NTWidgetRegistry.registerMultiTopic(
      name: 'Custom Subtable View',
      model: MultiTopicNTWidgetModel.new,
      widget: _TestCustomWidget.new,
      fromJson: MultiTopicNTWidgetModel.fromJson,
      matcher: const WidgetMatcher(
        displayGroup: 'String Chooser',
        requiredSubtopics: ['angle', 'velocity'],
        anyOfSubtopics: ['homed', 'calibrated'],
      ),
    );

    expect(
      NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic(
        'ComboBox Chooser',
      ),
      contains('Custom Subtable View'),
    );
    expect(
      NTWidgetRegistry.matchUntypedTableWidgetType(
        {'angle', 'velocity', 'homed'}.contains,
      ),
      'Custom Subtable View',
    );
    expect(
      NTWidgetRegistry.matchUntypedTableWidgetType(
        {'angle', 'velocity'}.contains,
      ),
      isNull,
    );

    final predMatcher = WidgetMatcher(
      customTypePredicate: (t) => t.name == 'CustomProto',
    );
    expect(
      predMatcher.matchesSingleTopic(NT4Type.unknown('CustomProto')),
      isTrue,
    );
    expect(predMatcher.matchesSingleTopic(NT4Type.int()), isFalse);

    NTWidgetRegistry.unregister('NumGauge');
    expect(NTWidgetRegistry.isRegistered('Custom Number Gauge'), isFalse);
    expect(NTWidgetRegistry.isRegistered('NumGauge'), isFalse);
  });
}
